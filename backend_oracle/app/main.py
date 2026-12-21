"""FungiColombia Oracle Cloud Always Free backend:
- Public Landing Page (/) with direct APK download
- Public Privacy Policy (/privacy) for Google Play Store
- Health endpoint (/health)
- Voluntary contribution upload API (POST /api/v1/contributions)
- Private HTTP Basic Auth curation panel (/admin) + manifest.csv export for Colab v3
"""

from __future__ import annotations

import csv
import html
import io
import os
import re
import secrets
import sqlite3
import uuid
from contextlib import contextmanager
from datetime import datetime, timezone
from pathlib import Path
from typing import Iterator
from urllib.parse import urlparse

from fastapi import Depends, FastAPI, File, Form, HTTPException, Query, Request, UploadFile, status
from fastapi.responses import FileResponse, HTMLResponse, PlainTextResponse, RedirectResponse, StreamingResponse
from fastapi.security import HTTPBasic, HTTPBasicCredentials
from PIL import Image, ImageOps, UnidentifiedImageError

DATA_DIR = Path(os.getenv("DATA_DIR", "/data"))
UPLOADS_DIR = DATA_DIR / "uploads"
DB_PATH = DATA_DIR / "fungicolombia.db"

ADMIN_USER = os.getenv("ADMIN_USER", "admin")
ADMIN_PASSWORD = os.getenv("ADMIN_PASSWORD", "")
APP_UPLOAD_TOKEN = os.getenv("APP_UPLOAD_TOKEN", "").strip()
APK_DOWNLOAD_URL = os.getenv(
    "APK_DOWNLOAD_URL",
    "https://github.com/Luxury213/FungiColombia-App/releases/latest/download/app-arm64-v8a-release.apk",
)
CONTACT_EMAIL = os.getenv("CONTACT_EMAIL", "contacto@fungicolombia.local")
APP_VERSION = os.getenv("APP_VERSION", "2.2.0")
MAX_UPLOAD_BYTES = 10 * 1024 * 1024  # 10 MB
MAX_STORAGE_BYTES = int(os.getenv("MAX_STORAGE_BYTES", str(2 * 1024 * 1024 * 1024)))  # 2 GB
MIN_IMAGE_DIM = 16
MAX_IMAGE_DIM = 8192
ALLOWED_TYPES = {"image/jpeg": ".jpg", "image/jpg": ".jpg", "image/png": ".png", "image/webp": ".webp"}

security = HTTPBasic()
app = FastAPI(
    title="FungiColombia API",
    version=APP_VERSION,
    docs_url=None,
    redoc_url=None,
    openapi_url=None,
)


def current_uploads_bytes() -> int:
    if not UPLOADS_DIR.exists():
        return 0
    return sum(p.stat().st_size for p in UPLOADS_DIR.rglob("*") if p.is_file())


def sanitize_image_to_jpeg(raw: bytes) -> bytes:
    """Validate real image bytes, strip all EXIF metadata, and re-encode as clean JPEG."""
    try:
        with Image.open(io.BytesIO(raw)) as im:
            im.load()
            w, h = im.size
            if not (MIN_IMAGE_DIM <= w <= MAX_IMAGE_DIM and MIN_IMAGE_DIM <= h <= MAX_IMAGE_DIM):
                raise ValueError("Dimensiones de imagen fuera de rango")
            oriented = ImageOps.exif_transpose(im)
            rgb = oriented.convert("RGB")
            out = io.BytesIO()
            rgb.save(out, format="JPEG", quality=90, optimize=True)
            return out.getvalue()
    except (UnidentifiedImageError, OSError, ValueError) as exc:
        raise HTTPException(
            status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE,
            detail="Archivo de imagen inválido o corrupto",
        ) from exc


def slugify_species(name: str) -> str:
    cleaned = re.sub(r"[^a-z0-9]+", "_", name.strip().lower()).strip("_")
    return cleaned[:80] or "unknown"


