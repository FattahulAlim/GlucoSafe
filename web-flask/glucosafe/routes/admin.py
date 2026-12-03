"""Blueprint Portal Administrator GlucoSafe (khusus 5 admin resmi).

Menyediakan:
- Autentikasi tertutup (/admin/login, /admin/logout) dengan CSRF & audit trail
- Konsol Telemetri & Evaluasi Model ML (/admin/dashboard)
- Live Inference Workbench (/admin/api/workbench/predict)
- 5 Tab Operasional: Telemetri Prediksi, Model Registry (+ aktivasi live),
  Statistik Klinis, Audit Trail, dan Dataset Manager (CSV batch + MySQL sync)
- Pengubahan kata sandi mandiri (/admin/api/account/password)
"""

import os
import time
import uuid
from pathlib import Path
from typing import Any, Dict, Optional

from flask import (
    Blueprint,
    current_app,
    flash,
    jsonify,
    redirect,
    render_template,
    request,
    send_file,
    session,
    url_for,
)
from werkzeug.utils import secure_filename

from ..auth import (
    admin_required,
    clear_failed_logins,
    csrf_required,
    get_client_ip,
    get_csrf_token,
    get_current_admin,
    hash_password,
    is_login_rate_limited,
    record_failed_login,
    validate_csrf,
    verify_password,
)
from ..batch_service import MAX_BATCH_ROWS, BatchProcessError, process_batch_stream
from ..clinical import (
    AGE_OPTIONS,
    GEN_HLTH_OPTIONS,
    bmi_category_of,
    format_input_summary,
    generate_clinical_recommendations,
)
from ..database import DatabaseError, check_connection, insert_screening_results
from ..features import FEATURE_COLUMNS, validate_features

admin_bp = Blueprint("admin", __name__)

# Cache in-memory untuk pratinjau batch terbaru (preview_rows & row_errors)
_BATCH_PREVIEW_STORE: Dict[str, Dict[str, Any]] = {}


def get_db_config() -> Dict[str, Any]:
    return {
        "DB_HOST": current_app.config.get("DB_HOST", "localhost"),
        "DB_PORT": int(current_app.config.get("DB_PORT", 3306)),
        "DB_USER": current_app.config.get("DB_USER", "root"),
        "DB_PASSWORD": current_app.config.get("DB_PASSWORD", ""),
        "DB_NAME": current_app.config.get("DB_NAME", "glucosafe"),
        "DB_SSL_CA": current_app.config.get("DB_SSL_CA"),
        "DB_SSL_DISABLED": current_app.config.get("DB_SSL_DISABLED"),
    }


def _result_dir() -> str:
    path = os.path.join(current_app.instance_path, "batch_results")
    os.makedirs(path, exist_ok=True)
    return path


def _cleanup_previews() -> None:
    ttl = int(current_app.config.get("RESULT_TTL_SECONDS", 1800))
    now = time.time()
    expired = [k for k, v in _BATCH_PREVIEW_STORE.items() if now - v.get("_created_at", 0) > ttl]
    for key in expired:
        _BATCH_PREVIEW_STORE.pop(key, None)


def store_batch_preview(token: str, data: Dict[str, Any]) -> None:
    _cleanup_previews()
    entry = dict(data)
    entry["_created_at"] = time.time()
    _BATCH_PREVIEW_STORE[token] = entry


def get_batch_preview(token: str) -> Optional[Dict[str, Any]]:
    _cleanup_previews()
    return _BATCH_PREVIEW_STORE.get(token)


def _is_safe_next_url(target: Optional[str]) -> bool:
    if not target or not isinstance(target, str):
        return False
    if not target.startswith("/") or target.startswith("//"):
        return False
    if target.startswith("/admin/logout"):
        return False
    return True


