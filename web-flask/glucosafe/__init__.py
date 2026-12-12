"""GlucoSafe web application package.

Portal Administrator Telemetri & Evaluasi Model ML khusus 5 admin tim GlucoSafe,
sekaligus menjaga kompatibilitas penuh API JSON publik (/api/health & /api/predict)
untuk backend Node.js dan aplikasi mobile Flutter.
"""

from datetime import timedelta
import logging
import os
from pathlib import Path

from flask import Flask, jsonify, render_template, request
from werkzeug.middleware.proxy_fix import ProxyFix

from .auth import admin_initials, get_csrf_token, get_current_admin
from .model_service import ModelService
from .telemetry_store import TelemetryStore

logger = logging.getLogger(__name__)

BASE_DIR = Path(__file__).resolve().parent.parent


def create_app(test_config=None):
    app = Flask(__name__, instance_relative_config=False)
    # Hormati header X-Forwarded-* dari reverse proxy (Nginx / Hugging Face Spaces)
    app.wsgi_app = ProxyFix(app.wsgi_app, x_for=1, x_proto=1, x_host=1)

    model_dir = os.environ.get("MODEL_DIR", "model/artifacts")
    model_path = Path(model_dir)
    if not model_path.is_absolute():
        model_path = BASE_DIR / model_path

    app.config.from_mapping(
        SECRET_KEY=os.environ.get("SECRET_KEY", "dev-only-insecure-secret-key"),
        MODEL_DIR=str(model_path),
        MODEL_ROOT_DIR=str(BASE_DIR / "model"),
        MAX_CONTENT_LENGTH=128 * 1024 * 1024,
        DB_HOST=os.environ.get("DB_HOST", "localhost"),
        DB_PORT=int(os.environ.get("DB_PORT", "3306")),
        DB_USER=os.environ.get("DB_USER", "root"),
        DB_PASSWORD=os.environ.get("DB_PASSWORD", ""),
        DB_NAME=os.environ.get("DB_NAME", "glucosafe"),
        DB_SSL_CA=os.environ.get("DB_SSL_CA"),
        DB_SSL_DISABLED=os.environ.get("DB_SSL_DISABLED", "0"),
        SCREENING_USER_ID=int(os.environ.get("SCREENING_USER_ID", "1")),
        STORAGE_BACKEND=os.environ.get("STORAGE_BACKEND", ""),
        SQLITE_DB_PATH=os.environ.get("SQLITE_DB_PATH", ""),
        ADMIN_DEFAULT_PASSWORD=os.environ.get("ADMIN_DEFAULT_PASSWORD"),
        SESSION_COOKIE_HTTPONLY=True,
        SESSION_COOKIE_SAMESITE="Lax",
        SESSION_COOKIE_SECURE=os.environ.get("SESSION_COOKIE_SECURE", "0") in ("1", "true", "True"),
        PERMANENT_SESSION_LIFETIME=timedelta(hours=8),
    )

    if test_config:
        app.config.update(test_config)

    # Inisialisasi penyimpanan telemetri & admin (MySQL utama + SQLite fallback dev/test)
    telemetry_store = TelemetryStore(app.config, base_dir=BASE_DIR)
    app.extensions["telemetry_store"] = telemetry_store

    # Inisialisasi model service; jika tidak ada override MODEL_DIR khusus test,
    # hormati model aktif yang tercatat pada model_registry.
    chosen_model_dir = app.config["MODEL_DIR"]
    if not (test_config and "MODEL_DIR" in test_config):
        active_models = [
            m for m in telemetry_store.list_models() if m["is_active"] and m["is_deployable"]
        ]
        if active_models and active_models[0].get("artifact_dir"):
            candidate = Path(active_models[0]["artifact_dir"])
            if not candidate.is_absolute():
                candidate = BASE_DIR / candidate
            if candidate.is_dir():
                chosen_model_dir = str(candidate)

    app.extensions["model_service"] = ModelService(chosen_model_dir)

    from .routes.admin import admin_bp
    from .routes.api import api_bp
    from .routes.pages import pages_bp

    app.register_blueprint(pages_bp)
    app.register_blueprint(admin_bp, url_prefix="/admin")
    app.register_blueprint(api_bp, url_prefix="/api")

    @app.after_request
    def set_security_headers(response):
        response.headers.setdefault("X-Content-Type-Options", "nosniff")
        response.headers.setdefault("X-Frame-Options", "DENY")
        response.headers.setdefault("Referrer-Policy", "no-referrer")
        response.headers.setdefault(
            "Content-Security-Policy",
            "default-src 'self'; style-src 'self'; img-src 'self' data:; "
            "script-src 'self'; form-action 'self'; frame-ancestors 'none'",
        )
        return response

    @app.context_processor
    def inject_global_context():
        current_admin = get_current_admin()
        return {
            "model_status": app.extensions["model_service"].status(),
            "storage_status": app.extensions["telemetry_store"].status(),
            "current_admin": current_admin,
            "current_admin_initials": admin_initials(current_admin["full_name"])
            if current_admin
            else "",
            "csrf_token": get_csrf_token(),
        }

    def _wants_json():
        return (
            request.path.startswith("/api/")
            or request.path.startswith("/admin/api/")
            or request.is_json
        )

    @app.errorhandler(400)
    def bad_request(error):
        message = getattr(error, "description", None) or "Permintaan tidak valid."
        if _wants_json():
            return (
                jsonify(
                    success=False,
                    error={"code": "BAD_REQUEST", "message": message},
                ),
                400,
            )
        return render_template("errors/400.html", message=message), 400

    @app.errorhandler(404)
    def not_found(error):
        if _wants_json():
            return (
                jsonify(
                    success=False,
                    error={"code": "NOT_FOUND", "message": "Endpoint tidak ditemukan."},
                ),
                404,
            )
        return render_template("errors/404.html"), 404

    @app.errorhandler(415)
    def unsupported_media_type(error):
        message = "Format permintaan harus application/json."
        if _wants_json():
            return (
                jsonify(
                    success=False,
                    error={"code": "UNSUPPORTED_MEDIA_TYPE", "message": message},
                ),
                415,
            )
        return render_template("errors/400.html", message=message), 415

    @app.errorhandler(500)
    def internal_error(error):
        logger.exception("Kesalahan internal: %s", error)
        if _wants_json():
            return (
                jsonify(
                    success=False,
                    error={
                        "code": "INTERNAL_ERROR",
                        "message": "Terjadi kesalahan pada server.",
                    },
                ),
                500,
            )
        return render_template("errors/500.html"), 500

    return app
