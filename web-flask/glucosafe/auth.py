"""Autentikasi ketat khusus 5 admin GlucoSafe, proteksi CSRF, dan rate limit login."""

import os
import secrets
import time
from functools import wraps
from typing import Any, Dict, List, Optional, Tuple

from flask import current_app, flash, g, jsonify, redirect, request, session, url_for
from werkzeug.security import check_password_hash, generate_password_hash

DEFAULT_ADMIN_INITIAL_PASSWORD = "GlucoSafe#Admin2026"

# 5 akun resmi administrator GlucoSafe (akses setara, tanpa registrasi publik)
SEEDED_ADMINS: List[Dict[str, str]] = [
    {
        "username": "mrayhan",
        "full_name": "Muhammad Rayhan Zamzami",
        "email": "zmuhammadrayhan@gmail.com",
        "role": "admin",
        "env_password_key": "ADMIN_PASSWORD_MRAYHAN",
    },
    {
        "username": "fattahul",
        "full_name": "Fattahul Alim",
        "email": "fathalim1512@gmail.com",
        "role": "admin",
        "env_password_key": "ADMIN_PASSWORD_FATTAHUL",
    },
    {
        "username": "irfanpandu",
        "full_name": "Irfan Pandu Pratama",
        "email": "irfanpanduutama@gmail.com",
        "role": "admin",
        "env_password_key": "ADMIN_PASSWORD_IRFANPANDU",
    },
    {
        "username": "maulidya",
        "full_name": "Maulidya Afriani",
        "email": "maulidyafriani@gmail.com",
        "role": "admin",
        "env_password_key": "ADMIN_PASSWORD_MAULIDYA",
    },
    {
        "username": "mufliha",
        "full_name": "Mufliha Hafsyah Shahieza",
        "email": "muflihahafsyah@gmail.com",
        "role": "admin",
        "env_password_key": "ADMIN_PASSWORD_MUFLIHA",
    },
]

# In-memory failed login tracker per IP (mencegah brute force ringan)
_FAILED_LOGINS: Dict[str, List[float]] = {}
MAX_LOGIN_ATTEMPTS = 10
LOGIN_WINDOW_SECONDS = 300


def hash_password(raw_password: str) -> str:
    """Hash kata sandi menggunakan scrypt dari Werkzeug."""
    return generate_password_hash(raw_password, method="scrypt")


def verify_password(password_hash: str, raw_password: str) -> bool:
    """Verifikasi kata sandi terhadap hash tersimpan."""
    if not password_hash or not raw_password:
        return False
    return check_password_hash(password_hash, raw_password)


def resolve_initial_password(admin_spec: Dict[str, str], config: Optional[Dict[str, Any]] = None) -> str:
    """Menentukan kata sandi awal seed admin dari config/env."""
    env_key = admin_spec.get("env_password_key", "")
    if config and env_key and config.get(env_key):
        return str(config[env_key])
    if env_key and os.environ.get(env_key):
        return os.environ[env_key]
    if config and config.get("ADMIN_DEFAULT_PASSWORD"):
        return str(config["ADMIN_DEFAULT_PASSWORD"])
    return os.environ.get("ADMIN_DEFAULT_PASSWORD", DEFAULT_ADMIN_INITIAL_PASSWORD)


def get_client_ip() -> str:
    """Mengambil IP klien secara aman dengan dukungan reverse proxy."""
    forwarded = request.headers.get("X-Forwarded-For", "").split(",")[0].strip()
    if forwarded:
        return forwarded[:64]
    return (request.remote_addr or "127.0.0.1")[:64]


def get_csrf_token() -> str:
    """Mengambil atau membuat token CSRF pada sesi aktif."""
    token = session.get("csrf_token")
    if not token:
        token = secrets.token_urlsafe(32)
        session["csrf_token"] = token
    return token