def build_overview_payload() -> Dict[str, Any]:
    """Menyusun paket metrik agregat real-time untuk KPI Strip dan 2 Grafik."""
    model_service = current_app.extensions["model_service"]
    store = current_app.extensions["telemetry_store"]

    model_status = model_service.status()
    active_version = model_status.get("version")
    models = store.list_models(active_version_override=active_version)

    # Sinkronkan metrik model aktif dari metadata artefak atau registry
    active_registry = next((m for m in models if m["is_active"]), None)
    artifact_metrics = model_status.get("metrics") or {}
    active_metrics = {
        "accuracy": artifact_metrics.get(
            "accuracy", active_registry.get("accuracy") if active_registry else None
        ),
        "precision": artifact_metrics.get(
            "precision", active_registry.get("precision_score") if active_registry else None
        ),
        "recall": artifact_metrics.get(
            "recall", active_registry.get("recall_score") if active_registry else None
        ),
        "f1": artifact_metrics.get(
            "f1", active_registry.get("f1_score") if active_registry else None
        ),
        "roc_auc": artifact_metrics.get(
            "roc_auc", active_registry.get("roc_auc") if active_registry else None
        ),
    }

    latency_stats = store.get_latency_stats()
    schema_summary = store.get_schema_summary()
    clinical_stats = store.get_clinical_statistics()
    storage_status = store.status()

    return {
        "model_status": model_status,
        "active_metrics": active_metrics,
        "latency_stats": latency_stats,
        "schema_summary": schema_summary,
        "storage_status": storage_status,
        "models": models,
        "clinical_stats": clinical_stats,
        "tab_counts": {
            "telemetry": schema_summary["prediction_logs_count"],
            "models": len(models),
            "clinical": clinical_stats["total_records"],
            "audit": schema_summary["audit_logs_count"],
            "datasets": schema_summary["dataset_batches_count"],
        },
    }


def run_batch_upload_for_admin(admin: Dict[str, Any]) -> Dict[str, Any]:
    """Helper terpadu untuk memproses upload CSV batch dari admin dan mencatat log."""
    uploaded = request.files.get("csv_file")
    if not uploaded or not uploaded.filename:
        raise BatchProcessError("Pilih berkas CSV dataset terlebih dahulu.")

    filename = secure_filename(uploaded.filename)
    if not filename.lower().endswith(".csv"):
        raise BatchProcessError("Berkas harus berekstensi .csv.")

    save_to_db = request.form.get("save_to_db") in ("1", "true", "on")
    default_user_id = int(current_app.config.get("SCREENING_USER_ID", 1))
    db_config = get_db_config() if save_to_db else None

    started = time.perf_counter()
    model_service = current_app.extensions["model_service"]
    result = process_batch_stream(
        uploaded,
        model_service=model_service,
        output_dir=_result_dir(),
        db_config=db_config,
        default_user_id=default_user_id,
    )
    duration_ms = round((time.perf_counter() - started) * 1000.0, 2)
    result["filename"] = filename
    result["duration_ms"] = duration_ms

    token = uuid.uuid4().hex
    result["token"] = token
    store_batch_preview(token, result)

    store = current_app.extensions["telemetry_store"]
    store.log_dataset_batch(
        admin_id=admin["id"],
        admin_name=admin["full_name"],
        filename=filename,
        total_rows=result["total_rows"],
        valid_count=result["valid_count"],
        invalid_count=result["invalid_count"],
        saved_to_db_count=result["saved_to_db_count"],
        model_version=result.get("model_version"),
        duration_ms=duration_ms,
        result_token=token,
        result_file_path=result["result_file_path"],
    )

    store.log_audit(
        action="BATCH_UPLOAD",
        admin_id=admin["id"],
        admin_name=admin["full_name"],
        target=filename,
        detail=(
            f"Total {result['total_rows']} baris, valid {result['valid_count']}, "
            f"invalid {result['invalid_count']}, tersimpan DB {result['saved_to_db_count']}"
        ),
        client_ip=get_client_ip(),
        status="SUCCESS",
    )

    return result


# ---- Halaman Autentikasi ----


