import pytest
from fastapi.testclient import TestClient

from app.config import ConfigError, load_settings
from app.main import create_app
from app.security import check_password

GOOD_KEY = "x" * 40


@pytest.fixture
def client(tmp_path, monkeypatch):
    monkeypatch.setenv("SECRET_KEY", GOOD_KEY)
    monkeypatch.setenv("DB_URL", "sqlite://")
    monkeypatch.setenv("STORAGE_BACKEND", "local")
    monkeypatch.setenv("BUCKET", str(tmp_path / "uploads"))
    monkeypatch.setenv("APP_OWNER", "Test Student 123")
    with TestClient(create_app()) as c:
        yield c


def test_health_and_ready(client):
    assert client.get("/healthz").json() == {"status": "ok"}
    r = client.get("/readyz")
    assert r.status_code == 200
    assert r.json()["checks"] == {"db": True, "storage": True}


def test_home_and_info_show_owner(client):
    assert "Test Student 123" in client.get("/").text
    info = client.get("/info").json()
    assert info["owner"] == "Test Student 123"
    assert info["db_engine"] == "sqlite"


def test_booths_crud(client):
    r = client.post("/api/booths", json={"company": "Kaspi.kz", "booth_number": "A-12", "description": "backend"})
    assert r.status_code == 201
    booth_id = r.json()["id"]
    got = client.get(f"/api/booths/{booth_id}").json()
    assert got["company"] == "Kaspi.kz"
    assert got["booth_number"] == "A-12"
    r = client.put(f"/api/booths/{booth_id}", json={"company": "Kaspi.kz", "booth_number": "B-03"})
    assert r.json()["booth_number"] == "B-03"
    assert len(client.get("/api/booths").json()) == 1
    assert client.delete(f"/api/booths/{booth_id}").status_code == 204
    assert client.get(f"/api/booths/{booth_id}").status_code == 404


def test_booth_requires_company(client):
    assert client.post("/api/booths", json={"booth_number": "C-1"}).status_code == 422


def test_attachment_roundtrip(client):
    booth_id = client.post("/api/booths", json={"company": "with brochure"}).json()["id"]
    r = client.post(f"/api/booths/{booth_id}/attachment", files={"file": ("a.txt", b"hello", "text/plain")})
    assert r.json()["attachment_name"] == "a.txt"
    assert client.get(f"/api/booths/{booth_id}/attachment").content == b"hello"


def test_metrics(client):
    client.post("/api/booths", json={"company": "m"})
    body = client.get("/metrics").text
    assert "http_requests_total" in body
    assert "booths_total 1.0" in body
    assert "db_up 1.0" in body


def test_default_app_name_is_theme(client):
    assert "Career Fair Booths" in client.get("/").text
    assert client.get("/info").json()["app"] == "Career Fair Booths"


def test_password_checker(client):
    weak = client.post("/api/admin/check-password", json={"password": "password"}).json()
    assert weak["ok"] is False
    assert weak["rules"]["not_common"] is False
    assert check_password("Short1!", min_length=12)["rules"]["min_length"] is False


def test_password_policy_variant_16_no_symbol(client):
    def check(pw: str) -> dict:
        return client.post("/api/admin/check-password", json={"password": pw}).json()

    # 16+ chars, upper+lower+digit, no symbol -> accepted (symbol not required)
    strong = check("CareerFairBooths2026")
    assert strong["ok"] is True
    assert strong["min_length"] == 16
    assert strong["require_symbol"] is False
    assert strong["has_symbol"] is False
    # 15 chars -> rejected by length
    assert check("CareerFair20261")["rules"]["min_length"] is False
    assert check("CareerFair20261")["ok"] is False
    # 16+ chars but no digit / no upper -> rejected (digit: MySQL number_count=1)
    assert check("CareerFairBoothsX")["ok"] is False
    assert check("CareerFairBoothsX")["rules"]["has_digit"] is False
    assert check("careerfairbooths2026")["ok"] is False
    # common password padded to 16 -> rejected
    assert check("passwordpassword")["ok"] is False


def test_password_symbol_can_be_required():
    assert check_password("CareerFairBooths2026", require_symbol=True)["ok"] is False
    assert check_password("CareerFair!Booths2026", require_symbol=True)["ok"] is True


def test_secret_key_required(monkeypatch):
    monkeypatch.setenv("DB_URL", "sqlite://")
    monkeypatch.setenv("SECRET_KEY", "too-short")
    with pytest.raises(ConfigError):
        load_settings()


def test_secrets_from_files(tmp_path, monkeypatch):
    (tmp_path / "key").write_text(GOOD_KEY + "\n")
    (tmp_path / "pw").write_text("p@ss/word")
    monkeypatch.delenv("SECRET_KEY", raising=False)
    monkeypatch.setenv("SECRET_KEY_FILE", str(tmp_path / "key"))
    monkeypatch.setenv("DB_PASSWORD_FILE", str(tmp_path / "pw"))
    monkeypatch.setenv("DB_URL", "postgresql+psycopg://app_rw:${DB_PASSWORD}@db:5432/campus")
    s = load_settings()
    assert s.secret_key == GOOD_KEY
    assert s.db_url == "postgresql+psycopg://app_rw:p%40ss%2Fword@db:5432/campus"
    assert s.db_engine == "postgresql"
