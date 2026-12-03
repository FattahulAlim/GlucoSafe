"""Pengujian menyeluruh Portal 5 Admin, Live Workbench, Model Registry, Audit Trail, dan Antislop."""

from pathlib import Path
import re
import pytest

from glucosafe import BASE_DIR, create_app
from glucosafe.auth import DEFAULT_ADMIN_INITIAL_PASSWORD, SEEDED_ADMINS


def _login(client, identity, password=DEFAULT_ADMIN_INITIAL_PASSWORD):
    page = client.get("/admin/login")
    csrf = re.search(r'name="csrf_token"\s+value="([^"]+)"', page.get_data(as_text=True)).group(1)
    res = client.post(
        "/admin/login",
        data={"identity": identity, "password": password, "csrf_token": csrf},
        follow_redirects=False,
    )
    return res, csrf


@pytest.fixture
def app_with_real_models(tmp_path):
    app = create_app(
        {
            "TESTING": True,
            "SECRET_KEY": "portal-test-secret",
            "SQLITE_DB_PATH": str(tmp_path / "portal.db"),
            "DISABLE_LOGIN_RATE_LIMIT": True,
        }
    )
    return app


def test_all_five_official_admins_can_login_by_username_and_email(app_with_real_models):
    assert len(SEEDED_ADMINS) == 5
    for spec in SEEDED_ADMINS:
        for ident in (spec["username"], spec["email"]):
            with app_with_real_models.test_client() as client:
                res, _ = _login(client, ident)
                assert res.status_code == 302
                assert "/admin/dashboard" in res.headers["Location"]

                dash = client.get("/admin/dashboard")
                assert dash.status_code == 200
                assert spec["full_name"] in dash.get_data(as_text=True)


def test_unauthenticated_and_invalid_login_blocked_and_audited(app_with_real_models):
    with app_with_real_models.test_client() as client:
        # API admin harus 401 saat anonim
        assert client.get("/admin/api/overview").status_code == 401
        assert client.get("/admin/api/telemetry").status_code == 401

        # Gagal login akun tidak terdaftar
        res_unknown, _ = _login(client, "orangasing@example.com", "salah123")
        assert res_unknown.status_code == 401

        # Gagal login sandi salah untuk akun resmi
        res_wrong, _ = _login(client, "mrayhan", "SandiSalah!")
        assert res_wrong.status_code == 401

        # Masuk valid lalu cek audit trail mencatat LOGIN_FAILED
        res_ok, _ = _login(client, "mrayhan")
        assert res_ok.status_code == 302
        audit = client.get("/admin/api/audit?action=LOGIN_FAILED").get_json()
        assert audit["success"] is True
        assert audit["data"]["total"] >= 2


def test_csrf_protection_enforced_on_admin_mutations(app_with_real_models):
    with app_with_real_models.test_client() as client:
        res_ok, _ = _login(client, "fattahul")
        assert res_ok.status_code == 302

        # Tanpa CSRF token harus 403
        res_wb = client.post("/admin/api/workbench/predict", json={"features": {}})
        assert res_wb.status_code == 403
        assert res_wb.get_json()["error"]["code"] == "INVALID_CSRF"

        res_sw = client.post("/admin/api/models/v1.0-svm/activate", json={})
        assert res_sw.status_code == 403


def test_live_workbench_prediction_telemetry_and_clinical_stats(app_with_real_models):
    with app_with_real_models.test_client() as client:
        res_ok, _ = _login(client, "mrayhan")
        assert res_ok.status_code == 302
        dash_html = client.get("/admin/dashboard").get_data(as_text=True)
        csrf = re.search(r'data-csrf="([^"]+)"', dash_html).group(1)

        payload = {
            "features": {
                "Sex": 1,
                "Age": 10,
                "GenHlth": 4,
                "height_cm": 166,
                "weight_kg": 94,
                "MentHlth": 10,
                "PhysHlth": 14,
                "HighBP": 1,
                "HighChol": 1,
                "Stroke": 0,
                "HeartDiseaseorAttack": 1,
                "DiffWalk": 1,
                "Smoker": 1,
                "PhysActivity": 0,
                "Fruits": 0,
                "Veggies": 1,
            }
        }
        res = client.post(
            "/admin/api/workbench/predict",
            json=payload,
            headers={"X-CSRF-Token": csrf},
        )
        assert res.status_code == 200
        body = res.get_json()
        assert body["success"] is True
        data = body["data"]
        assert data["risk_label"] in ("Rendah", "Sedang", "Tinggi")
        assert data["model_version"] == "v1.1-ann"
        assert data["latency_ms"] >= 0
        assert data["bmi_category"] == "Obesitas"
        assert len(data["recommendations"]) >= 1

        # Cek statistik klinis otomatis terisi
        stats = client.get("/admin/api/clinical-stats").get_json()["data"]
        assert stats["total_records"] == 1
        age_10 = next(a for a in stats["by_age"] if a["age_code"] == 10)
        assert age_10["count"] == 1


