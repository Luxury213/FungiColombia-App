# FungiColombia-App (Plan B — Colombian Wild & Agro Fungi Offline Mobile App)

Offline Flutter mobile application and ML transfer-learning pipeline adapting the **FungiTastic Biosecurity Benchmark** (`YOLOv8s-Cls`, `MobileNetV2`, `PVT v2 B2`) from European macrofungi to **Colombian wild and agro-relevant fungi** using curated GBIF + iNaturalist data.

---

## Why Plan B (GBIF Colombia + iNaturalist + Global Pool)
Direct deployment of the FungiTastic 15-class European models in Colombia fails for local biodiversity: across GBIF (`country=CO`, `mediaType=StillImage`), only *Amanita muscaria* (1,221 observations) has substantial Colombian coverage among the original 15 FungiTastic species. Plan B solves this by:
1. Reusing trained FungiTastic weights ([Release `v1.0.0-weights`](https://github.com/Luxury213/FungiTastic-Biosecurity-Benchmark/releases/tag/v1.0.0-weights): `YOLOv8s_27150_best.pt`, `PVT_v2_B2_best.pt`) as transfer-learning backbones.
2. Curating **16,573 licensed images** (`600/species` cap across 27 species, `373` for endemic *Macrolepiota colombiana*) from **GBIF + iNaturalist** covering **28 Colombian macrofungi species** (`mobile_flutter/assets/data/especies_colombia.json`), prioritizing real `country=CO` samples in Val/Test.
3. Training & comparing **`YOLOv8s-Cls`** (`92.6%` Val Top-1 / `99.3%` Top-5) and **`PVT v2 B2`** (`90.81%` peak Val Acc) in Google Colab Pro via [`ml_pipeline/Colab_Train_PlanB_FungiColombia.ipynb`](ml_pipeline/Colab_Train_PlanB_FungiColombia.ipynb), then exporting to **ONNX** for offline mobile execution.

---

## Implemented Offline Mobile App (`mobile_flutter/`)

- **100% Offline ONNX Inference (`flutter_onnxruntime`):** Runs `224x224` centered square crop + model-specific scaling (`[0, 1]` for YOLO / ImageNet mean-std for timm) inside a background `Isolate` (`lib/services/classifier_service.dart`).
- **Open-Set Rejection Gate (`lib/services/biosecurity_evaluator.dart`):** Flags *"Especie desconocida / Fuera de catálogo"* when `max(probabilities) < tau` (default `0.65`).
- **Top-3 Biosecurity Priority Alert:** Surfaces a high-visibility red warning banner if any Top-3 candidate (`>= 15%`) carries `biosecurity_alert: true`.
- **Colombian Field Guide (`28` Species in Spanish):** Offline search by scientific/common name and risk filters (`Todas`, `Alerta Tóxica`, `Comestible / Agro`, `Políporos / Nativas`).
- **Offline SQLite Field Log + Active Learning Dataset Export:**
  - One-time onboarding consent dialog stored in SQLite (`app_settings`) + toggle in `Bitácora`.
  - Species confirmation/correction dropdown before saving, optional offline GPS, delete confirmation, CSV export, and **Colab-ready Dataset ZIP** (`manifest.csv` + `images/<species_slug>/`) export.

---

## Repository Layout

```text
FungiColombia-App/
├── ml_pipeline/
│   ├── Colab_Train_PlanB_FungiColombia.ipynb  # Colab Pro transfer learning + ONNX export
│   ├── download_gbif_colombia.py              # Multithreaded GBIF + iNaturalist downloader (600/class)
│   ├── export_edge_model.py                   # ONNX (opset 17) + INT8 + ordered labels config
│   └── requirements.txt
├── mobile_flutter/
│   ├── ARCHITECTURE.md
│   ├── pubspec.yaml
│   ├── assets/
│   │   ├── data/especies_colombia.json        # 28 Colombian macrofungi species (Spanish)
│   │   └── models/                            # Place exported .onnx and _config.json here
│   ├── lib/
│   │   ├── main.dart                          # Onboarding consent + 3-tab navigation shell
│   │   ├── models/                            # FungiSpecies, PredictionResult, FieldObservation
│   │   ├── screens/                           # Scanner, Catalog, SpeciesDetail, History
│   │   └── services/                          # ClassifierService, BiosecurityEvaluator, CatalogRepository, LocalHistoryDb
│   └── test/widget_test.dart                  # 7 unit tests covering catalog, Open-Set, ZIP & preprocessing
├── .gitignore
└── README.md
```

---

## Quickstart & Verification

### ML Pipeline (Python / Colab Pro)
```bash
pip install -r ml_pipeline/requirements.txt
python ml_pipeline/download_gbif_colombia.py --max-per-species 600 --metadata-only
python ml_pipeline/export_edge_model.py --backend yolov8_cls --checkpoint path/to/best.pt
```

### Flutter App (Tested on Flutter 3.50.2 / Android SDK 36)
```bash
cd mobile_flutter
flutter pub get
flutter analyze   # 0 issues
flutter test      # 7/7 tests passing
flutter build apk --release
```
