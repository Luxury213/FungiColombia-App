"""Empirically calibrate the Open-Set confidence threshold (tau) for the 66-species ONNX model.

Matches Flutter preprocessing verbatim:
  EXIF orientation -> RGB -> centered square crop -> 224x224 resize (BOX/average) -> /255.0 -> NCHW Float32.

Fetches held-out IN-distribution fungi photos (from deeper pages/offsets to minimize train overlap)
and OOD "non-fungi" nature photos (leaves, moss, flowers, rocks/bark/ferns, insects) from iNaturalist.
"""

from __future__ import annotations

import json
import sys
import time
from io import BytesIO
from pathlib import Path
from typing import Any

import numpy as np
import onnxruntime as ort
import requests
from PIL import Image, ImageOps

REPO_ROOT = Path(__file__).resolve().parent.parent
MODEL_PATH = REPO_ROOT / "mobile_flutter" / "assets" / "models" / "fungicolombia.onnx"
CONFIG_PATH = REPO_ROOT / "mobile_flutter" / "assets" / "models" / "fungicolombia_config.json"
CACHE_DIR = REPO_ROOT / "data" / "openset_eval"
REPORT_PATH = REPO_ROOT / "ml_pipeline" / "openset_calibration_report.json"

INAT_URL = "https://api.inaturalist.org/v1/observations"
GBIF_SEARCH_URL = "https://api.gbif.org/v1/occurrence/search"

ID_SPECIES = [
    "Suillus luteus",
    "Leucocoprinus birnbaumii",
    "Morchella gracilis",
    "Amanita phalloides",
    "Lycoperdon perlatum",
    "Leratiomyces ceres",
    "Amanita xylinivolva",
    "Agaricus bisporus",
    "Trametes versicolor",
    "Chlorophyllum molybdites",
    "Lactarius indigo",
    "Schizophyllum commune",
]

OOD_QUERIES = [
    {"taxon_name": "Quercus", "iconic_taxa": "Plantae"},
    {"taxon_name": "Bryophyta", "iconic_taxa": "Plantae"},
    {"taxon_name": "Orchidaceae", "iconic_taxa": "Plantae"},
    {"taxon_name": "Polypodiopsida", "iconic_taxa": "Plantae"},
    {"taxon_name": "Lepidoptera", "iconic_taxa": "Insecta"},
    {"taxon_name": "Pinus", "iconic_taxa": "Plantae"},
    {"taxon_name": "Bromeliaceae", "iconic_taxa": "Plantae"},
    {"taxon_name": "Musci", "iconic_taxa": "Plantae"},
]


def preprocess_flutter_exact(image_bytes: bytes, size: int = 224) -> np.ndarray:
    with Image.open(BytesIO(image_bytes)) as raw:
        oriented = ImageOps.exif_transpose(raw).convert("RGB")
        w, h = oriented.size
        crop_size = min(w, h)
        left = (w - crop_size) // 2
        top = (h - crop_size) // 2
        cropped = oriented.crop((left, top, left + crop_size, top + crop_size))
        resized = cropped.resize((size, size), Image.Resampling.BOX)
        arr = np.asarray(resized, dtype=np.float32) / 255.0
        nchw = np.transpose(arr, (2, 0, 1))[None, ...]
        return np.ascontiguousarray(nchw, dtype=np.float32)


def ensure_probabilities(vec: np.ndarray) -> np.ndarray:
    v = vec.astype(np.float64)
    if np.all(v >= 0.0) and abs(float(v.sum()) - 1.0) < 0.05:
        return v
    e = np.exp(v - np.max(v))
    return e / np.sum(e)


def download_bytes(session: requests.Session, url: str) -> bytes | None:
    try:
        r = session.get(url, timeout=20)
        if r.status_code != 200 or len(r.content) < 2048:
            return None
        return r.content
    except Exception:
        return None


