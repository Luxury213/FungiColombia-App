# FungiColombia-App (Plan B — Colombian Wild & Agro Fungi Offline Mobile App)

Offline Flutter mobile application and ML transfer-learning pipeline adapting the **FungiTastic Biosecurity Benchmark** (`YOLOv8s-Cls`, `MobileNetV2`, `PVT v2 B2`) from European macrofungi to **Colombian wild and agro-relevant fungi** using curated GBIF data.

---

## Why Plan B (GBIF Colombia + Global/LatAm Pool)
Direct deployment of the FungiTastic 15-class European models in Colombia fails for local biodiversity: across GBIF (`country=CO`, `mediaType=StillImage`), only *Amanita muscaria* (1,221 observations) has substantial Colombian coverage among the original 15 FungiTastic species. Plan B solves this by:
1. Reusing trained FungiTastic weights (`YOLOv8s-Cls` 92.01% Test Acc / 5.1M params, `MobileNetV2` 89.47% / 2.2M params, `PVT v2 B2` 94.38% Biosecurity Recall) as transfer-learning backbones.
2. Building a regional dataset from GBIF (`Global/Neotropical pool` for training + `country=CO` holdout observations for local validation) covering **28 curated Colombian macrofungi species** (`mobile_flutter/assets/data/especies_colombia.json`), including toxic/psychoactive biosecurity alerts (*Amanita muscaria*, *Chlorophyllum molybdites*, *Amanita flavoconia*, *Psilocybe cubensis*), agro/edible species (*Pleurotus ostreatus*, *Lactarius indigo*, *Coprinus comatus*, *Tremella fuciformis*), and native/polypore species (*Macrolepiota colombiana*, *Cookeina tricholoma*, *Schizophyllum commune*, *Ganoderma applanatum*).
3. Training & comparing **`PVT v2 B2`** (#1 Biosecurity SOTA) and **`YOLOv8s-Cls`** (#1 Edge candidate) in Google Colab Pro via [`ml_pipeline/Colab_Train_PlanB_FungiColombia.ipynb`](ml_pipeline/Colab_Train_PlanB_FungiColombia.ipynb), then exporting to **ONNX** with an **Open-Set rejection gate** for offline Flutter mobile inference.

---

## Repository Layout

```text
FungiColombia-App/
├── ml_pipeline/
│   ├── download_gbif_colombia.py   # Fetches GBIF observations (CO holdout + global fill) & manifest.csv
│   ├── export_edge_model.py        # Exports PyTorch / timm / YOLOv8-Cls to verified ONNX + JSON config
│   └── requirements.txt
├── mobile_flutter/
│   ├── ARCHITECTURE.md             # Offline Flutter inference & Open-Set biosecurity UI contract
│   └── assets/
│       ├── data/especies_colombia.json
│       └── models/                 # Place exported .onnx and _config.json here (gitignored)
├── .gitignore
└── README.md
```

---

## Quickstart (ML Pipeline)

1. Install ML dependencies:
   ```bash
   python -m venv .venv
   # Windows PowerShell: .venv\Scripts\Activate.ps1
   pip install -r ml_pipeline/requirements.txt
   ```
2. Preview GBIF Colombian + Global image availability (metadata manifest only):
   ```bash
   python ml_pipeline/download_gbif_colombia.py --max-per-species 150 --metadata-only
   ```
3. Download licensed images (`CC0`, `CC-BY`, `CC-BY-NC`) into `data/gbif_colombia/`:
   ```bash
   python ml_pipeline/download_gbif_colombia.py --max-per-species 300
   ```
4. Export fine-tuned checkpoint to ONNX:
   ```bash
   python ml_pipeline/export_edge_model.py --backend yolov8_cls --checkpoint path/to/best.pt
   ```

## Local Mobile Prerequisites (Next Phase)
Not yet installed on the current workstation:
- **Flutter SDK** + **Dart**
- **Android Studio / Android SDK + `adb`** (to run `flutter create mobile_flutter` and test on device/emulator)
