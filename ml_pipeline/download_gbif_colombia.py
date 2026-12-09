"""Download curated wild fungi images from GBIF for Plan B (Colombia + Global/LatAm pool).

Usage example:
    python ml_pipeline/download_gbif_colombia.py --max-per-species 300 --country-priority CO
"""

from __future__ import annotations

import argparse
import csv
import json
import time
from pathlib import Path
from typing import Any

import requests

GBIF_MATCH_URL = "https://api.gbif.org/v1/species/match"
GBIF_SEARCH_URL = "https://api.gbif.org/v1/occurrence/search"
ALLOWED_LICENSES = {
    "http://creativecommons.org/publicdomain/zero/1.0/legalcode",
    "http://creativecommons.org/licenses/by/4.0/legalcode",
    "http://creativecommons.org/licenses/by-nc/4.0/legalcode",
    "CC0_1_0",
    "CC_BY_4_0",
    "CC_BY_NC_4_0",
}


def resolve_taxon_key(session: requests.Session, scientific_name: str) -> int | None:
    """Resolve canonical GBIF usageKey for a scientific species name."""
    resp = session.get(
        GBIF_MATCH_URL,
        params={"name": scientific_name, "kingdom": "Fungi"},
        timeout=20,
    )
    resp.raise_for_status()
    data = resp.json()
    return data.get("usageKey")


def fetch_occurrences(
    session: requests.Session,
    taxon_key: int,
    limit_needed: int,
    country: str | None = None,
    sleep_s: float = 0.25,
) -> list[dict[str, Any]]:
    """Fetch StillImage occurrences from GBIF up to limit_needed."""
    records: list[dict[str, Any]] = []
    seen_urls: set[str] = set()
    offset = 0
    page_size = 100

    while len(records) < limit_needed:
        params: dict[str, Any] = {
            "taxonKey": taxon_key,
            "mediaType": "StillImage",
            "hasCoordinate": "true",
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
            if occ_license and occ_license not in ALLOWED_LICENSES:
                continue

            media_items = occ.get("media", [])
            for m in media_items:
                if m.get("type") != "StillImage":
                    continue
                img_url = m.get("identifier")
                if not img_url or img_url in seen_urls:
                    continue
                seen_urls.add(img_url)
                records.append(
                    {
                        "gbifID": occ.get("gbifID"),
                        "countryCode": occ.get("countryCode", ""),
                        "stateProvince": occ.get("stateProvince", ""),
                        "decimalLatitude": occ.get("decimalLatitude"),
                        "decimalLongitude": occ.get("decimalLongitude"),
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


def download_image(session: requests.Session, url: str, dest: Path) -> bool:
    """Download a single image if missing and valid."""
    if dest.exists() and dest.stat().st_size > 1024:
        return True
    try:
        r = session.get(url, timeout=25)
        r.raise_for_status()
        content_type = r.headers.get("Content-Type", "").lower()
        if "image" not in content_type and not url.lower().endswith((".jpg", ".jpeg", ".png")):
            return False
        dest.parent.mkdir(parents=True, exist_ok=True)
        dest.write_bytes(r.content)
        return dest.stat().st_size > 1024
    except Exception:
        return False


def main() -> None:
    parser = argparse.ArgumentParser(description="Download Colombian & global GBIF fungi dataset.")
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
    parser.add_argument("--max-per-species", type=int, default=200)
    parser.add_argument("--country-priority", type=str, default="CO")
    parser.add_argument("--metadata-only", action="store_true", help="Write manifest without downloading JPGs.")
    args = parser.parse_args()

    catalog = json.loads(args.catalog.read_text(encoding="utf-8"))
    species_list = catalog.get("species", [])

    session = requests.Session()
    session.headers.update({"User-Agent": "FungiColombia-App/0.1 (academic-research)"})

    manifest_rows: list[dict[str, Any]] = []
    args.output_dir.mkdir(parents=True, exist_ok=True)

    for entry in species_list:
        sci_name = entry["scientific_name"]
        slug = entry["id"]
        taxon_key = resolve_taxon_key(session, sci_name)
        if not taxon_key:
            print(f"[SKIP] No GBIF taxonKey found for {sci_name}")
            continue

        # 1) Prioritize real observations from target country (validation / local test pool)
        co_records = fetch_occurrences(
            session, taxon_key, limit_needed=args.max_per_species, country=args.country_priority
        )
        for rec in co_records:
            rec["split_hint"] = f"local_{args.country_priority.lower()}"

        # 2) Top up from Global / Neotropical pool if local samples < target
        remaining = max(0, args.max_per_species - len(co_records))
        global_records: list[dict[str, Any]] = []
        if remaining > 0:
            raw_global = fetch_occurrences(session, taxon_key, limit_needed=remaining + 40, country=None)
            seen_ids = {r["gbifID"] for r in co_records}
            for rec in raw_global:
                if rec["gbifID"] in seen_ids:
                    continue
                rec["split_hint"] = "global_train_pool"
                global_records.append(rec)
                if len(global_records) >= remaining:
                    break

        combined = co_records + global_records
        print(f"[{sci_name}] taxonKey={taxon_key} | {args.country_priority}={len(co_records)} | global_fill={len(global_records)}")

        for idx, rec in enumerate(combined):
            rel_path = Path("images") / slug / f"{rec['gbifID']}_{idx}.jpg"
            ok = True
            if not args.metadata_only:
                ok = download_image(session, rec["image_url"], args.output_dir / rel_path)
            if ok:
                manifest_rows.append(
                    {
                        "species_id": slug,
                        "scientific_name": sci_name,
                        "toxicity": entry["toxicity_level"],
                        "gbifID": rec["gbifID"],
                        "countryCode": rec["countryCode"],
                        "stateProvince": rec["stateProvince"],
                        "split_hint": rec["split_hint"],
                        "license": rec["license"],
                        "image_url": rec["image_url"],
                        "local_path": str(rel_path).replace("\\", "/"),
                    }
                )

    manifest_path = args.output_dir / "manifest.csv"
    fieldnames = [
        "species_id",
        "scientific_name",
        "toxicity",
        "gbifID",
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
