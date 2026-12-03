"""Pastikan paket web-flask/glucosafe selalu tersedia di sys.path saat pytest dijalankan."""

import sys
from pathlib import Path

WEB_FLASK_DIR = Path(__file__).resolve().parent.parent
if str(WEB_FLASK_DIR) not in sys.path:
    sys.path.insert(0, str(WEB_FLASK_DIR))
