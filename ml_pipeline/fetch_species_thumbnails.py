"""Fetch one lightweight offline reference thumbnail (320x320 JPEG) per species in the catalog.

Prioritizes open-license (CC0 / CC-BY / CC-BY-NC) research-grade iNaturalist observations from
Colombia (place_id=7196), then global iNaturalist, then GBIF StillImage fallback.
Saves:
  - mobile_flutter/assets/species_thumbs/<species_id>.jpg
  - mobile_flutter/assets/data/species_thumbs_attribution.json
"""

from __future__ import annotations

import json
import time
from concurrent.futures import ThreadPoolExecutor, as_completed
from io import BytesIO
from pathlib import Path
from typing import Any

import requests
from PIL import Image, ImageOps

REPO_ROOT = Path(__file__).resolve().parent.parent
CATALOG_PATH = REPO_ROOT / "mobile_flutter" / "assets" / "data" / "especies_colombia.json"
OUT_DIR = REPO_ROOT / "mobile_flutter" / "assets" / "species_thumbs"
ATTR_PATH = REPO_ROOT / "mobile_flutter" / "assets" / "data" / "species_thumbs_attribution.json"

INAT_URL = "https://api.inaturalist.org/v1/observations"
GBIF_MATCH_URL = "https://api.gbif.org/v1/species/match"
GBIF_SEARCH_URL = "https://api.gbif.org/v1/occurrence/search"
ALLOWED_LICENSES = "cc0,cc-by,cc-by-nc"
THUMB_SIZE = 320
JPEG_QUALITY = 78


def save_square_thumb(image_bytes: bytes, dest: Path) -> int:
    with Image.open(BytesIO(image_bytes)) as raw:
        im = ImageOps.exif_transpose(raw).convert("RGB")
        w, h = im.size
        side = min(w, h)
        left = (w - side) // 2
        top = (h - side) // 2
        cropped = im.crop((left, top, left + side, top + side))
        resized = cropped.resize((THUMB_SIZE, THUMB_SIZE), Image.Resampling.LANCZOS)
        dest.parent.mkdir(parents=True, exist_ok=True)
        resized.save(dest, format="JPEG", quality=JPEG_QUALITY, optimize=True, progressive=True)
    return dest.stat().st_size


def try_inat(session: requests.Session, sci_name: str, place_id: int | None) -> tuple[bytes, dict[str, Any]] | None:
    params: dict[str, Any] = {
        "taxon_name": sci_name,
        "photos": "true",
        "photo_license": ALLOWED_LICENSES,
        "quality_grade": "research",
        "order_by": "votes",
        "per_page": 6,
    }
    if place_id is not None:
        params["place_id"] = place_id
    resp = session.get(INAT_URL, params=params, timeout=20)
    if resp.status_code != 200:
        return None
    for obs in resp.json().get("results", []):
        photos = obs.get("photos") or []
        if not photos:
            continue
        ph = photos[0]
        url = (ph.get("url") or "").replace("/square.", "/medium.")
        if not url:
            continue
        img_resp = session.get(url, timeout=20)
        if img_resp.status_code == 200 and len(img_resp.content) > 2048:
            meta = {
                "source": "iNaturalist",
                "obs_id": str(obs.get("id")),
                "country": "CO" if place_id == 7196 else (obs.get("place_guess") or "global"),
                "license": ph.get("license_code") or "cc",
                "attribution": ph.get("attribution") or "iNaturalist contributor",
                "url": obs.get("uri") or url,
            }
            return img_resp.content, meta
    return None


