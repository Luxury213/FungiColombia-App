# Changelog

Todos los cambios notables de **FungiColombia** se documentan en este archivo siguiendo [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [2.0.0] - 2026-12-11

### Added
- **Modelo y Catálogo v2 de 66 Especies de Colombia (`YOLOv8s-Cls` ONNX, `19.7 MB`):**
  - Cobertura ampliada de 28 → **66 especies frecuentes en Colombia**, sumando especies verificadas en GBIF Colombia (*Morchella gracilis*, *Leratiomyces ceres*, *Tremella mesenterica*, *Lycoperdon perlatum*, *Amanita xylinivolva*, *Suillus luteus*, *Leucocoprinus birnbaumii*, *Amanita phalloides*, *Agaricus bisporus*, *Lentinula edodes*, etc.).
  - **12 especies críticas con `biosecurity_alert: true`**.
  - Métricas reales evaluadas sobre `5,717` imágenes de Test (priorizando `country=CO`): **`84.87%` Top-1 Accuracy**, **`96.80%` Top-5 Accuracy**, **`84.78%` Macro-F1** y **`95.57%` Recall de Alerta Roja Top-3** (`>= 15%`).
- **Pipeline Colab Pro optimizado:**
  - `ml_pipeline/download_gbif_colombia.py`: caché incremental (`--only-missing`) y escalado en descarga (`--max-side 512`).
  - `ml_pipeline/Colab_Train_v2_66_FungiColombia.ipynb`: copia segura al SSD NVMe local controlada contra fotos gigantes (`Image.MAX_IMAGE_PIXELS`).

### Changed
- `build-ios.yml` queda bajo ejecución manual (`workflow_dispatch`) para priorizar lanzamientos Android mientras se prueba en campo.

## [1.0.0] - 2026-12-11

### Added
- **Clasificador Offline 100% en Dispositivo (`YOLOv8s-Cls` ONNX):**
  - Modelo entrenado sobre 16,573 fotografías curadas de GBIF + iNaturalist para **28 especies de macrohongos presentes en Colombia** (`92.6%` Val Top-1 / `99.3%` Val Top-5).
  - Preprocesamiento con corrección EXIF (`bakeOrientation`), recorte cuadrado centrado y escalado `Interpolation.average` en segundo plano (`Isolate.run`).
- **Bioseguridad y Filtro Open-Set:**
  - Evaluación Open-Set (`maxProb < 0.65`) que reporta *"Especie desconocida / Fuera de catálogo"* ante incertidumbre alta o objetos fuera de dominio.
  - Alerta roja prioritaria cuando alguna especie tóxica o psicoactiva (`biosecurity_alert: true`) aparece en el Top-3 con `>= 15%`.
- **Interfaz de Campo en 4 Pestañas (`mobile_flutter/`):**
  - `Escáner` minimalista (`Tomar foto` / `Galería` + resultados y guardado en bitácora).
  - `Guía` offline en español con búsqueda y filtros por grupo/riesgo.
  - `Bitácora` local SQLite con GPS opcional, exportación `CSV` y empaquetado `Aportes ZIP`.
  - `Info` con consejos de captura, explicación técnica, aviso médico e interruptor de consentimiento.
- **Sincronización Automática con Supabase (`backend_dataset/`):**
  - Subida automática en segundo plano al recuperar conexión (`connectivity_plus` + `WidgetsBindingObserver`), almacenando fotos en bucket privado `fungi-contributions` y metadatos en `public.contributions` con políticas RLS de solo inserción anónima (`review_status = 'pending'`).
- **Distribución Multiplataforma:**
  - Builds release para Android (`arm64-v8a`, `armeabi-v7a`, `x86_64`) y workflow en GitHub Actions (`macos-latest`) para generar el paquete iOS (`FungiColombia-iOS-unsigned.ipa`).