def init_db() -> None:
    DATA_DIR.mkdir(parents=True, exist_ok=True)
    UPLOADS_DIR.mkdir(parents=True, exist_ok=True)
    with sqlite3.connect(DB_PATH) as conn:
        conn.execute("PRAGMA journal_mode=WAL;")
        conn.execute(
            """
            CREATE TABLE IF NOT EXISTS contributions (
                id TEXT PRIMARY KEY,
                created_at TEXT NOT NULL,
                predicted_species TEXT NOT NULL,
                confirmed_species TEXT NOT NULL,
                confidence REAL NOT NULL,
                is_unknown INTEGER NOT NULL DEFAULT 0,
                biosecurity_alert INTEGER NOT NULL DEFAULT 0,
                latitude REAL,
                longitude REAL,
                storage_path TEXT NOT NULL,
                review_status TEXT NOT NULL DEFAULT 'pending'
                    CHECK (review_status IN ('pending', 'approved', 'rejected')),
                reviewer_species TEXT,
                app_version TEXT NOT NULL DEFAULT '2.2.0'
            )
            """
        )
        conn.commit()


@contextmanager
def get_db() -> Iterator[sqlite3.Connection]:
    init_db()
    conn = sqlite3.connect(DB_PATH)
    conn.row_factory = sqlite3.Row
    try:
        yield conn
    finally:
        conn.close()


def require_admin(credentials: HTTPBasicCredentials = Depends(security)) -> str:
    if not ADMIN_PASSWORD or ADMIN_PASSWORD == "CAMBIA_ESTA_CLAVE_FUERTE":
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="ADMIN_PASSWORD no está configurada en .env del servidor.",
        )
    ok_user = secrets.compare_digest(credentials.username.encode("utf-8"), ADMIN_USER.encode("utf-8"))
    ok_pass = secrets.compare_digest(credentials.password.encode("utf-8"), ADMIN_PASSWORD.encode("utf-8"))
    if not (ok_user and ok_pass):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Credenciales inválidas",
            headers={"WWW-Authenticate": 'Basic realm="FungiColombia Admin"'},
        )
    return credentials.username


@app.on_event("startup")
def on_startup() -> None:
    init_db()


@app.get("/health")
def health() -> dict[str, object]:
    with get_db() as conn:
        rows = conn.execute(
            "SELECT review_status, COUNT(*) AS cnt FROM contributions GROUP BY review_status"
        ).fetchall()
    counts = {r["review_status"]: int(r["cnt"]) for r in rows}
    return {
        "status": "ok",
        "version": APP_VERSION,
        "contributions": {
            "pending": counts.get("pending", 0),
            "approved": counts.get("approved", 0),
            "rejected": counts.get("rejected", 0),
        },
    }