def try_gbif(session: requests.Session, sci_name: str) -> tuple[bytes, dict[str, Any]] | None:
    m = session.get(GBIF_MATCH_URL, params={"name": sci_name, "kingdom": "Fungi"}, timeout=20)
    if m.status_code != 200:
        return None
    key = m.json().get("usageKey")
    if not key:
        return None
    for country in ("CO", None):
        params: dict[str, Any] = {"taxonKey": key, "mediaType": "StillImage", "limit": 8}
        if country:
            params["country"] = country
        r = session.get(GBIF_SEARCH_URL, params=params, timeout=20)
        if r.status_code != 200:
            continue
        for occ in r.json().get("results", []):
            for med in occ.get("media", []):
                if med.get("type") != "StillImage":
                    continue
                url = med.get("identifier")
                if not url:
                    continue
                try:
                    ir = session.get(url, timeout=20)
                    if ir.status_code == 200 and len(ir.content) > 2048:
                        meta = {
                            "source": "GBIF",
                            "obs_id": str(occ.get("gbifID")),
                            "country": occ.get("countryCode") or "global",
                            "license": str(med.get("license") or occ.get("license") or "cc"),
                            "attribution": str(med.get("rightsHolder") or occ.get("recordedBy") or "GBIF contributor"),
                            "url": url,
                        }
                        return ir.content, meta
                except Exception:
                    continue
    return None


def fetch_one(sp: dict[str, Any]) -> tuple[str, dict[str, Any] | None, int]:
    sp_id = sp["id"]
    sci_name = sp["scientific_name"]
    dest = OUT_DIR / f"{sp_id}.jpg"
    if dest.exists() and dest.stat().st_size > 2048:
        return sp_id, {"cached": True, "file": f"assets/species_thumbs/{sp_id}.jpg"}, dest.stat().st_size

    session = requests.Session()
    session.headers.update({"User-Agent": "FungiColombia-Thumbs/2.1 (academic-research)"})

    result = None
    for attempt in (
        lambda: try_inat(session, sci_name, 7196),
        lambda: try_inat(session, sci_name, None),
        lambda: try_gbif(session, sci_name),
    ):
        try:
            result = attempt()
            if result is not None:
                break
        except Exception:
            continue
        time.sleep(0.15)

    if result is None:
        return sp_id, None, 0

    raw_bytes, meta = result
    try:
        nbytes = save_square_thumb(raw_bytes, dest)
        meta["file"] = f"assets/species_thumbs/{sp_id}.jpg"
        meta["bytes"] = nbytes
        return sp_id, meta, nbytes
    except Exception:
        return sp_id, None, 0


def main() -> None:
    catalog = json.loads(CATALOG_PATH.read_text(encoding="utf-8"))
    species = catalog["species"]
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    existing_attr: dict[str, Any] = {}
    if ATTR_PATH.exists():
        try:
            existing_attr = json.loads(ATTR_PATH.read_text(encoding="utf-8"))
        except Exception:
            existing_attr = {}

    attributions: dict[str, Any] = {}
    missing: list[str] = []
    total_bytes = 0

    print(f"Fetching thumbnails for {len(species)} species into {OUT_DIR} ...")
    with ThreadPoolExecutor(max_workers=6) as pool:
        futures = {pool.submit(fetch_one, sp): sp for sp in species}
        for i, fut in enumerate(as_completed(futures), start=1):
            sp = futures[fut]
            sp_id, meta, nbytes = fut.result()
            if meta is None:
                missing.append(sp["scientific_name"])
                print(f"  [{i:2d}/{len(species)}] MISSING  {sp['scientific_name']}")
            else:
                if meta.get("cached") and sp_id in existing_attr:
                    attributions[sp_id] = existing_attr[sp_id]
                else:
                    attributions[sp_id] = {"scientific_name": sp["scientific_name"], **meta}
                total_bytes += nbytes
                print(f"  [{i:2d}/{len(species)}] OK       {sp['scientific_name']:30s} ({nbytes/1024:.1f} KB, {attributions[sp_id].get('source','cache')})")

    ordered_attr = {sp["id"]: attributions[sp["id"]] for sp in species if sp["id"] in attributions}
    ATTR_PATH.write_text(json.dumps(ordered_attr, indent=2, ensure_ascii=False), encoding="utf-8")

    print(f"\nDone: {len(ordered_attr)}/{len(species)} thumbnails saved | Total: {total_bytes / (1024*1024):.2f} MB")
    if missing:
        print("MISSING SPECIES:", missing)
        raise SystemExit(1)


if __name__ == "__main__":
    main()
