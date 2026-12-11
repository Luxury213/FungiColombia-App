"""Download approved community contributions from Supabase for FungiColombia v2 retraining.

Usage:
    set SUPABASE_URL=https://your-project.supabase.co
    set SUPABASE_SERVICE_KEY=your-service-role-key
    python ml_pipeline/sync_supabase_dataset.py --output-dir data/community_colombia
"""

from __future__ import annotations

import argparse
import csv
import os
import re
from pathlib import Path

import requests


def slugify(text: str) -> str:
    return re.sub(r"[^a-z0-9]+", "_", text.strip().lower()).strip("_")


def main() -> None:
    parser = argparse.ArgumentParser(description="Download approved Supabase fungi contributions.")
    parser.add_argument("--supabase-url", default=os.environ.get("SUPABASE_URL", ""))
    parser.add_argument("--service-key", default=os.environ.get("SUPABASE_SERVICE_KEY", ""))
    parser.add_argument("--bucket", default="fungi-contributions")
    parser.add_argument("--output-dir", type=Path, default=Path("data/community_colombia"))
    args = parser.parse_args()

    if not args.supabase_url or not args.service_key:
        raise SystemExit("Set SUPABASE_URL and SUPABASE_SERVICE_KEY environment variables (or flags).")

    base = args.supabase_url.rstrip("/")
    headers = {
        "apikey": args.service_key,
        "Authorization": f"Bearer {args.service_key}",
    }

    rows_resp = requests.get(
        f"{base}/rest/v1/contributions",
        headers=headers,
        params={"review_status": "eq.approved", "select": "*"},
        timeout=30,
    )
    rows_resp.raise_for_status()
    rows = rows_resp.json()
    print(f"Found {len(rows)} approved community contributions.")

    args.output_dir.mkdir(parents=True, exist_ok=True)
    manifest_rows = []

    for row in rows:
        species = (row.get("reviewer_species") or row.get("confirmed_species") or "").strip()
        storage_path = row.get("storage_path", "")
        if not species or not storage_path:
            continue

        slug = slugify(species)
        filename = Path(storage_path).name
        rel_path = Path("images") / slug / filename
        dest = args.output_dir / rel_path
        dest.parent.mkdir(parents=True, exist_ok=True)

        if not dest.exists():
            img_resp = requests.get(
                f"{base}/storage/v1/object/authenticated/{args.bucket}/{storage_path}",
                headers=headers,
                timeout=30,
            )
            if img_resp.status_code != 200:
                print(f"[SKIP] Failed {storage_path}: HTTP {img_resp.status_code}")
                continue
            dest.write_bytes(img_resp.content)

        manifest_rows.append(
            {
                "id": row.get("id"),
                "species_id": slug,
                "scientific_name": species,
                "predicted_species": row.get("predicted_species", ""),
                "confidence": row.get("confidence", 0.0),
                "latitude": row.get("latitude", ""),
                "longitude": row.get("longitude", ""),
                "local_path": str(rel_path).replace("\\", "/"),
            }
        )

    manifest_path = args.output_dir / "manifest.csv"
    with manifest_path.open("w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(
            f,
            fieldnames=[
                "id",
                "species_id",
                "scientific_name",
                "predicted_species",
                "confidence",
                "latitude",
                "longitude",
                "local_path",
            ],
        )
        writer.writeheader()
        writer.writerows(manifest_rows)

    print(f"Done. Saved {len(manifest_rows)} rows to {manifest_path}")


if __name__ == "__main__":
    main()
