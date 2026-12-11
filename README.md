# FungiColombia-App (Plan B — Colombian Wild & Agro Fungi Offline Mobile App)

Offline Flutter mobile application (Android & iOS) and ML transfer-learning pipeline adapting the **FungiTastic Biosecurity Benchmark** (`YOLOv8s-Cls`, `PVT v2 B2`) from European macrofungi to **Colombian wild and agro-relevant fungi** using curated GBIF + iNaturalist data and voluntary citizen-science collection via Supabase.

---

## Descargas (GitHub Releases)

Las compilaciones oficiales listas para instalar se publican en **[Releases](https://github.com/Luxury213/FungiColombia-App/releases)**:

- **Android:** descarga `app-arm64-v8a-release.apk` (celulares modernos) o `app-armeabi-v7a-release.apk` / `app-x86_64-release.apk`.
- **iPhone (iOS):** descarga `FungiColombia-iOS-unsigned.ipa` desde el último Release e instálalo usando **Sideloadly** o **AltStore** (requiere renovar firma gratuita cada 7 días sin cuenta Apple Developer paga).

> Para historial detallado de versiones y cambios, consulta [`CHANGELOG.md`](CHANGELOG.md).

---

## Why Plan B (GBIF Colombia + iNaturalist + Global Pool)

Direct deployment of the FungiTastic 15-class European models in Colombia fails for local biodiversity: across GBIF (`country=CO`, `mediaType=StillImage`), only *Amanita muscaria* (1,221 observations) had substantial Colombian coverage among the original 15 FungiTastic species. Plan B solves this by:

1. Reusing trained FungiTastic weights ([Release `v1.0.0-weights`](https://github.com/Luxury213/FungiTastic-Biosecurity-Benchmark/releases/tag/v1.0.0-weights): `YOLOv8s_27150_best.pt`, `PVT_v2_B2_best.pt`) as transfer-learning backbones.
2. Curating **16,573 licensed images** (`600/species` cap across 27 species, `373` for endemic *Macrolepiota colombiana*) from **GBIF + iNaturalist** covering **28 Colombian macrofungi species** (`v1.0.0`), prioritizing real `country=CO` samples in Val/Test.
3. Training & comparing **`YOLOv8s-Cls`** (`92.6%` Val Top-1 in v1 `28` classes; **`84.87%` Test Top-1 / `96.80%` Top-5 / `95.57%` Top-3 Biosecurity Recall** across `5,717` test images in v2 **`66` classes**) in Google Colab Pro, then exporting to **ONNX** for offline mobile execution.
4. Incremental v2 catalog & training notebooks: [`ml_pipeline/especies_colombia_v2_66.json`](ml_pipeline/especies_colombia_v2_66.json) and [`ml_pipeline/Colab_Train_v2_66_FungiColombia.ipynb`](ml_pipeline/Colab_Train_v2_66_FungiColombia.ipynb).

---

## Implemented Offline Mobile App (`mobile_flutter/`)

- **100% Offline ONNX Inference (`flutter_onnxruntime`):** Runs `224x224` EXIF-oriented centered square crop + average-interpolated downscale inside a background `Isolate` (`lib/services/classifier_service.dart`).
- **Open-Set Rejection Gate (`lib/services/biosecurity_evaluator.dart`):** Flags *"Especie desconocida / Fuera de catálogo"* when `max(probabilities) < tau` (default `0.65`).
- **Top-3 Biosecurity Priority Alert:** Surfaces a high-visibility red warning banner if any Top-3 candidate (`>= 15%`) carries `biosecurity_alert: true`.
- **Simplified 4-Tab Field Interface (`lib/main.dart`):**
  - `Escáner`: minimal launch view (`Tomar foto` / `Galería`) + predictions & quick save.
  - `Guía`: offline Spanish catalog with search and risk/group filters.
  - `Bitácora`: offline SQLite field log, GPS capture, delete confirmation, CSV export, and Colab-ready Dataset ZIP export.
  - `Info`: photography tips, offline/Open-Set explanation, consent toggle, and medical disclaimer.
- **Automatic Background Cloud Sync (`lib/services/dataset_sync_service.dart`):**
  - When consent is enabled, saved observations stay in SQLite while offline and automatically upload to Supabase (`fungi-contributions` private bucket + `public.contributions` insert-only RLS) upon network recovery (`connectivity_plus` + app lifecycle observer).

---

## Repository Layout

```text
FungiColombia-App/
├── .github/workflows/
│   └── build-ios.yml                              # GitHub Actions macOS build for unsigned .ipa
├── backend_dataset/
│   ├── README.md                                  # Supabase + Colab v2 curation guide
│   └── supabase_schema.sql                        # contributions table + private bucket + anon RLS
├── ml_pipeline/
│   ├── Colab_Train_PlanB_FungiColombia.ipynb      # v1 (28 species) Colab Pro training
│   ├── Colab_Train_v2_51_FungiColombia.ipynb      # v2 intermediate (51 species) Colab Pro training
│   ├── Colab_Train_v2_66_FungiColombia.ipynb      # v2.0.0 (66 species) fast SSD Colab Pro training
│   ├── download_gbif_colombia.py                  # Incremental GBIF + iNaturalist downloader (--only-missing, --max-side)
│   ├── especies_colombia_v2_66.json               # Expanded 66-species Colombian catalog
│   ├── export_edge_model.py                       # ONNX (opset 17) + INT8 + ordered labels config
│   ├── sync_supabase_dataset.py                   # Downloads review_status=approved contributions for Colab
│   └── requirements.txt
├── mobile_flutter/
│   ├── pubspec.yaml
│   ├── assets/
│   │   ├── data/especies_colombia.json            # Active offline catalog (66 species in v2.0.0)
│   │   └── models/                                # fungicolombia.onnx + fungicolombia_config.json
│   ├── ios/Runner/Info.plist                      # iOS camera/gallery/location privacy descriptions
│   ├── lib/
│   │   ├── main.dart                              # Consent onboarding + 4-tab shell + auto-sync
│   │   ├── models/                                # FungiSpecies, PredictionResult, FieldObservation
│   │   ├── screens/                               # Scanner, Catalog, SpeciesDetail, History, Info
│   │   ├── services/                              # ClassifierService, BiosecurityEvaluator, LocalHistoryDb, DatasetSyncService
│   │   ├── theme/                                 # Botanical field design system
│   │   └── widgets/                               # Shared UI components & FungiMark
│   └── test/widget_test.dart                      # 8 unit tests covering catalog, Open-Set, ZIP, sync & preprocessing
├── CHANGELOG.md
├── ROADMAP_V2_ESPECIES_COLOMBIA.md
└── README.md
```

---

## Quickstart & Verification

### ML Pipeline (Python / Colab Pro)
```bash
pip install -r ml_pipeline/requirements.txt
python ml_pipeline/download_gbif_colombia.py --catalog ml_pipeline/especies_colombia_v2_51.json --max-per-species 600 --max-side 512 --only-missing
python ml_pipeline/export_edge_model.py --backend yolov8_cls --checkpoint path/to/best.pt
```

### Flutter App (Tested on Flutter 3.50.2 / Android SDK 36)
```bash
cd mobile_flutter
flutter pub get
flutter analyze   # 0 issues
flutter test      # 8/8 tests passing
flutter build apk --release --split-per-abi \
  --dart-define=SUPABASE_URL=... \
  --dart-define=SUPABASE_ANON_KEY=...
```