@admin_bp.route("/login", methods=["GET", "POST"])
def login():
    """Halaman masuk tertutup khusus 5 administrator GlucoSafe."""
    if get_current_admin() is not None:
        return redirect(url_for("admin.dashboard"))

    next_url = request.args.get("next") or request.form.get("next") or ""
    identity_value = ""

    if request.method == "POST":
        if not validate_csrf():
            flash("Token keamanan tidak valid. Muat ulang halaman lalu coba kembali.", "danger")
            return render_template("admin/login.html", identity="", next_url=next_url), 403

        client_ip = get_client_ip()
        limited, retry_after = is_login_rate_limited(client_ip)
        if limited:
            flash(
                f"Terlalu banyak percobaan gagal dari alamat ini. Coba lagi dalam {retry_after} detik.",
                "danger",
            )
            return render_template("admin/login.html", identity="", next_url=next_url), 429

        identity_value = (request.form.get("identity") or "").strip()
        password = request.form.get("password") or ""

        store = current_app.extensions["telemetry_store"]
        admin = store.get_admin_by_identity(identity_value)

        if not admin or not admin.get("is_active") or not verify_password(admin["password_hash"], password):
            record_failed_login(client_ip)
            store.log_audit(
                action="LOGIN_FAILED",
                admin_id=admin["id"] if admin else None,
                admin_name=admin["full_name"] if admin else (identity_value or "Anonim"),
                target="admin_portal",
                detail=f"Gagal masuk dengan identitas '{identity_value or '-'}'.",
                client_ip=client_ip,
                status="FAILED",
            )
            flash("Email/username atau kata sandi tidak cocok dengan 5 akun admin terdaftar.", "danger")
            return render_template("admin/login.html", identity=identity_value, next_url=next_url), 401

        clear_failed_logins(client_ip)
        session.clear()
        session["admin_id"] = admin["id"]
        session.permanent = True
        get_csrf_token()

        store.update_last_login(admin["id"])
        store.log_audit(
            action="LOGIN_SUCCESS",
            admin_id=admin["id"],
            admin_name=admin["full_name"],
            target="admin_portal",
            detail=f"Masuk sebagai {admin['username']} ({admin['email']}).",
            client_ip=client_ip,
            status="SUCCESS",
        )

        destination = next_url if _is_safe_next_url(next_url) else url_for("admin.dashboard")
        return redirect(destination)

    return render_template("admin/login.html", identity=identity_value, next_url=next_url)


@admin_bp.route("/logout", methods=["POST"])
@admin_required
@csrf_required
def logout():
    """Mengakhiri sesi administrator secara aman."""
    admin = get_current_admin()
    store = current_app.extensions["telemetry_store"]
    if admin:
        store.log_audit(
            action="LOGOUT",
            admin_id=admin["id"],
            admin_name=admin["full_name"],
            target="admin_portal",
            detail=f"Keluar dari sesi ({admin['username']}).",
            client_ip=get_client_ip(),
            status="SUCCESS",
        )
    session.clear()
    flash("Anda telah keluar dari Konsol Admin GlucoSafe.", "info")
    return redirect(url_for("admin.login"))


# ---- Halaman Konsol Utama ----


@admin_bp.route("/dashboard", methods=["GET"])
@admin_required
def dashboard():
    """Halaman utama Konsol Evaluasi & Telemetri Model ML GlucoSafe."""
    store = current_app.extensions["telemetry_store"]
    overview = build_overview_payload()
    admins_list = store.list_admins()
    initial_telemetry = store.list_predictions(limit=20, offset=0)
    initial_audit = store.list_audit_logs(limit=25)
    initial_datasets = store.list_dataset_batches(limit=20)

    batch_token = request.args.get("batch_token", "").strip()
    latest_batch = get_batch_preview(batch_token) if batch_token else None

    db_error = None if overview["storage_status"]["is_mysql"] else check_connection(get_db_config())
    mysql_sync_ready = overview["storage_status"]["is_mysql"] or (db_error is None)

    return render_template(
        "admin/dashboard.html",
        overview=overview,
        admins_list=admins_list,
        age_options=AGE_OPTIONS,
        gen_hlth_options=GEN_HLTH_OPTIONS,
        feature_columns=FEATURE_COLUMNS,
        initial_telemetry=initial_telemetry,
        initial_audit=initial_audit,
        initial_datasets=initial_datasets,
        latest_batch=latest_batch,
        batch_token=batch_token,
        mysql_sync_ready=mysql_sync_ready,
        max_rows_display=f"{MAX_BATCH_ROWS:,}".replace(",", "."),
        screening_user_id=int(current_app.config.get("SCREENING_USER_ID", 1)),
    )


# ---- API Internal Konsol Admin (dilindungi sesi + CSRF untuk mutasi) ----


@admin_bp.route("/api/overview", methods=["GET"])
@admin_required
def api_overview():
    return jsonify(success=True, data=build_overview_payload()), 200