@app.get("/", response_class=HTMLResponse)
def landing_page() -> str:
    apk = html.escape(APK_DOWNLOAD_URL)
    ver = html.escape(APP_VERSION)
    return f"""<!doctype html>
<html lang="es">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1" />
  <title>FungiColombia — Guía micológica offline</title>
  <style>
    :root {{ --forest:#1D3C2E; --paper:#F6F4EF; --ink:#1B241E; --muted:#56635B; --ochre:#D6A64F; --card:#FFFFFF; --line:#DFDDD4; }}
    * {{ box-sizing:border-box; }}
    body {{ margin:0; font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif; background:var(--paper); color:var(--ink); line-height:1.55; }}
    .wrap {{ max-width:860px; margin:0 auto; padding:40px 20px 64px; }}
    .hero {{ background:var(--forest); color:#fff; border-radius:24px; padding:40px 28px; }}
    .eyebrow {{ font-size:12px; letter-spacing:2px; font-weight:700; color:var(--ochre); text-transform:uppercase; }}
    h1 {{ font-size:clamp(30px,5vw,44px); margin:12px 0; line-height:1.1; }}
    .lead {{ font-size:17px; color:#E8EFEA; max-width:600px; margin-bottom:24px; }}
    .cta {{ display:inline-block; background:var(--ochre); color:#1B241E; font-weight:700; text-decoration:none; padding:14px 24px; border-radius:14px; font-size:16px; }}
    .sublink {{ display:inline-block; color:#DCE7DF; margin-left:16px; font-size:14px; }}
    .grid {{ display:grid; grid-template-columns:repeat(auto-fit,minmax(220px,1fr)); gap:16px; margin-top:24px; }}
    .card {{ background:var(--card); border:1px solid var(--line); border-radius:18px; padding:20px; }}
    .stat {{ font-size:28px; font-weight:800; color:var(--forest); }}
    .muted {{ color:var(--muted); font-size:14px; }}
    .steps {{ margin-top:28px; }}
    .notice {{ margin-top:24px; background:#FDF3E7; border:1px solid #EBD1B1; border-radius:14px; padding:16px 18px; font-size:14px; }}
    footer {{ margin-top:36px; font-size:13px; color:var(--muted); display:flex; gap:18px; flex-wrap:wrap; }}
    footer a {{ color:var(--forest); }}
  </style>
</head>
<body>
  <main class="wrap">
    <section class="hero">
      <div class="eyebrow">Ciencia ciudadana · Colombia · v{ver}</div>
      <h1>FungiColombia</h1>
      <p class="lead">Identificación educativa de 66 especies de macrohongos frecuentes en Colombia, 100% offline en tu celular y con alertas prioritarias de bioseguridad.</p>
      <a class="cta" href="{apk}">Descargar APK para Android (v{ver})</a>
      <a class="sublink" href="https://github.com/Luxury213/FungiColombia-App">Ver código en GitHub</a>
    </section>

    <section class="grid">
      <div class="card">
        <div class="stat">66</div>
        <strong>Especies offline</strong>
        <p class="muted">Catálogo en español con miniaturas de referencia, hábitat en Colombia y notas de seguridad.</p>
      </div>
      <div class="card">
        <div class="stat">95.6%</div>
        <strong>Alerta de bioseguridad</strong>
        <p class="muted">Recall Top-3 en pruebas sobre las 12 especies tóxicas o psicoactivas del catálogo.</p>
      </div>
      <div class="card">
        <div class="stat">100%</div>
        <strong>Sin internet en campo</strong>
        <p class="muted">Modelo YOLOv8s-Cls en ONNX (19.7 MB) ejecutado localmente en el teléfono.</p>
      </div>
    </section>

    <section class="card steps">
      <h2>Cómo instalar en Android (3 pasos)</h2>
      <ol>
        <li>Toca <strong>Descargar APK para Android</strong> arriba.</li>
        <li>Abre el archivo <code>app-arm64-v8a-release.apk</code> desde tus descargas.</li>
        <li>Si Android lo solicita, activa <em>Permitir instalar apps desde esta fuente</em> y confirma.</li>
      </ol>
    </section>

    <div class="notice">
      <strong>Aviso importante:</strong> FungiColombia es una herramienta educativa y de tamizaje visual. Ninguna clasificación automática confirma si un hongo silvestre es comestible.
    </div>

    <footer>
      <a href="/privacy">Política de Privacidad</a>
      <a href="https://github.com/Luxury213/FungiColombia-App/releases">Versiones anteriores</a>
      <span>Universidad Santiago de Cali · Proyecto FungiTastic</span>
    </footer>
  </main>
</body>
</html>"""