def test_model_registry_live_switch_and_benchmark_guard(app_with_real_models):
    with app_with_real_models.test_client() as client:
        _login(client, "irfanpandu")
        dash_html = client.get("/admin/dashboard").get_data(as_text=True)
        csrf = re.search(r'data-csrf="([^"]+)"', dash_html).group(1)

        models = client.get("/admin/api/models").get_json()["data"]["items"]
        assert len(models) == 5

        # Benchmark tanpa artefak harus ditolak (400)
        res_bench = client.post(
            "/admin/api/models/bench-knn-241/activate",
            json={},
            headers={"X-CSRF-Token": csrf},
        )
        assert res_bench.status_code == 400
        assert res_bench.get_json()["error"]["code"] == "NOT_DEPLOYABLE"

        # Tukar ke v1.0-svm (artefak cadangan nyata)
        res_svm = client.post(
            "/admin/api/models/v1.0-svm/activate",
            json={},
            headers={"X-CSRF-Token": csrf},
        )
        assert res_svm.status_code == 200
        assert res_svm.get_json()["data"]["overview"]["model_status"]["version"] == "v1.0-svm"

        # Kembalikan ke v1.1-ann
        res_ann = client.post(
            "/admin/api/models/v1.1-ann/activate",
            json={},
            headers={"X-CSRF-Token": csrf},
        )
        assert res_ann.status_code == 200
        assert res_ann.get_json()["data"]["overview"]["model_status"]["version"] == "v1.1-ann"


def test_admin_change_password_and_relogin(app_with_real_models):
    with app_with_real_models.test_client() as client:
        _login(client, "maulidya")
        dash_html = client.get("/admin/dashboard").get_data(as_text=True)
        csrf = re.search(r'data-csrf="([^"]+)"', dash_html).group(1)

        # Gagal sandi lama salah
        bad = client.post(
            "/admin/api/account/password",
            json={
                "current_password": "salah",
                "new_password": "NewPassword#99",
                "confirm_password": "NewPassword#99",
            },
            headers={"X-CSRF-Token": csrf},
        )
        assert bad.status_code == 400

        # Berhasil ubah sandi
        ok = client.post(
            "/admin/api/account/password",
            json={
                "current_password": DEFAULT_ADMIN_INITIAL_PASSWORD,
                "new_password": "NewPassword#99",
                "confirm_password": "NewPassword#99",
            },
            headers={"X-CSRF-Token": csrf},
        )
        assert ok.status_code == 200

        # Logout lalu login dengan sandi baru
        out = client.post("/admin/logout", data={"csrf_token": csrf})
        assert out.status_code == 302
        assert client.get("/admin/dashboard").status_code == 302

        relogin, _ = _login(client, "maulidya", "NewPassword#99")
        assert relogin.status_code == 302
        assert "/admin/dashboard" in relogin.headers["Location"]


def test_no_em_dash_in_templates_and_frontend_assets():
    """Verifikasi otomatis aturan antislop R-02 (bebas em dash di seluruh UI)."""
    templates_dir = Path(BASE_DIR) / "glucosafe" / "templates"
    js_dir = Path(BASE_DIR) / "glucosafe" / "static" / "js"
    for folder in (templates_dir, js_dir):
        for file_path in folder.rglob("*"):
            if file_path.is_file():
                text = file_path.read_text(encoding="utf-8")
                assert "\u2014" not in text, f"Ditemukan em dash di {file_path}"
                assert "&mdash;" not in text, f"Ditemukan &mdash; di {file_path}"