@admin_bp.route("/api/workbench/predict", methods=["POST"])
@admin_required
@csrf_required
def api_workbench_predict():
    """Uji Coba Inferensi Langsung dari Live Clinical Workbench."""
    if not request.is_json:
        return (
            jsonify(
                success=False,
                error={"code": "UNSUPPORTED_MEDIA_TYPE", "message": "Format harus application/json."},
            ),
            415,
        )

    payload = request.get_json(silent=True) or {}
    raw_features = payload.get("features") if isinstance(payload, dict) else None
    if not isinstance(raw_features, dict):
        return (
            jsonify(
                success=False,
                error={"code": "MISSING_FEATURES", "message": "Objek 'features' wajib disertakan."},
            ),
            400,
        )

    cleaned, field_errors = validate_features(raw_features)
    if field_errors or cleaned is None:
        return (
            jsonify(
                success=False,
                error={
                    "code": "VALIDATION_ERROR",
                    "message": "Periksa kembali nilai parameter klinis yang dimasukkan.",
                    "fields": field_errors,
                },
            ),
            400,
        )

    model_service = current_app.extensions["model_service"]
    if not model_service.is_ready:
        return (
            jsonify(
                success=False,
                error={
                    "code": "MODEL_NOT_READY",
                    "message": "Artefak model belum siap. Aktifkan model dari Model Registry.",
                },
            ),
            503,
        )

    try:
        pred = model_service.predict(cleaned)
    except Exception:
        current_app.logger.exception("Kesalahan inferensi pada Live Workbench.")
        return (
            jsonify(
                success=False,
                error={"code": "INTERNAL_ERROR", "message": "Gagal menjalankan inferensi model."},
            ),
            500,
        )

    admin = get_current_admin()
    store = current_app.extensions["telemetry_store"]
    client_ip = get_client_ip()
    summary = format_input_summary(cleaned)

    save_to_screening = bool(payload.get("save_to_screening"))
    saved_to_mysql = False
    mysql_sync_note = None
    target_user_id = int(payload.get("user_id") or current_app.config.get("SCREENING_USER_ID", 1))

    if save_to_screening:
        height_cm = float(raw_features.get("height_cm") or 165.0)
        bmi_val = float(cleaned["BMI"])
        weight_kg = float(
            raw_features.get("weight_kg") or round(bmi_val * ((height_cm / 100.0) ** 2), 1)
        )
        db_row = {
            "user_id": target_user_id,
            "risk_percent": float(pred.risk_percent) if pred.risk_percent is not None else 0.0,
            "risk_label": pred.risk_label if pred.risk_label in ("Rendah", "Sedang", "Tinggi") else "Sedang",
            "sex": int(cleaned["Sex"]),
            "age": int(cleaned["Age"]),
            "height_cm": height_cm,
            "weight_kg": weight_kg,
            "bmi": bmi_val,
            "high_bp": int(cleaned["HighBP"]),
            "high_chol": int(cleaned["HighChol"]),
            "stroke": int(cleaned["Stroke"]),
            "heart_disease": int(cleaned["HeartDiseaseorAttack"]),
            "diff_walk": int(cleaned["DiffWalk"]),
            "smoker": int(cleaned["Smoker"]),
            "phys_activity": int(cleaned["PhysActivity"]),
            "fruits": int(cleaned["Fruits"]),
            "veggies": int(cleaned["Veggies"]),
            "gen_hlth": int(cleaned["GenHlth"]),
            "ment_hlth": int(cleaned["MentHlth"]),
            "phys_hlth": int(cleaned["PhysHlth"]),
        }
        try:
            insert_screening_results(get_db_config(), [db_row])
            saved_to_mysql = True
            mysql_sync_note = f"Tersinkron ke screening_results MySQL (user_id={target_user_id})."
        except DatabaseError as exc:
            mysql_sync_note = f"Telemetri tersimpan lokal; sinkronisasi MySQL dilewati ({exc})."

    log_id = store.log_prediction(
        source="workbench",
        admin_id=admin["id"] if admin else None,
        actor_name=admin["full_name"] if admin else "Admin",
        user_id=target_user_id if save_to_screening else None,
        model_version=pred.model_version,
        algorithm=pred.algorithm,
        risk_percent=pred.risk_percent,
        risk_label=pred.risk_label,
        features=cleaned,
        input_summary=summary,
        latency_ms=pred.latency_ms,
        client_ip=client_ip,
    )

    store.log_audit(
        action="LIVE_PREDICT",
        admin_id=admin["id"] if admin else None,
        admin_name=admin["full_name"] if admin else "Admin",
        target=f"prediction_logs#{log_id}",
        detail=(
            f"Hasil {pred.risk_label} "
            f"({f'{pred.risk_percent:.2f}%' if pred.risk_percent is not None else 'tanpa skor prob.'}) "
            f"via {pred.model_version} dalam {pred.latency_ms:.2f} ms."
        ),
        client_ip=client_ip,
        status="SUCCESS",
    )

    recommendations = generate_clinical_recommendations(cleaned, pred.risk_label, float(cleaned["BMI"]))

    return (
        jsonify(
            success=True,
            data={
                "log_id": log_id,
                "risk_label": pred.risk_label,
                "risk_percent": pred.risk_percent,
                "model_version": pred.model_version,
                "algorithm": pred.algorithm,
                "latency_ms": pred.latency_ms,
                "bmi": cleaned["BMI"],
                "bmi_category": bmi_category_of(cleaned["BMI"]),
                "input_summary": summary,
                "saved_to_mysql": saved_to_mysql,
                "mysql_sync_note": mysql_sync_note,
                "recommendations": recommendations,
                "overview": build_overview_payload(),
            },
        ),
        200,
    )