def fetch_id_samples(session: requests.Session) -> list[dict[str, Any]]:
    samples: list[dict[str, Any]] = []
    id_dir = CACHE_DIR / "id"
    id_dir.mkdir(parents=True, exist_ok=True)
    for sp in ID_SPECIES:
        slug = sp.lower().replace(" ", "_")
        found = 0
        # Use deeper page / order by created_at asc on iNaturalist to minimize overlap with default votes-sorted train pool
        for page in (12, 18, 1):
            if found >= 2:
                break
            try:
                resp = session.get(
                    INAT_URL,
                    params={
                        "taxon_name": sp,
                        "photos": "true",
                        "photo_license": "cc0,cc-by,cc-by-nc",
                        "quality_grade": "research",
                        "per_page": 10,
                        "page": page,
                        "order_by": "observed_on",
                        "order": "asc",
                    },
                    timeout=25,
                )
                if resp.status_code != 200:
                    continue
                for obs in resp.json().get("results", []):
                    if found >= 2:
                        break
                    photos = obs.get("photos") or []
                    if not photos:
                        continue
                    url = (photos[0].get("url") or "").replace("/square.", "/medium.")
                    if not url:
                        continue
                    dest = id_dir / f"{slug}_{found + 1}.jpg"
                    if dest.exists() and dest.stat().st_size > 2048:
                        raw = dest.read_bytes()
                    else:
                        raw = download_bytes(session, url)
                        if not raw:
                            continue
                        dest.write_bytes(raw)
                    samples.append({"label": sp, "path": str(dest), "source_url": url, "kind": "id"})
                    found += 1
            except Exception:
                continue
            time.sleep(0.25)
        if found == 0:
            # GBIF fallback for rarer species
            try:
                m = session.get(
                    "https://api.gbif.org/v1/species/match",
                    params={"name": sp, "kingdom": "Fungi"},
                    timeout=20,
                ).json()
                key = m.get("usageKey")
                if key:
                    res = session.get(
                        GBIF_SEARCH_URL,
                        params={
                            "taxonKey": key,
                            "mediaType": "StillImage",
                            "limit": 10,
                            "offset": 100 if sp in ("Morchella gracilis", "Amanita xylinivolva") else 1000,
                        },
                        timeout=25,
                    ).json()
                    for occ in res.get("results", []):
                        if found >= 2:
                            break
                        for med in occ.get("media", []):
                            if med.get("type") != "StillImage":
                                continue
                            url = med.get("identifier")
                            if not url:
                                continue
                            dest = id_dir / f"{slug}_{found + 1}.jpg"
                            raw = download_bytes(session, url)
                            if not raw:
                                continue
                            dest.write_bytes(raw)
                            samples.append({"label": sp, "path": str(dest), "source_url": url, "kind": "id"})
                            found += 1
                            break
            except Exception:
                pass
        print(f"[ID]  {sp:28s}: {found}/2")
    return samples


def fetch_ood_samples(session: requests.Session) -> list[dict[str, Any]]:
    samples: list[dict[str, Any]] = []
    ood_dir = CACHE_DIR / "ood"
    ood_dir.mkdir(parents=True, exist_ok=True)
    for q in OOD_QUERIES:
        taxon = q["taxon_name"]
        slug = taxon.lower()
        existing = sorted(ood_dir.glob(f"{slug}_*.jpg"))
        found = 0
        for p in existing[:3]:
            if p.stat().st_size > 2048:
                samples.append({"label": taxon, "path": str(p), "source_url": "cache", "kind": "ood"})
                found += 1
        if found >= 3:
            print(f"[OOD] {taxon:28s}: {found}/3 (cached)")
            continue
        # Try iNaturalist first (with 429 backoff), then GBIF fallback
        for attempt_country in (True, False):
            if found >= 3:
                break
            params: dict[str, Any] = {
                "taxon_name": taxon,
                "photos": "true",
                "photo_license": "cc0,cc-by,cc-by-nc",
                "quality_grade": "research",
                "per_page": 10,
                "page": 1,
                "order_by": "votes",
            }
            if attempt_country:
                params["place_id"] = 7196
            for _ in range(3):
                try:
                    resp = session.get(INAT_URL, params=params, timeout=25)
                    if resp.status_code == 429:
                        time.sleep(3.0)
                        continue
                    if resp.status_code != 200:
                        break
                    for obs in resp.json().get("results", []):
                        if found >= 3:
                            break
                        photos = obs.get("photos") or []
                        if not photos:
                            continue
                        url = (photos[0].get("url") or "").replace("/square.", "/medium.")
                        if not url:
                            continue
                        dest = ood_dir / f"{slug}_{found + 1}.jpg"
                        raw = download_bytes(session, url)
                        if not raw:
                            continue
                        dest.write_bytes(raw)
                        samples.append({"label": taxon, "path": str(dest), "source_url": url, "kind": "ood"})
                        found += 1
                    break
                except Exception:
                    break
            time.sleep(0.8)
        if found < 3:
            try:
                m = session.get("https://api.gbif.org/v1/species/match", params={"name": taxon}, timeout=20).json()
                key = m.get("usageKey")
                if key:
                    res = session.get(
                        GBIF_SEARCH_URL,
                        params={"taxonKey": key, "mediaType": "StillImage", "country": "CO", "limit": 12},
                        timeout=25,
                    ).json()
                    for occ in res.get("results", []):
                        if found >= 3:
                            break
                        for med in occ.get("media", []):
                            if med.get("type") != "StillImage":
                                continue
                            url = med.get("identifier")
                            if not url:
                                continue
                            dest = ood_dir / f"{slug}_{found + 1}.jpg"
                            raw = download_bytes(session, url)
                            if not raw:
                                continue
                            dest.write_bytes(raw)
                            samples.append({"label": taxon, "path": str(dest), "source_url": url, "kind": "ood"})
                            found += 1
                            break
            except Exception:
                pass
        print(f"[OOD] {taxon:28s}: {found}/3")
    return samples


