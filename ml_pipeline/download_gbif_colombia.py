"""Download curated wild fungi images from GBIF + iNaturalist for Plan B (Colombia + Global pool).

Usage example:
    python ml_pipeline/download_gbif_colombia.py --max-per-species 600 --country-priority CO
"""

from __future__ import annotations

import argparse
import csv
import json
import time
from collections import defaultdict
from concurrent.futures import ThreadPoolExecutor, as_completed
from io import BytesIO
from pathlib import Path
from typing import Any

import requests
from PIL import Image, ImageOps
from requests.adapters import HTTPAdapter
from urllib3.util.retry import Retry

GBIF_MATCH_URL = "https://api.gbif.org/v1/species/match"
GBIF_SEARCH_URL = "https://api.gbif.org/v1/occurrence/search"
INAT_SEARCH_URL = "https://api.inaturalist.org/v1/observations"

ALLOWED_GBIF_LICENSES = {
    "http://creativecommons.org/publicdomain/zero/1.0/legalcode",
    "http://creativecommons.org/licenses/by/4.0/legalcode",
    "http://creativecommons.org/licenses/by-nc/4.0/legalcode",
    "CC0_1_0",
    "CC_BY_4_0",
    "CC_BY_NC_4_0",
}
INAT_LICENSES = "cc0,cc-by,cc-by-nc"


def resolve_taxon_key(session: requests.Session, scientific_name: str) -> int | None:
    """Resolve canonical GBIF usageKey for a scientific species name."""
    resp = session.get(
        GBIF_MATCH_URL,
        params={"name": scientific_name, "kingdom": "Fungi"},
        timeout=20,
    )
    resp.raise_for_status()
    return resp.json().get("usageKey")


def fetch_gbif_occurrences(
    session: requests.Session,
    taxon_key: int,
    limit_needed: int,
    country: str | None = None,
    sleep_s: float = 0.2,
) -> list[dict[str, Any]]:
    """Fetch StillImage occurrences from GBIF up to limit_needed."""
    records: list[dict[str, Any]] = []
    seen_urls: set[str] = set()
    offset = 0
    page_size = 100

    while len(records) < limit_needed and offset < 3000:
        params: dict[str, Any] = {
            "taxonKey": taxon_key,
            "mediaType": "StillImage",
            "limit": page_size,
            "offset": offset,
        }
        if country:
            params["country"] = country

        resp = session.get(GBIF_SEARCH_URL, params=params, timeout=30)
        resp.raise_for_status()
        payload = resp.json()
        results = payload.get("results", [])
        if not results:
            break

        for occ in results:
            occ_license = str(occ.get("license", ""))
            if occ_license and occ_license not in ALLOWED_GBIF_LICENSES:
                continue

            for m in occ.get("media", []):
                if m.get("type") != "StillImage":
                    continue
                img_url = m.get("identifier")
                if not img_url or img_url in seen_urls:
                    continue
                seen_urls.add(img_url)
                records.append(
                    {
                        "source": "gbif",
                        "obs_id": str(occ.get("gbifID")),
                        "countryCode": occ.get("countryCode", ""),
                        "stateProvince": occ.get("stateProvince", ""),
                        "license": m.get("license") or occ_license,
                        "image_url": img_url,
                    }
                )
                break

            if len(records) >= limit_needed:
                break

        if payload.get("endOfRecords", True):
            break
        offset += page_size
        time.sleep(sleep_s)

    return records


def fetch_inat_occurrences(
    session: requests.Session,
    scientific_name: str,
    limit_needed: int,
    seen_urls: set[str],
    place_id: int | None = None,
    sleep_s: float = 0.35,
) -> list[dict[str, Any]]:
    """Fetch CC-licensed observations from iNaturalist API (place_id=7196 is Colombia)."""
    records: list[dict[str, Any]] = []
    page = 1
    per_page = 100

    while len(records) < limit_needed and page <= 15:
        params: dict[str, Any] = {
            "taxon_name": scientific_name,
            "photos": "true",
            "photo_license": INAT_LICENSES,
            "per_page": per_page,
            "page": page,
            "order_by": "votes",
        }
        if place_id is not None:
            params["place_id"] = place_id

        resp = session.get(INAT_SEARCH_URL, params=params, timeout=30)
        if resp.status_code == 429:
            time.sleep(2.0)
            continue
        resp.raise_for_status()
        results = resp.json().get("results", [])
        if not results:
            break

        for obs in results:
            for ph in obs.get("photos", []):
                url = ph.get("url")
                if not url:
                    continue
                # Request medium-size (~500px) photo instead of 75px square thumbnail
                url = url.replace("/square.", "/medium.")
                if url in seen_urls:
                    continue
                seen_urls.add(url)
                records.append(
                    {
                        "source": "inat",
                        "obs_id": str(obs.get("id")),
                        "countryCode": "CO" if place_id == 7196 else "",
                        "stateProvince": obs.get("place_guess", ""),
                        "license": ph.get("license_code") or "cc",
                        "image_url": url,
                    }
                )
                break

            if len(records) >= limit_needed:
                break

        if len(results) < per_page:
            break
        page += 1
        time.sleep(sleep_s)

    return records