@admin_bp.route("/api/telemetry", methods=["GET"])
@admin_required
def api_telemetry():
    store = current_app.extensions["telemetry_store"]
    try:
        limit = int(request.args.get("limit", "25"))
        offset = int(request.args.get("offset", "0"))
    except ValueError:
        return jsonify(success=False, error={"code": "BAD_REQUEST", "message": "Parameter limit/offset harus angka."}), 400

    risk_label = request.args.get("risk_label") or None
    source = request.args.get("source") or None
    search = request.args.get("q") or None
    data = store.list_predictions(
        limit=limit,
        offset=offset,
        risk_label=risk_label,
        source=source,
        search=search,
    )
    return jsonify(success=True, data=data), 200


@admin_bp.route("/api/models", methods=["GET"])
@admin_required
def api_models():
    store = current_app.extensions["telemetry_store"]
    model_service = current_app.extensions["model_service"]
    models = store.list_models(active_version_override=model_service.status().get("version"))
    return jsonify(success=True, data={"items": models, "total": len(models)}), 200


@admin_bp.route("/api/models/<version>/activate", methods=["POST"])
@admin_required
@csrf_required
def api_activate_model(version: str):
    """Menukar artefak model aktif secara langsung dari Model Registry."""
    store = current_app.extensions["telemetry_store"]
    target = store.get_model_by_version(version)
    if not target:
        return (
            jsonify(
                success=False,
                error={"code": "NOT_FOUND", "message": f"Versi model '{version}' tidak ditemukan."},
            ),
            404,
        )

    if not target["is_deployable"] or not target.get("artifact_dir"):
        return (
            jsonify(
                success=False,
                error={
                    "code": "NOT_DEPLOYABLE",
                    "message": (
                        f"Model '{version}' adalah catatan benchmark evaluasi tanpa artefak .joblib di disk."
                    ),
                },
            ),
            400,
        )

    base_dir = Path(current_app.config["MODEL_ROOT_DIR"]).parent
    artifact_path = Path(target["artifact_dir"])
    if not artifact_path.is_absolute():
        artifact_path = base_dir / artifact_path

    model_service = current_app.extensions["model_service"]
    previous_version = model_service.version

    try:
        loaded = model_service.reload_from(
            str(artifact_path),
            allowed_root=Path(current_app.config["MODEL_ROOT_DIR"]),
        )
    except ValueError as exc:
        return jsonify(success=False, error={"code": "INVALID_PATH", "message": str(exc)}), 400

    if not loaded:
        return (
            jsonify(
                success=False,
                error={
                    "code": "LOAD_FAILED",
                    "message": model_service.load_error or "Gagal memuat artefak model.",
                },
            ),
            500,
        )

    store.set_active_model(version)

    admin = get_current_admin()
    store.log_audit(
        action="MODEL_SWITCH",
        admin_id=admin["id"] if admin else None,
        admin_name=admin["full_name"] if admin else "Admin",
        target=version,
        detail=f"Mengubah model aktif dari {previous_version} menjadi {version} ({target['algorithm']}).",
        client_ip=get_client_ip(),
        status="SUCCESS",
    )

    return (
        jsonify(
            success=True,
            message=f"Model {version} ({target['algorithm']}) berhasil diaktifkan.",
            data={"overview": build_overview_payload()},
        ),
        200,
    )


@admin_bp.route("/api/clinical-stats", methods=["GET"])
@admin_required
def api_clinical_stats():
    store = current_app.extensions["telemetry_store"]
    return jsonify(success=True, data=store.get_clinical_statistics()), 200


