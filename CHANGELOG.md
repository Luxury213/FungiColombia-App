# Changelog

Todos los cambios notables de **FungiColombia** se documentan en este archivo siguiendo [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [2.2.0] - 2026-12-20

### Security
- **Validación real de imágenes y limpieza EXIF (`backend_oracle/`):**
  - Verificación estricta del archivo recibido con `Pillow` (`16×16` a `8192×8192`), corrección de orientación y re-codificación a JPEG limpio eliminando todos los metadatos EXIF (modelo de cámara, hora, GPS embebido).
  - Archivos falsificados con `Content-Type: image/jpeg` ahora son rechazados con `HTTP 415`.
- **Protección contra abuso y llenado de disco:**
  - Cuota de almacenamiento configurable (`MAX_STORAGE_BYTES`, por defecto `2 GB`) en el backend (`HTTP 507` al superarla).
  - Rate limiting en Nginx (`10 req/min` en `/api/v1/contributions` con burst `5` y `5 req/min` en `/admin` con burst `10`, devolviendo `HTTP 429`).
- **Endurecimiento del servidor y cabeceras HTTP:**
  - Documentación pública Swagger/ReDoc/OpenAPI desactivada (`/docs`, `/redoc`, `/openapi.json` → `HTTP 404`).
  - `server_tokens off;` y cabeceras `Strict-Transport-Security`, `X-Content-Type-Options: nosniff`, `X-Frame-Options: DENY`, `Referrer-Policy: no-referrer` y `Permissions-Policy`.
- **Protección CSRF en `/admin`:**
  - `POST /admin/contributions/{obs_id}/review` valida `Origin`/`Referer` contra el host esperado (`HTTP 403` ante peticiones cruzadas).
- **Hardening en Android y repositorio:**
  - `android:allowBackup="false"` en `AndroidManifest.xml` para proteger la bitácora local SQLite frente a extracciones por ADB backup.
  - Exclusión preventiva en `.gitignore` para `*.key`, `*.pem`, `*.db`, `*.sqlite*`, `*.jks` y `*.keystore`.

### Changed
- **Migración de sincronización a Oracle Cloud Always Free (`DatasetSyncService`):**
  - La app Flutter sincroniza ahora aportes consentidos vía `POST multipart/form-data` directamente contra `https://fungicolombia.duckdns.org/api/v1/contributions` (con HTTPS Let's Encrypt automático).
  - `LocalHistoryDb` añade soporte `dbPathOverride` y `close()` para pruebas aisladas con SQLite temporal.
  - Declarada `http_parser: ^4.1.0` como dependencia directa en `pubspec.yaml`.
- Pruebas unitarias ampliadas en Flutter (`9/9`) y backend FastAPI (`4/4`).

## [2.1.0] - 2026-12-20

### Added
- **66 Miniaturas de Referencia Offline en la Guía (`1.47 MB` total):**
  - Descargadas con licencias abiertas (`CC0 / CC-BY / CC-BY-NC`) desde iNaturalist / GBIF (`ml_pipeline/fetch_species_thumbnails.py`), recortadas a `320×320` JPEG progresivo en `mobile_flutter/assets/species_thumbs/` con atribuciones en `assets/data/species_thumbs_attribution.json`.
  - Integradas en `CatalogScreen` (`60×60` redondeada con caché) y en `SpeciesDetailScreen` (banner fotográfico `220 px`).
- **Backend y Panel de Curación para Oracle Cloud Always Free (`backend_oracle/`):**
  - FastAPI + SQLite WAL + Docker Compose + Caddy (HTTPS automático), Landing Page `/` con descarga directa APK, Política de Privacidad pública `/privacy` lista para Google Play Store, API de aportes `POST /api/v1/contributions` y panel privado `/admin` (HTTP Basic Auth) para aprobar/corregir/rechazar fotos y exportar `manifest.csv`.
- **Calibración Empírica Open-Set (`ml_pipeline/calibrate_openset.py`):**
  - Evaluada con `24` hongos ciegos de 12 especies + `24` imágenes OOD de naturaleza colombiana (plantas, musgos, orquídeas, helechos, mariposas, pinos, bromelias).
  - Umbral calibrado de `0.65` → **`0.90`** (`OOD_reject: 79.17% → 100.00%`, `ID_acc_kept: 100.00%`, `Balanced: 83.33% → 89.58%`).

### Changed
- Actualizados `fungicolombia_config.json`, `BiosecurityEvaluator.defaultOpenSetThreshold` y `InfoScreen` al umbral calibrado `0.90` (`90 %`).
- Pruebas unitarias actualizadas para verificar existencia de las 66 miniaturas y consistencia del umbral `tau`.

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