def download_image(url: str, dest: Path, max_side: int = 0) -> bool:
    """Download a single image if missing and valid, optionally downscaling long edge to max_side."""
    if dest.exists() and dest.stat().st_size > 1024:
        return True
    try:
        r = requests.get(
            url,
            headers={"User-Agent": "FungiColombia-App/0.2"},
            timeout=20,
        )
        r.raise_for_status()
        content_type = r.headers.get("Content-Type", "").lower()
        if "image" not in content_type and not url.lower().endswith((".jpg", ".jpeg", ".png")):
            return False
        dest.parent.mkdir(parents=True, exist_ok=True)
        if max_side > 0:
            with Image.open(BytesIO(r.content)) as raw:
                im = ImageOps.exif_transpose(raw).convert("RGB")
                if max(im.size) > max_side:
                    im.thumbnail((max_side, max_side), Image.Resampling.LANCZOS)
                im.save(dest, format="JPEG", quality=90, optimize=True)
        else:
            dest.write_bytes(r.content)
        return dest.stat().st_size > 1024
    except Exception:
        if dest.exists() and dest.stat().st_size <= 1024:
            dest.unlink(missing_ok=True)
        return False


def main() -> None:
    parser = argparse.ArgumentParser(description="Download Colombian & global GBIF + iNaturalist fungi dataset.")
    parser.add_argument(
        "--catalog",
        type=Path,
        default=Path("mobile_flutter/assets/data/especies_colombia.json"),
        help="Path to Colombian species catalog JSON.",
    )
    parser.add_argument(
        "--output-dir",
        type=Path,
        default=Path("data/gbif_colombia"),
        help="Output folder for downloaded images and manifest.csv.",
    )
    parser.add_argument("--max-per-species", type=int, default=600)
    parser.add_argument("--country-priority", type=str, default="CO")
    parser.add_argument("--workers", type=int, default=10, help="Parallel image download workers.")
    parser.add_argument("--max-side", type=int, default=0, help="If > 0, resize downloaded images so max(w,h) <= max-side.")
    parser.add_argument("--only-missing", action="store_true", help="Reuse existing species in manifest.csv and only fetch missing species.")
    parser.add_argument("--metadata-only", action="store_true", help="Write manifest without downloading JPGs.")
    args = parser.parse_args()

    catalog = json.loads(args.catalog.read_text(encoding="utf-8"))
    species_list = catalog.get("species", [])

    existing_by_species: dict[str, list[dict[str, Any]]] = defaultdict(list)
    manifest_path = args.output_dir / "manifest.csv"
    if args.only_missing and manifest_path.exists():
        with manifest_path.open("r", newline="", encoding="utf-8") as f:
            for row in csv.DictReader(f):
                local_file = args.output_dir / row.get("local_path", "")
                if local_file.exists() and local_file.stat().st_size > 1024:
                    existing_by_species[row["species_id"]].append(row)

    reuse_threshold = min(300, int(0.6 * args.max_per_species))

    session = requests.Session()
    retry = Retry(
        total=5,
        backoff_factor=1.0,
        status_forcelist=[429, 500, 502, 503, 504],
        allowed_methods=["GET"],
        raise_on_status=False,
    )
    adapter = HTTPAdapter(max_retries=retry)
    session.mount("https://", adapter)
    session.mount("http://", adapter)
    session.headers.update({"User-Agent": "FungiColombia-App/0.2 (academic-research)"})

    reused_rows: list[dict[str, Any]] = []
    pending_rows: list[dict[str, Any]] = []
    args.output_dir.mkdir(parents=True, exist_ok=True)

    for entry in species_list:
        sci_name = entry["scientific_name"]
        slug = entry["id"]
        if args.only_missing and len(existing_by_species.get(slug, [])) >= reuse_threshold:
            kept = existing_by_species[slug][: args.max_per_species]
            reused_rows.extend(kept)
            print(f"[{sci_name}] REUSED existing cache ({len(kept)} images on disk)")
            continue
        taxon_key = resolve_taxon_key(session, sci_name)

        co_records: list[dict[str, Any]] = []
        global_records: list[dict[str, Any]] = []

        if taxon_key:
            co_records = fetch_gbif_occurrences(
                session, taxon_key, limit_needed=args.max_per_species, country=args.country_priority
            )
            for rec in co_records:
                rec["split_hint"] = f"local_{args.country_priority.lower()}"

            remaining = max(0, args.max_per_species - len(co_records))
            if remaining > 0:
                raw_global = fetch_gbif_occurrences(session, taxon_key, limit_needed=remaining + 60, country=None)
                seen_ids = {r["obs_id"] for r in co_records}
                for rec in raw_global:
                    if rec["obs_id"] in seen_ids:
                        continue
                    rec["split_hint"] = "global_train_pool"
                    global_records.append(rec)
                    if len(global_records) >= remaining:
                        break

        combined = co_records + global_records
        seen_urls = {r["image_url"] for r in combined}

        # Fallback / top-up from iNaturalist API when GBIF yields < max_per_species
        if len(combined) < args.max_per_species:
            need_inat = args.max_per_species - len(combined)
            inat_co = fetch_inat_occurrences(
                session, sci_name, limit_needed=need_inat, seen_urls=seen_urls, place_id=7196
            )
            for rec in inat_co:
                rec["split_hint"] = f"local_{args.country_priority.lower()}"
            combined.extend(inat_co)

            if len(combined) < args.max_per_species:
                need_inat_global = args.max_per_species - len(combined)
                inat_gl = fetch_inat_occurrences(
                    session, sci_name, limit_needed=need_inat_global, seen_urls=seen_urls, place_id=None
                )
                for rec in inat_gl:
                    rec["split_hint"] = "global_train_pool"
                combined.extend(inat_gl)

        co_total = sum(1 for r in combined if r.get("countryCode") == args.country_priority)
        print(
            f"[{sci_name}] total={len(combined)} | {args.country_priority}={co_total} | "
            f"gbif={sum(1 for r in combined if r['source']=='gbif')} | inat={sum(1 for r in combined if r['source']=='inat')}"
        )

        for idx, rec in enumerate(combined):
            rel_path = Path("images") / slug / f"{rec['source']}_{rec['obs_id']}_{idx}.jpg"
            pending_rows.append(
                {
                    "species_id": slug,
                    "scientific_name": sci_name,
                    "toxicity": entry["toxicity_level"],
                    "source": rec["source"],
                    "obs_id": rec["obs_id"],
                    "countryCode": rec["countryCode"],
                    "stateProvince": rec["stateProvince"],
                    "split_hint": rec["split_hint"],
                    "license": rec["license"],
                    "image_url": rec["image_url"],
                    "local_path": str(rel_path).replace("\\", "/"),
                }
            )

    manifest_rows: list[dict[str, Any]] = list(reused_rows)
    if args.metadata_only:
        manifest_rows.extend(pending_rows)
    elif pending_rows:
        print(f"Downloading {len(pending_rows)} images with {args.workers} workers (max_side={args.max_side})...")
        with ThreadPoolExecutor(max_workers=args.workers) as pool:
            future_map = {
                pool.submit(
                    download_image,
                    row["image_url"],
                    args.output_dir / row["local_path"],
                    args.max_side,
                ): row
                for row in pending_rows
            }
            done_count = 0
            for fut in as_completed(future_map):
                done_count += 1
                if fut.result():
                    manifest_rows.append(future_map[fut])
                if done_count % 500 == 0:
                    print(f"  Progress: {done_count}/{len(pending_rows)} checked | {len(manifest_rows) - len(reused_rows)} new saved")

    fieldnames = [
        "species_id",
        "scientific_name",
        "toxicity",
        "source",
        "obs_id",
        "countryCode",
        "stateProvince",
        "split_hint",
        "license",
        "image_url",
        "local_path",
    ]
    with manifest_path.open("w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=fieldnames)
        writer.writeheader()
        writer.writerows(manifest_rows)

    print(f"Done. Wrote {len(manifest_rows)} rows to {manifest_path}")


if __name__ == "__main__":
    main()