@admin_bp.route("/api/audit", methods=["GET"])
@admin_required
def api_audit():
    store = current_app.extensions["telemetry_store"]
    admin_id_raw = request.args.get("admin_id")
    admin_id: Optional[int] = None
    if admin_id_raw:
        try:
            admin_id = int(admin_id_raw)
        except ValueError:
            return jsonify(success=False, error={"code": "BAD_REQUEST", "message": "admin_id tidak valid."}), 400

    action = request.args.get("action") or None
    try:
        limit = int(request.args.get("limit", "30"))
    except ValueError:
        limit = 30

    return jsonify(success=True, data=store.list_audit_logs(limit=limit, admin_id=admin_id, action=action)), 200


@admin_bp.route("/api/datasets", methods=["GET"])
@admin_required
def api_datasets():
    store = current_app.extensions["telemetry_store"]
    return jsonify(success=True, data=store.list_dataset_batches(limit=25)), 200


@admin_bp.route("/datasets/process", methods=["POST"])
@admin_required
@csrf_required
def process_dataset():
    """Unggah CSV batch, jalankan inferensi chunked, simpan riwayat ke Dataset Manager."""
    admin = get_current_admin()
    wants_json = (
        request.headers.get("X-Requested-With") == "fetch"
        or "application/json" in (request.headers.get("Accept") or "")
    )

    try:
        result = run_batch_upload_for_admin(admin)
    except BatchProcessError as exc:
        if wants_json:
            return jsonify(success=False, error={"code": "BATCH_ERROR", "message": str(exc)}), 400
        flash(str(exc), "danger")
        return redirect(url_for("admin.dashboard") + "#tab-datasets")
    except Exception:
        current_app.logger.exception("Kesalahan saat memproses dataset CSV.")
        if wants_json:
            return (
                jsonify(
                    success=False,
                    error={"code": "INTERNAL_ERROR", "message": "Terjadi kesalahan teknis saat memproses dataset."},
                ),
                500,
            )
        flash("Terjadi kesalahan teknis saat memproses dataset.", "danger")
        return redirect(url_for("admin.dashboard") + "#tab-datasets")

    if wants_json:
        safe_result = {k: v for k, v in result.items() if k != "result_file_path"}
        safe_result["download_url"] = url_for("pages.download_csv", token=result["token"])
        return (
            jsonify(
                success=True,
                data={
                    "batch": safe_result,
                    "overview": build_overview_payload(),
                    "datasets": current_app.extensions["telemetry_store"].list_dataset_batches(limit=25),
                },
            ),
            200,
        )

    flash(
        f"Dataset {result['filename']} selesai diproses ({result['valid_count']} valid dari {result['total_rows']} baris).",
        "success",
    )
    return redirect(url_for("admin.dashboard", batch_token=result["token"]) + "#tab-datasets")


@admin_bp.route("/api/account/password", methods=["POST"])
@admin_required
@csrf_required
def api_change_password():
    """Mengubah kata sandi admin yang sedang login."""
    if not request.is_json:
        return (
            jsonify(
                success=False,
                error={"code": "UNSUPPORTED_MEDIA_TYPE", "message": "Format harus application/json."},
            ),
            415,
        )

    body = request.get_json(silent=True) or {}
    current_pwd = str(body.get("current_password") or "")
    new_pwd = str(body.get("new_password") or "")
    confirm_pwd = str(body.get("confirm_password") or "")

    admin = get_current_admin()
    if not admin or not verify_password(admin["password_hash"], current_pwd):
        return (
            jsonify(
                success=False,
                error={"code": "INVALID_PASSWORD", "message": "Kata sandi saat ini tidak sesuai."},
            ),
            400,
        )

    if len(new_pwd) < 8:
        return (
            jsonify(
                success=False,
                error={"code": "WEAK_PASSWORD", "message": "Kata sandi baru minimal 8 karakter."},
            ),
            400,
        )

    if new_pwd != confirm_pwd:
        return (
            jsonify(
                success=False,
                error={"code": "PASSWORD_MISMATCH", "message": "Konfirmasi kata sandi baru tidak cocok."},
            ),
            400,
        )

    store = current_app.extensions["telemetry_store"]
    store.update_admin_password(admin["id"], hash_password(new_pwd))
    store.log_audit(
        action="PASSWORD_CHANGE",
        admin_id=admin["id"],
        admin_name=admin["full_name"],
        target=admin["username"],
        detail="Admin memperbarui kata sandi akunnya secara mandiri.",
        client_ip=get_client_ip(),
        status="SUCCESS",
    )

    return jsonify(success=True, message="Kata sandi berhasil diperbarui."), 200
