# Mobile App Architecture (`mobile_flutter/`)

## 1. Runtime & Offline Constraint
- Target framework: **Flutter** (Android / iOS) running fully offline on-device.
- Inference runtime: `onnxruntime` (or `tflite_flutter`) executing the exported 224x224 classifier bundled inside `assets/models/`.
- Catalog & bilingual Spanish safety metadata: `assets/data/especies_colombia.json`.

## 2. Inference & Safety Pipeline
1. **Image Capture:** Camera / gallery photo resized to `[224, 224]` RGB and normalized with `[mean, std]` specified in `fungicolombia_config.json`.
2. **On-Device Forward Pass:** Outputs softmax probabilities over the calibrated Colombian species list.
3. **Open-Set Rejection Gate (Mandatory):**
   - If `max(probabilities) < open_set_confidence_threshold` (default `0.65`, calibrated on holdout Colombian OOD photos), the UI **must** return `"Especie desconocida / Fuera de catálogo"` instead of forcing a closed-set match.
4. **Biosecurity Risk Priority:**
   - Any candidate within the top-3 with `biosecurity_alert: true` and probability `>= 0.15` surfaces an explicit red warning banner (*"Posible especie tóxica — no consumir"*).
   - Every prediction screen displays a persistent disclaimer that automated visual screening cannot determine edibility.