@app.get("/privacy", response_class=HTMLResponse)
def privacy_policy() -> str:
    email = html.escape(CONTACT_EMAIL)
    return f"""<!doctype html>
<html lang="es">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1" />
  <title>Política de Privacidad — FungiColombia</title>
  <style>
    body {{ margin:0; font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",Roboto,sans-serif; background:#F6F4EF; color:#1B241E; line-height:1.65; }}
    main {{ max-width:760px; margin:0 auto; padding:40px 20px 64px; }}
    h1 {{ color:#1D3C2E; }}
    h2 {{ color:#1D3C2E; margin-top:28px; font-size:20px; }}
    a {{ color:#1D3C2E; }}
    .box {{ background:#fff; border:1px solid #DFDDD4; border-radius:16px; padding:24px; }}
  </style>
</head>
<body>
  <main>
    <div class="box">
      <p><a href="/">← Volver a FungiColombia</a></p>
      <h1>Política de Privacidad — FungiColombia</h1>
      <p><strong>Última actualización:</strong> 20 de diciembre de 2026</p>

      <h2>1. Datos que NO recopilamos</h2>
      <p>FungiColombia no solicita cuentas, correos electrónicos, nombres, números de teléfono, contactos ni identificadores publicitarios.</p>

      <h2>2. Permisos del dispositivo</h2>
      <ul>
        <li><strong>Cámara y galería:</strong> se usan únicamente para analizar fotografías de hongos de forma local (offline) en tu dispositivo.</li>
        <li><strong>Ubicación (opcional):</strong> si la autorizas, se guarda de forma local en tu bitácora SQLite para recordar dónde realizaste un avistamiento.</li>
        <li><strong>Internet:</strong> solo se usa si activas el permiso voluntario de contribución científica para subir hallazgos pendientes cuando recuperes conexión.</li>
      </ul>

      <h2>3. Contribuciones voluntarias al dataset</h2>
      <p>Al abrir la app por primera vez (y en cualquier momento desde las pestañas <em>Bitácora</em> o <em>Info</em>), puedes elegir si deseas contribuir al entrenamiento de futuras versiones del modelo colombiano. Si activas el permiso, las fotos guardadas posteriormente, su etiqueta de especie, la confianza del modelo y la ubicación disponible se envían automáticamente cuando haya conexión. Las imágenes pasan por revisión humana antes de integrarse a un dataset académico.</p>

      <h2>4. Almacenamiento y eliminación</h2>
      <p>Puedes desactivar el permiso en cualquier momento y eliminar cualquier hallazgo de tu bitácora local. Las fotos enviadas previamente con consentimiento se almacenan en infraestructura privada de investigación (Supabase / servidor privado de FungiColombia) sin datos que identifiquen personalmente al usuario.</p>

      <h2>5. Aviso educativo y de bioseguridad</h2>
      <p>FungiColombia es una herramienta educativa y de tamizaje visual. Nunca debe utilizarse para determinar si un hongo silvestre es apto para el consumo humano o animal.</p>

      <h2>6. Contacto</h2>
      <p>Para dudas sobre privacidad o solicitudes relacionadas con este proyecto, escribe a: <a href="mailto:{email}">{email}</a>.</p>
    </div>
  </main>
</body>
</html>"""


@app.post("/api/v1/contributions", status_code=status.HTTP_201_CREATED)
async def create_contribution(
    image: UploadFile = File(...),
    predicted_species: str = Form(...),
    confirmed_species: str = Form(...),
    confidence: float = Form(...),
    is_unknown: bool = Form(False),
    biosecurity_alert: bool = Form(False),
    latitude: float | None = Form(None),
    longitude: float | None = Form(None),
    app_version: str = Form("2.2.0"),
    upload_token: str = Form(""),
) -> dict[str, str]:
    if APP_UPLOAD_TOKEN and not secrets.compare_digest(upload_token, APP_UPLOAD_TOKEN):
        raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Token inválido")

    content_type = (image.content_type or "").lower()
    ext = ALLOWED_TYPES.get(content_type)
    if not ext:
        raise HTTPException(status_code=status.HTTP_415_UNSUPPORTED_MEDIA_TYPE, detail="Solo se aceptan imágenes JPG/PNG/WebP")

    raw = await image.read(MAX_UPLOAD_BYTES + 1)
    if len(raw) == 0 or len(raw) > MAX_UPLOAD_BYTES:
        raise HTTPException(status_code=status.HTTP_413_REQUEST_ENTITY_TOO_LARGE, detail="Tamaño de imagen inválido (máx 10 MB)")

    clean_jpeg = sanitize_image_to_jpeg(raw)
    if current_uploads_bytes() + len(clean_jpeg) > MAX_STORAGE_BYTES:
        raise HTTPException(
            status_code=status.HTTP_507_INSUFFICIENT_STORAGE,
            detail="Cuota de almacenamiento alcanzada",
        )

    obs_id = str(uuid.uuid4())
    slug = slugify_species(confirmed_species or predicted_species)
    rel_path = f"{slug}/{obs_id}.jpg"
    dest = UPLOADS_DIR / rel_path
    dest.parent.mkdir(parents=True, exist_ok=True)
    dest.write_bytes(clean_jpeg)

    now_iso = datetime.now(timezone.utc).isoformat()
    with get_db() as conn:
        conn.execute(
            """
            INSERT INTO contributions (
                id, created_at, predicted_species, confirmed_species, confidence,
                is_unknown, biosecurity_alert, latitude, longitude,
                storage_path, review_status, app_version
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'pending', ?)
            """,
            (
                obs_id,
                now_iso,
                predicted_species.strip()[:120],
                confirmed_species.strip()[:120],
                max(0.0, min(1.0, float(confidence))),
                1 if is_unknown else 0,
                1 if biosecurity_alert else 0,
                latitude,
                longitude,
                rel_path,
                app_version.strip()[:32],
            ),
        )
        conn.commit()

    return {"id": obs_id, "status": "pending"}


