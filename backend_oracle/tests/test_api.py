"""Unit and integration tests for FungiColombia Oracle backend API & curation panel."""

from __future__ import annotations

import importlib
import io
from pathlib import Path

import pytest
from fastapi.testclient import TestClient
from PIL import Image


def make_test_jpeg(with_exif: bool = False) -> bytes:
    im = Image.new("RGB", (64, 64), color=(34, 120, 62))
    buf = io.BytesIO()
    if with_exif:
        exif = im.getexif()
        exif[271] = "TestCameraBrand"
        exif[272] = "TestModelX"
        im.save(buf, format="JPEG", exif=exif.tobytes())
    else:
        im.save(buf, format="JPEG")
    return buf.getvalue()


@pytest.fixture()
def client(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> TestClient:
    monkeypatch.setenv("DATA_DIR", str(tmp_path / "data"))
    monkeypatch.setenv("ADMIN_USER", "admin")
    monkeypatch.setenv("ADMIN_PASSWORD", "test-secret-123")
    monkeypatch.setenv("APP_UPLOAD_TOKEN", "")
    monkeypatch.setenv("CONTACT_EMAIL", "test@fungicolombia.local")
    monkeypatch.delenv("MAX_STORAGE_BYTES", raising=False)

    import app.main as main_mod

    importlib.reload(main_mod)
    return TestClient(main_mod.app)


def test_health_and_public_pages(client: TestClient) -> None:
    r = client.get("/health")
    assert r.status_code == 200
    body = r.json()
    assert body["status"] == "ok"
    assert body["contributions"] == {"pending": 0, "approved": 0, "rejected": 0}

    landing = client.get("/")
    assert landing.status_code == 200
    assert "FungiColombia" in landing.text
    assert "app-arm64-v8a-release.apk" in landing.text

    privacy = client.get("/privacy")
    assert privacy.status_code == 200
    assert "Política de Privacidad" in privacy.text
    assert "test@fungicolombia.local" in privacy.text

    # Public API docs must be disabled
    assert client.get("/docs").status_code == 404
    assert client.get("/redoc").status_code == 404
    assert client.get("/openapi.json").status_code == 404


def test_admin_requires_auth(client: TestClient) -> None:
    assert client.get("/admin").status_code == 401
    assert client.get("/admin", auth=("admin", "wrong")).status_code == 401
    ok = client.get("/admin", auth=("admin", "test-secret-123"))
    assert ok.status_code == 200
    assert "Panel de Curación Micológica" in ok.text


def test_upload_review_and_export_flow(client: TestClient) -> None:
    # Reject invalid MIME
    bad = client.post(
        "/api/v1/contributions",
        files={"image": ("note.txt", b"hello", "text/plain")},
        data={
            "predicted_species": "Amanita muscaria",
            "confirmed_species": "Amanita muscaria",
            "confidence": "0.95",
        },
    )
    assert bad.status_code == 415

    # Reject spoofed content-type
    spoof = client.post(
        "/api/v1/contributions",
        files={"image": ("evil.jpg", b"<html>evil</html>", "image/jpeg")},
        data={
            "predicted_species": "Amanita muscaria",
            "confirmed_species": "Amanita muscaria",
            "confidence": "0.95",
        },
    )
    assert spoof.status_code == 415

    # Valid upload with EXIF metadata -> stored JPEG must have EXIF stripped
    jpeg_with_exif = make_test_jpeg(with_exif=True)
    assert len(Image.open(io.BytesIO(jpeg_with_exif)).getexif()) > 0

    up = client.post(
        "/api/v1/contributions",
        files={"image": ("sample.jpg", jpeg_with_exif, "image/jpeg")},
        data={
            "predicted_species": "Suillus luteus",
            "confirmed_species": "Suillus luteus",
            "confidence": "0.97",
            "is_unknown": "false",
            "biosecurity_alert": "false",
            "latitude": "4.65",
            "longitude": "-74.05",
            "app_version": "2.1.0",
        },
    )
    assert up.status_code == 201
    obs_id = up.json()["id"]
    assert up.json()["status"] == "pending"

    # Health reflects pending=1
    assert client.get("/health").json()["contributions"]["pending"] == 1

    # Admin can fetch uploaded media and EXIF is stripped
    media = client.get(f"/admin/media/{obs_id}", auth=("admin", "test-secret-123"))
    assert media.status_code == 200
    stored_img = Image.open(io.BytesIO(media.content))
    assert stored_img.format == "JPEG"
    assert len(stored_img.getexif()) == 0

    # Cross-origin CSRF attempt must be rejected
    csrf = client.post(
        f"/admin/contributions/{obs_id}/review",
        data={"decision": "rejected", "reviewer_species": "Suillus luteus"},
        headers={"Origin": "https://evil.example"},
        auth=("admin", "test-secret-123"),
        follow_redirects=False,
    )
    assert csrf.status_code == 403

    # Admin approves and corrects species label
    rev = client.post(
        f"/admin/contributions/{obs_id}/review",
        data={"decision": "approved", "reviewer_species": "Suillus luteus"},
        auth=("admin", "test-secret-123"),
        follow_redirects=False,
    )
    assert rev.status_code == 303

    # Export manifest.csv contains the approved row
    csv_res = client.get("/admin/export/manifest.csv", auth=("admin", "test-secret-123"))
    assert csv_res.status_code == 200
    assert obs_id in csv_res.text
    assert "Suillus luteus" in csv_res.text
    assert client.get("/health").json()["contributions"]["approved"] == 1


def test_storage_quota_returns_507(tmp_path: Path, monkeypatch: pytest.MonkeyPatch) -> None:
    monkeypatch.setenv("DATA_DIR", str(tmp_path / "data"))
    monkeypatch.setenv("ADMIN_USER", "admin")
    monkeypatch.setenv("ADMIN_PASSWORD", "test-secret-123")
    monkeypatch.setenv("MAX_STORAGE_BYTES", "50")

    import app.main as main_mod

    importlib.reload(main_mod)
    c = TestClient(main_mod.app)

    res = c.post(
        "/api/v1/contributions",
        files={"image": ("sample.jpg", make_test_jpeg(), "image/jpeg")},
        data={
            "predicted_species": "Suillus luteus",
            "confirmed_species": "Suillus luteus",
            "confidence": "0.90",
        },
    )
    assert res.status_code == 507
