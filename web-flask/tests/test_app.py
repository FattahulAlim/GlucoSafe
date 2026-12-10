"""Pengujian unit dan integrasi untuk portal admin dan API publik GlucoSafe."""

import io
import re
import pytest

from glucosafe import create_app
from glucosafe.auth import DEFAULT_ADMIN_INITIAL_PASSWORD
from glucosafe.batch_service import generate_sample_csv
from glucosafe.features import calculate_bmi, validate_features


def _extract_csrf(html: str) -> str:
    match = re.search(r'name="csrf_token"\s+value="([^"]+)"', html)
    assert match, "Token CSRF tidak ditemukan pada halaman."
    return match.group(1)


def _login_as_admin(client, identity="mrayhan", password=DEFAULT_ADMIN_INITIAL_PASSWORD):
    page = client.get("/admin/login")
    csrf = _extract_csrf(page.get_data(as_text=True))
    res = client.post(
        "/admin/login",
        data={"identity": identity, "password": password, "csrf_token": csrf},
        follow_redirects=True,
    )
    assert res.status_code == 200
    dash_html = res.get_data(as_text=True)
    csrf_dash = re.search(r'data-csrf="([^"]+)"', dash_html)
    return csrf_dash.group(1) if csrf_dash else csrf


@pytest.fixture
def client(tmp_path):
    empty_artifacts = tmp_path / "empty_artifacts"
    empty_artifacts.mkdir(parents=True, exist_ok=True)
    app = create_app(
        {
            "TESTING": True,
            "SECRET_KEY": "test-secret-key",
            "MODEL_DIR": str(empty_artifacts),
            "SQLITE_DB_PATH": str(tmp_path / "test_admin.db"),
            "DISABLE_LOGIN_RATE_LIMIT": True,
        }
    )
    with app.test_client() as client:
        yield client


def test_calculate_bmi():
    assert calculate_bmi(165.0, 70.0) == 25.7


def test_validate_features_valid():
    payload = {
        "HighBP": 0,
        "HighChol": 0,
        "BMI": 25.7,
        "Smoker": 0,
        "Stroke": 0,
        "HeartDiseaseorAttack": 0,
        "PhysActivity": 1,
        "Fruits": 1,
        "Veggies": 1,
        "GenHlth": 2,
        "MentHlth": 0,
        "PhysHlth": 0,
        "DiffWalk": 0,
        "Sex": 1,
        "Age": 5,
    }
    cleaned, errors = validate_features(payload)
    assert not errors
    assert cleaned["HighBP"] == 0
    assert cleaned["BMI"] == 25.7


def test_validate_features_derives_bmi_from_height_and_weight():
    payload = {
        "high_bp": 0,
        "high_chol": 0,
        "height_cm": 170,
        "weight_kg": 68,
        "smoker": 0,
        "stroke": 0,
        "heart_disease": 0,
        "phys_activity": 1,
        "fruits": 1,
        "veggies": 1,
        "gen_hlth": 2,
        "ment_hlth": 0,
        "phys_hlth": 0,
        "diff_walk": 0,
        "sex": 1,
        "age": 4,
    }
    cleaned, errors = validate_features(payload)
    assert not errors
    assert cleaned["BMI"] == 23.5


def test_home_redirects_to_admin_login_when_unauthenticated(client):
    res = client.get("/")
    assert res.status_code == 302
    assert "/admin/login" in res.headers["Location"]


def test_admin_dashboard_accessible_after_login(client):
    _login_as_admin(client)
    res = client.get("/admin/dashboard")
    assert res.status_code == 200
    html = res.get_data(as_text=True)
    assert "Konsol Evaluasi &amp; Telemetri Model ML" in html
    assert "Muhammad Rayhan Zamzami" in html
    assert "Live Clinical Workbench" in html


def test_sample_csv_download_requires_admin_and_works(client):
    anon = client.get("/sample.csv")
    assert anon.status_code == 302

    _login_as_admin(client)
    res = client.get("/sample.csv")
    assert res.status_code == 200
    assert res.mimetype == "text/csv"
    assert "HighBP,HighChol,BMI" in res.get_data(as_text=True)


def test_process_csv_upload_and_download_as_admin(client):
    csrf = _login_as_admin(client)
    sample = generate_sample_csv().encode("utf-8")
    data = {"csv_file": (io.BytesIO(sample), "test_data.csv"), "csrf_token": csrf}
    res = client.post(
        "/process",
        data=data,
        content_type="multipart/form-data",
        follow_redirects=True,
    )
    assert res.status_code == 200
    html = res.get_data(as_text=True)
    assert "Hasil Pengolahan Terbaru: test_data.csv" in html


def test_api_health_endpoint_stays_public(client):
    res = client.get("/api/health")
    assert res.status_code == 200
    body = res.get_json()
    assert body["success"] is True
    assert body["model_ready"] is False
    assert len(body["expected_features"]) == 15


def test_api_predict_when_model_not_ready_returns_503(client):
    payload = {
        "features": {
            "HighBP": 0,
            "HighChol": 0,
            "BMI": 25.7,
            "Smoker": 0,
            "Stroke": 0,
            "HeartDiseaseorAttack": 0,
            "PhysActivity": 1,
            "Fruits": 1,
            "Veggies": 1,
            "GenHlth": 2,
            "MentHlth": 0,
            "PhysHlth": 0,
            "DiffWalk": 0,
            "Sex": 1,
            "Age": 5,
        }
    }
    res = client.post("/api/predict", json=payload)
    assert res.status_code == 503
    body = res.get_json()
    assert body["success"] is False
    assert body["error"]["code"] == "MODEL_NOT_READY"


def test_fixed_user_id_extraction():
    from glucosafe.batch_service import _extract_user_id

    assert _extract_user_id({"user_id": "42"}, default_user_id=1) == 1
    assert _extract_user_id({"UserId": 7}, default_user_id=1) == 1
    assert _extract_user_id({"UserId": 7}, default_user_id=None) == 7
    assert _extract_user_id({}, default_user_id=5) == 5
    assert _extract_user_id({}, default_user_id=None) is None


def test_api_predict_requires_json_content_type(client):
    res = client.post("/api/predict", data="bukan-json", content_type="text/plain")
    assert res.status_code == 415
    body = res.get_json()
    assert body["success"] is False
    assert body["error"]["code"] == "UNSUPPORTED_MEDIA_TYPE"


def test_api_predict_missing_features_returns_400(client):
    res = client.post("/api/predict", json={"foo": "bar"})
    assert res.status_code == 400
    body = res.get_json()
    assert body["success"] is False
    assert body["error"]["code"] == "MISSING_FEATURES"


def test_api_predict_invalid_features_returns_400(client):
    res = client.post(
        "/api/predict",
        json={"features": {"HighBP": 99, "BMI": -5}},
    )
    assert res.status_code == 400
    body = res.get_json()
    assert body["success"] is False
    assert body["error"]["code"] == "VALIDATION_ERROR"
    assert "fields" in body["error"]