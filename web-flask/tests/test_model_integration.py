"""Test integrasi inferensi batch, API mobile + telemetri, dan sinkronisasi DB."""

import io
import json
import re

from glucosafe import create_app
from glucosafe.auth import DEFAULT_ADMIN_INITIAL_PASSWORD
from glucosafe.batch_service import generate_sample_csv


class FakeModel:
    def predict(self, X):
        return [1 if row[2] > 25 or row[0] == 1 else 0 for row in X]

    def predict_proba(self, X):
        import numpy as np

        rows = []
        for row in X:
            p = 0.85 if (row[2] > 25 or row[0] == 1) else 0.15
            rows.append([1.0 - p, p])
        return np.array(rows)


def _login_admin(client):
    login_page = client.get("/admin/login")
    csrf = re.search(r'name="csrf_token"\s+value="([^"]+)"', login_page.get_data(as_text=True)).group(1)
    res = client.post(
        "/admin/login",
        data={
            "identity": "mrayhan",
            "password": DEFAULT_ADMIN_INITIAL_PASSWORD,
            "csrf_token": csrf,
        },
        follow_redirects=True,
    )
    assert res.status_code == 200
    return re.search(r'data-csrf="([^"]+)"', res.get_data(as_text=True)).group(1)


def test_batch_processing_and_public_api_with_loaded_model(tmp_path):
    import joblib

    artifacts_dir = tmp_path / "artifacts"
    artifacts_dir.mkdir()

    joblib.dump(FakeModel(), artifacts_dir / "model.joblib")
    meta = {
        "version": "v1.0-batch",
        "algorithm": "FakeClassifier",
        "label_map": {"0": "Rendah", "1": "Tinggi"},
        "thresholds": {"medium": 30.0, "high": 60.0},
    }
    (artifacts_dir / "metadata.json").write_text(json.dumps(meta), encoding="utf-8")

    app = create_app(
        {
            "TESTING": True,
            "SECRET_KEY": "test-key",
            "MODEL_DIR": str(artifacts_dir),
            "SQLITE_DB_PATH": str(tmp_path / "integration.db"),
            "DISABLE_LOGIN_RATE_LIMIT": True,
        }
    )

    with app.test_client() as client:
        # 1. Health check publik
        res = client.get("/api/health")
        assert res.status_code == 200
        assert res.get_json()["model_ready"] is True

        # 2. API predict publik tetap jalan untuk Node.js/Flutter & otomatis terekam ke telemetri
        payload = {
            "features": {
                "HighBP": 1,
                "HighChol": 0,
                "BMI": 28.0,
                "Smoker": 0,
                "Stroke": 0,
                "HeartDiseaseorAttack": 0,
                "PhysActivity": 1,
                "Fruits": 1,
                "Veggies": 1,
                "GenHlth": 3,
                "MentHlth": 0,
                "PhysHlth": 0,
                "DiffWalk": 0,
                "Sex": 1,
                "Age": 6,
            }
        }
        res_api = client.post("/api/predict", json=payload)
        assert res_api.status_code == 200
        pred = res_api.get_json()
        assert pred["prediction"] == "Tinggi"
        assert pred["model_version"] == "v1.0-batch"
        assert pred["score"] == 85.0

        # 3. Login admin & verifikasi inferensi API terekam di telemetri
        csrf = _login_admin(client)
        tel_res = client.get("/admin/api/telemetry")
        assert tel_res.status_code == 200
        tel_items = tel_res.get_json()["data"]["items"]
        assert len(tel_items) == 1
        assert tel_items[0]["source"] == "api_mobile"
        assert tel_items[0]["risk_label"] == "Tinggi"

        # 4. Upload batch CSV melalui Dataset Manager (JSON fetch)
        sample_csv = generate_sample_csv().encode("utf-8")
        res_upload = client.post(
            "/admin/datasets/process",
            data={"csv_file": (io.BytesIO(sample_csv), "patients_sample.csv")},
            headers={"X-Requested-With": "fetch", "X-CSRF-Token": csrf},
            content_type="multipart/form-data",
        )
        assert res_upload.status_code == 200
        body = res_upload.get_json()
        assert body["success"] is True
        assert body["data"]["batch"]["filename"] == "patients_sample.csv"
        assert body["data"]["batch"]["valid_count"] == 3

        # 5. Unduh CSV hasil
        dl_url = body["data"]["batch"]["download_url"]
        dl_res = client.get(dl_url)
        assert dl_res.status_code == 200
        assert dl_res.mimetype == "text/csv"


def test_hybrid_user_id_saved_to_database(monkeypatch, tmp_path):
    import joblib

    artifacts_dir = tmp_path / "artifacts"
    artifacts_dir.mkdir()
    joblib.dump(FakeModel(), artifacts_dir / "model.joblib")
    meta = {
        "version": "v1.0-batch",
        "algorithm": "FakeClassifier",
        "label_map": {"0": "Rendah", "1": "Tinggi"},
        "thresholds": {"medium": 30.0, "high": 60.0},
    }
    (artifacts_dir / "metadata.json").write_text(json.dumps(meta), encoding="utf-8")

    captured = {}

    def fake_insert(config, rows):
        rows = list(rows)
        captured.setdefault("rows", []).extend(rows)
        return len(rows)

    monkeypatch.setattr("glucosafe.batch_service.insert_screening_results", fake_insert)

    app = create_app(
        {
            "TESTING": True,
            "SECRET_KEY": "test-key",
            "MODEL_DIR": str(artifacts_dir),
            "SQLITE_DB_PATH": str(tmp_path / "hybrid.db"),
            "DISABLE_LOGIN_RATE_LIMIT": True,
        }
    )

    csv_text = (
        "HighBP,HighChol,BMI,Smoker,Stroke,HeartDiseaseorAttack,PhysActivity,"
        "Fruits,Veggies,GenHlth,MentHlth,PhysHlth,DiffWalk,Sex,Age,user_id\n"
        "1,1,28.5,0,0,0,0,1,1,3,5,2,0,1,8,1\n"
        "0,0,22.1,0,0,0,1,1,1,1,0,0,0,0,4,2\n"
        "1,1,33.4,1,0,1,0,0,1,4,10,14,1,1,10,\n"
    )

    with app.test_client() as client:
        csrf = _login_admin(client)
        res = client.post(
            "/process",
            data={
                "csv_file": (io.BytesIO(csv_text.encode("utf-8")), "dataset.csv"),
                "save_to_db": "1",
                "csrf_token": csrf,
            },
            content_type="multipart/form-data",
        )
        assert res.status_code == 302

    rows = captured["rows"]
    assert len(rows) == 3
    assert [r["user_id"] for r in rows] == [1, 1, 1]
    assert all(r["risk_label"] in ("Rendah", "Sedang", "Tinggi") for r in rows)
    assert rows[0]["high_bp"] == 1
    assert rows[0]["bmi"] == 28.5