@app.get("/admin", response_class=HTMLResponse)
def admin_dashboard(
    filter_status: str = Query("pending", pattern="^(pending|approved|rejected|all)$"),
    _user: str = Depends(require_admin),
) -> str:
    with get_db() as conn:
        if filter_status == "all":
            rows = conn.execute("SELECT * FROM contributions ORDER BY created_at DESC LIMIT 100").fetchall()
        else:
            rows = conn.execute(
                "SELECT * FROM contributions WHERE review_status = ? ORDER BY created_at DESC LIMIT 100",
                (filter_status,),
            ).fetchall()
        stats = {
            r["review_status"]: int(r["cnt"])
            for r in conn.execute("SELECT review_status, COUNT(*) AS cnt FROM contributions GROUP BY review_status").fetchall()
        }

    cards_html = []
    for r in rows:
        cid = html.escape(r["id"])
        pred = html.escape(r["predicted_species"])
        conf_sp = html.escape(r["reviewer_species"] or r["confirmed_species"])
        conf_pct = f"{float(r['confidence']) * 100:.1f}%"
        st = html.escape(r["review_status"])
        coords = (
            f"{float(r['latitude']):.4f}, {float(r['longitude']):.4f}"
            if r["latitude"] is not None and r["longitude"] is not None
            else "Sin GPS"
        )
        cards_html.append(
            f"""
            <article class="card">
              <img src="/admin/media/{cid}" alt="{conf_sp}" loading="lazy" />
              <div class="meta">
                <div><strong>{conf_sp}</strong> <span class="badge">{st}</span></div>
                <div class="muted">Predicho: {pred} ({conf_pct}) · {html.escape(coords)}</div>
                <form method="post" action="/admin/contributions/{cid}/review" class="actions">
                  <input type="text" name="reviewer_species" value="{conf_sp}" placeholder="Especie correcta" />
                  <button name="decision" value="approved" class="ok">Aprobar</button>
                  <button name="decision" value="rejected" class="no">Rechazar</button>
                </form>
              </div>
            </article>
            """
        )

    body_list = "\n".join(cards_html) or "<p class='muted'>No hay registros en esta categoría.</p>"
    return f"""<!doctype html>
<html lang="es">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width,initial-scale=1" />
  <title>Curación — FungiColombia Admin</title>
  <style>
    body {{ margin:0; font-family:-apple-system,BlinkMacSystemFont,"Segoe UI",sans-serif; background:#F6F4EF; color:#1B241E; }}
    main {{ max-width:980px; margin:0 auto; padding:28px 20px 64px; }}
    header {{ display:flex; justify-content:space-between; align-items:center; flex-wrap:wrap; gap:12px; }}
    nav a {{ margin-right:10px; color:#1D3C2E; font-weight:600; text-decoration:none; }}
    .card {{ background:#fff; border:1px solid #DFDDD4; border-radius:16px; padding:14px; display:flex; gap:16px; margin-top:14px; flex-wrap:wrap; }}
    .card img {{ width:150px; height:150px; object-fit:cover; border-radius:12px; background:#EAE8E1; }}
    .meta {{ flex:1; min-width:240px; }}
    .badge {{ background:#E8EFEA; color:#1D3C2E; padding:2px 8px; border-radius:99px; font-size:12px; }}
    .muted {{ color:#56635B; font-size:13px; margin:6px 0 12px; }}
    .actions {{ display:flex; gap:8px; flex-wrap:wrap; }}
    input {{ flex:1; min-width:180px; padding:8px 10px; border:1px solid #CFCBC0; border-radius:10px; }}
    button {{ padding:8px 14px; border:0; border-radius:10px; font-weight:700; cursor:pointer; }}
    .ok {{ background:#1D3C2E; color:#fff; }}
    .no {{ background:#9E2A2B; color:#fff; }}
    .export {{ background:#D6A64F; color:#1B241E; padding:8px 14px; border-radius:10px; text-decoration:none; font-weight:700; }}
  </style>
</head>
<body>
  <main>
    <header>
      <div>
        <h1>Panel de Curación Micológica</h1>
        <nav>
          <a href="/admin?filter_status=pending">Pendientes ({stats.get('pending', 0)})</a>
          <a href="/admin?filter_status=approved">Aprobadas ({stats.get('approved', 0)})</a>
          <a href="/admin?filter_status=rejected">Rechazadas ({stats.get('rejected', 0)})</a>
          <a href="/admin?filter_status=all">Todas</a>
        </nav>
      </div>
      <a class="export" href="/admin/export/manifest.csv">Exportar manifest.csv</a>
    </header>
    {body_list}
  </main>
</body>
</html>"""