def main() -> None:
    if not MODEL_PATH.exists() or not CONFIG_PATH.exists():
        print("Missing ONNX model or config!", file=sys.stderr)
        sys.exit(1)

    cfg = json.loads(CONFIG_PATH.read_text(encoding="utf-8"))
    labels: list[str] = cfg["labels"]
    sess = ort.InferenceSession(str(MODEL_PATH), providers=["CPUExecutionProvider"])
    in_name = sess.get_inputs()[0].name
    out_name = sess.get_outputs()[0].name

    session = requests.Session()
    session.headers.update({"User-Agent": "FungiColombia-OpenSetEval/2.1 (academic-research)"})

    id_samples = fetch_id_samples(session)
    ood_samples = fetch_ood_samples(session)

    id_results = []
    for item in id_samples:
        try:
            tensor = preprocess_flutter_exact(Path(item["path"]).read_bytes(), 224)
            probs = ensure_probabilities(sess.run([out_name], {in_name: tensor})[0][0])
            top1_idx = int(np.argmax(probs))
            top1_label = labels[top1_idx]
            max_p = float(probs[top1_idx])
            correct = top1_label == item["label"]
            id_results.append({**item, "pred": top1_label, "max_prob": round(max_p, 4), "correct": correct})
        except Exception as e:
            print(f"Skip ID {item['path']}: {e}")

    ood_results = []
    for item in ood_samples:
        try:
            tensor = preprocess_flutter_exact(Path(item["path"]).read_bytes(), 224)
            probs = ensure_probabilities(sess.run([out_name], {in_name: tensor})[0][0])
            top1_idx = int(np.argmax(probs))
            top1_label = labels[top1_idx]
            max_p = float(probs[top1_idx])
            ood_results.append({**item, "pred": top1_label, "max_prob": round(max_p, 4)})
        except Exception as e:
            print(f"Skip OOD {item['path']}: {e}")

    print("\n--- SAMPLE PREDICTIONS ---")
    print("ID  samples:", len(id_results), "| top1_acc:", round(sum(r["correct"] for r in id_results) / max(1, len(id_results)), 4))
    for r in id_results:
        print(f"  ID  {'OK' if r['correct'] else 'ER'} | p={r['max_prob']:.3f} | true={r['label']:26s} | pred={r['pred']}")
    print("OOD samples:", len(ood_results))
    for r in ood_results:
        print(f"  OOD    | p={r['max_prob']:.3f} | ood ={r['label']:26s} | pred={r['pred']}")

    id_probs = [r["max_prob"] for r in id_results]
    ood_probs = [r["max_prob"] for r in ood_results]

    print("\n--- THRESHOLD SWEEP ---")
    print(f"{'tau':>5s} | {'ID_accept':>9s} | {'ID_acc_kept':>11s} | {'OOD_reject':>10s} | {'Balanced':>8s}")
    sweep = []
    for tau in [0.50, 0.55, 0.60, 0.65, 0.70, 0.75, 0.80, 0.85, 0.90, 0.95]:
        id_kept = [r for r in id_results if r["max_prob"] >= tau]
        id_accept = len(id_kept) / max(1, len(id_results))
        id_acc_kept = sum(r["correct"] for r in id_kept) / max(1, len(id_kept))
        ood_reject = sum(1 for p in ood_probs if p < tau) / max(1, len(ood_probs))
        balanced = (id_accept + ood_reject) / 2.0
        row = {
            "tau": tau,
            "id_accept_rate": round(id_accept, 4),
            "id_acc_when_accepted": round(id_acc_kept, 4),
            "ood_reject_rate": round(ood_reject, 4),
            "balanced_score": round(balanced, 4),
        }
        sweep.append(row)
        print(f"{tau:5.2f} | {id_accept:9.2%} | {id_acc_kept:11.2%} | {ood_reject:10.2%} | {balanced:8.2%}")

    best = max(sweep, key=lambda r: (r["balanced_score"], r["ood_reject_rate"], -abs(r["tau"] - 0.75)))
    print(f"\nBEST tau = {best['tau']:.2f} (balanced={best['balanced_score']:.2%}, ID_accept={best['id_accept_rate']:.2%}, OOD_reject={best['ood_reject_rate']:.2%})")

    report = {
        "id_count": len(id_results),
        "ood_count": len(ood_results),
        "id_max_prob_mean": round(float(np.mean(id_probs)), 4) if id_probs else 0.0,
        "id_max_prob_median": round(float(np.median(id_probs)), 4) if id_probs else 0.0,
        "ood_max_prob_mean": round(float(np.mean(ood_probs)), 4) if ood_probs else 0.0,
        "ood_max_prob_median": round(float(np.median(ood_probs)), 4) if ood_probs else 0.0,
        "recommended_tau": best["tau"],
        "sweep": sweep,
        "id_results": id_results,
        "ood_results": ood_results,
    }
    REPORT_PATH.write_text(json.dumps(report, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"Saved report to {REPORT_PATH}")


if __name__ == "__main__":
    main()