def validate_csrf() -> bool:
    """Validasi token CSRF dari form field atau header X-CSRF-Token."""
    expected = session.get("csrf_token")
    if not expected:
        return False
    provided = request.headers.get("X-CSRF-Token") or request.form.get("csrf_token")
    if not provided and request.is_json:
        body = request.get_json(silent=True) or {}
        if isinstance(body, dict):
            provided = body.get("csrf_token")
    if not provided or not isinstance(provided, str):
        return False
    return secrets.compare_digest(expected, provided)


def is_login_rate_limited(client_ip: str) -> Tuple[bool, int]:
    """Memeriksa apakah IP sedang dibatasi akibat terlalu banyak gagal login."""
    if current_app.config.get("DISABLE_LOGIN_RATE_LIMIT"):
        return False, 0
    now = time.time()
    recent = [t for t in _FAILED_LOGINS.get(client_ip, []) if now - t < LOGIN_WINDOW_SECONDS]
    _FAILED_LOGINS[client_ip] = recent
    if len(recent) >= MAX_LOGIN_ATTEMPTS:
        retry_after = int(LOGIN_WINDOW_SECONDS - (now - recent[0]))
        return True, max(retry_after, 1)
    return False, 0


def record_failed_login(client_ip: str) -> None:
    now = time.time()
    recent = [t for t in _FAILED_LOGINS.get(client_ip, []) if now - t < LOGIN_WINDOW_SECONDS]
    recent.append(now)
    _FAILED_LOGINS[client_ip] = recent


def clear_failed_logins(client_ip: str) -> None:
    _FAILED_LOGINS.pop(client_ip, None)


def get_current_admin() -> Optional[Dict[str, Any]]:
    """Memuat profil admin aktif dari sesi (di-cache per request di flask.g)."""
    if hasattr(g, "_current_admin"):
        return g._current_admin

    admin_id = session.get("admin_id")
    if not admin_id:
        g._current_admin = None
        return None

    store = current_app.extensions.get("telemetry_store")
    if not store:
        g._current_admin = None
        return None

    admin = store.get_admin_by_id(admin_id)
    if not admin or not admin.get("is_active"):
        session.pop("admin_id", None)
        g._current_admin = None
        return None

    g._current_admin = admin
    return admin


def admin_initials(full_name: str) -> str:
    """Inisial 2 huruf untuk avatar geometris admin (mematuhi R-23)."""
    parts = [p for p in str(full_name or "").strip().split() if p]
    if not parts:
        return "AD"
    if len(parts) == 1:
        return parts[0][:2].upper()
    return (parts[0][0] + parts[-1][0]).upper()


def _is_api_request() -> bool:
    return request.path.startswith("/admin/api/") or request.is_json


def admin_required(view_func):
    """Decorator ketat: wajib login sebagai salah satu dari 5 admin GlucoSafe."""

    @wraps(view_func)
    def wrapped(*args, **kwargs):
        admin = get_current_admin()
        if admin is None:
            if _is_api_request():
                return (
                    jsonify(
                        success=False,
                        error={
                            "code": "UNAUTHORIZED",
                            "message": "Sesi administrator diperlukan. Silakan masuk kembali.",
                        },
                    ),
                    401,
                )
            flash("Silakan masuk terlebih dahulu untuk mengakses Konsol Admin GlucoSafe.", "warning")
            return redirect(url_for("admin.login", next=request.path))
        return view_func(*args, **kwargs)

    return wrapped


def csrf_required(view_func):
    """Decorator validasi CSRF untuk aksi mutasi admin."""

    @wraps(view_func)
    def wrapped(*args, **kwargs):
        if not validate_csrf():
            if _is_api_request():
                return (
                    jsonify(
                        success=False,
                        error={
                            "code": "INVALID_CSRF",
                            "message": "Token keamanan (CSRF) tidak valid atau kedaluwarsa. Muat ulang halaman.",
                        },
                    ),
                    403,
                )
            flash("Token keamanan tidak valid atau sesi kedaluwarsa. Silakan ulangi.", "danger")
            return redirect(request.referrer or url_for("admin.dashboard"))
        return view_func(*args, **kwargs)

    return wrapped
