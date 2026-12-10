"""Rute root dan utilitas berkas CSV yang dilindungi sesi administrator.

- GET / -> mengarahkan ke /admin/dashboard jika sudah masuk, atau /admin/login jika belum.
- POST /process -> alias kompatibel menuju pengolahan Dataset Manager (wajib sesi admin + CSRF).
- GET /download/<token> -> unduh CSV hasil olahan batch (wajib sesi admin).
- GET /sample.csv -> unduh contoh berkas CSV 15 fitur BRFSS 2015 (wajib sesi admin).
"""

import os

from flask import Blueprint, Response, current_app, flash, redirect, send_file, url_for

from ..auth import admin_required, csrf_required, get_current_admin
from ..batch_service import BatchProcessError, generate_sample_csv
from .admin import get_batch_preview, run_batch_upload_for_admin

pages_bp = Blueprint("pages", __name__)


@pages_bp.route("/")
def home():
    """Portal tertutup: arahkan langsung ke Dashboard Admin atau halaman Login."""
    if get_current_admin() is not None:
        return redirect(url_for("admin.dashboard"))
    return redirect(url_for("admin.login"))


@pages_bp.route("/process", methods=["GET", "POST"])
@admin_required
def process():
    """Alias kompatibel untuk memproses CSV batch melalui Dataset Manager."""
    from flask import request

    if request.method == "GET":
        return redirect(url_for("admin.dashboard") + "#tab-datasets")

    return _process_post_protected()


@csrf_required
def _process_post_protected():
    admin = get_current_admin()
    try:
        result = run_batch_upload_for_admin(admin)
    except BatchProcessError as exc:
        flash(str(exc), "danger")
        return redirect(url_for("admin.dashboard") + "#tab-datasets")
    except Exception:
        current_app.logger.exception("Kesalahan saat olah dataset via /process.")
        flash("Terjadi kesalahan teknis saat memproses dataset.", "danger")
        return redirect(url_for("admin.dashboard") + "#tab-datasets")

    return redirect(url_for("admin.dashboard", batch_token=result["token"]) + "#tab-datasets")


@pages_bp.route("/download/<token>")
@admin_required
def download_csv(token: str):
    """Unduh CSV hasil inferensi model secara streaming dari disk."""
    data = get_batch_preview(token)
    path = data.get("result_file_path") if data else None
    filename = data.get("filename", "dataset.csv") if data else "dataset.csv"

    if not path:
        store = current_app.extensions["telemetry_store"]
        record = store.get_dataset_batch_by_token(token)
        if record:
            path = record.get("result_file_path")
            filename = record.get("filename", "dataset.csv")

    if not path or not os.path.exists(path):
        flash("Berkas unduhan sudah tidak tersedia atau telah dibersihkan dari server.", "warning")
        return redirect(url_for("admin.dashboard") + "#tab-datasets")

    download_name = f"processed_{filename}"
    return send_file(
        path,
        mimetype="text/csv",
        as_attachment=True,
        download_name=download_name,
        max_age=0,
    )


@pages_bp.route("/sample.csv")
@admin_required
def sample_csv():
    """Unduh contoh berkas CSV 15 fitur BRFSS 2015 dengan kolom user_id."""
    content = generate_sample_csv()
    return Response(
        content,
        mimetype="text/csv",
        headers={"Content-Disposition": 'attachment; filename="glucosafe_dataset_sample.csv"'},
    )