@app.get("/admin/media/{obs_id}")
def admin_media(obs_id: str, _user: str = Depends(require_admin)) -> FileResponse:
    with get_db() as conn:
        row = conn.execute("SELECT storage_path FROM contributions WHERE id = ?", (obs_id,)).fetchone()
    if not row:
        raise HTTPException(status_code=404, detail="Registro no encontrado")
    target = (UPLOADS_DIR / row["storage_path"]).resolve()
    if not str(target).startswith(str(UPLOADS_DIR.resolve())) or not target.exists():
        raise HTTPException(status_code=404, detail="Archivo no encontrado")
    return FileResponse(target)


@app.post("/admin/contributions/{obs_id}/review")
def review_contribution(
    obs_id: str,
    request: Request,
    decision: str = Form(..., pattern="^(approved|rejected|pending)$"),
    reviewer_species: str = Form(""),
    _user: str = Depends(require_admin),
) -> RedirectResponse:
    expected_host = request.headers.get("host") or request.url.netloc
    for hdr_name in ("origin", "referer"):
        hdr_val = request.headers.get(hdr_name)
        if hdr_val:
            parsed_host = urlparse(hdr_val).netloc
            if parsed_host and parsed_host != expected_host:
                raise HTTPException(status_code=status.HTTP_403_FORBIDDEN, detail="Origen no permitido")
    with get_db() as conn:
        row = conn.execute("SELECT confirmed_species FROM contributions WHERE id = ?", (obs_id,)).fetchone()
        if not row:
            raise HTTPException(status_code=404, detail="Registro no encontrado")
        final_species = reviewer_species.strip()[:120] or row["confirmed_species"]
        conn.execute(
            "UPDATE contributions SET review_status = ?, reviewer_species = ? WHERE id = ?",
            (decision, final_species, obs_id),
        )
        conn.commit()
    return RedirectResponse(url="/admin?filter_status=pending", status_code=status.HTTP_303_SEE_OTHER)


@app.get("/admin/export/manifest.csv")
def export_approved_manifest(_user: str = Depends(require_admin)) -> StreamingResponse:
    with get_db() as conn:
        rows = conn.execute(
            "SELECT * FROM contributions WHERE review_status = 'approved' ORDER BY created_at ASC"
        ).fetchall()
    buf = io.StringIO()
    writer = csv.writer(buf)
    writer.writerow(
        [
            "id",
            "created_at",
            "species_label",
            "predicted_species",
            "confidence",
            "is_unknown",
            "biosecurity_alert",
            "latitude",
            "longitude",
            "storage_path",
            "app_version",
        ]
    )
    for r in rows:
        writer.writerow(
            [
                r["id"],
                r["created_at"],
                r["reviewer_species"] or r["confirmed_species"],
                r["predicted_species"],
                r["confidence"],
                r["is_unknown"],
                r["biosecurity_alert"],
                r["latitude"],
                r["longitude"],
                r["storage_path"],
                r["app_version"],
            ]
        )
    buf.seek(0)
    return StreamingResponse(
        iter([buf.getvalue()]),
        media_type="text/csv",
        headers={"Content-Disposition": 'attachment; filename="fungicolombia_approved_manifest.csv"'},
    )
