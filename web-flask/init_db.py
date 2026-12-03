"""Script inisialisasi skema database MySQL dan seed 5 admin GlucoSafe."""

import os
import sys
from pathlib import Path
from dotenv import load_dotenv
import pymysql

load_dotenv()

BASE_DIR = Path(__file__).resolve().parent
SQL_PATH = BASE_DIR.parent / "backend" / "database" / "glucosafe.sql"

DB_HOST = os.environ.get("DB_HOST", "localhost")
DB_PORT = int(os.environ.get("DB_PORT", 3306))
DB_USER = os.environ.get("DB_USER", "root")
DB_PASSWORD = os.environ.get("DB_PASSWORD", "")
DB_NAME = os.environ.get("DB_NAME", "glucosafe")


def init_database():
    print(f"Menghubungkan ke MySQL di {DB_HOST}:{DB_PORT} (user: {DB_USER})...")
    conn = pymysql.connect(
        host=DB_HOST,
        port=DB_PORT,
        user=DB_USER,
        password=DB_PASSWORD,
        charset="utf8mb4",
        autocommit=True,
    )

    if not SQL_PATH.is_file():
        print(f"Error: Berkas SQL tidak ditemukan di {SQL_PATH}")
        sys.exit(1)

    print(f"Membaca skema dari {SQL_PATH}...")
    with open(SQL_PATH, "r", encoding="utf-8") as f:
        sql_content = f.read()

    with conn.cursor() as cur:
        statements = [stmt.strip() for stmt in sql_content.split(";") if stmt.strip()]
        for stmt in statements:
            lines = [l for l in stmt.splitlines() if not l.strip().startswith("--")]
            cleaned_stmt = "\n".join(lines).strip()
            if cleaned_stmt:
                try:
                    cur.execute(cleaned_stmt)
                except Exception as e:
                    print(f"Peringatan query: {e}")

    conn.close()

    # Seed 5 admin & 5 model registry melalui TelemetryStore
    sys.path.insert(0, str(BASE_DIR))
    from glucosafe.telemetry_store import TelemetryStore

    store = TelemetryStore(
        {
            "DB_HOST": DB_HOST,
            "DB_PORT": DB_PORT,
            "DB_USER": DB_USER,
            "DB_PASSWORD": DB_PASSWORD,
            "DB_NAME": DB_NAME,
            "DB_SSL_CA": os.environ.get("DB_SSL_CA"),
            "DB_SSL_DISABLED": os.environ.get("DB_SSL_DISABLED", "1"),
            "ADMIN_DEFAULT_PASSWORD": os.environ.get("ADMIN_DEFAULT_PASSWORD"),
        },
        base_dir=BASE_DIR,
    )
    summary = store.get_schema_summary()
    print(f"Database '{DB_NAME}' ({summary['engine_label']}) berhasil diinisialisasi!")
    print(f"Tabel tersedia ({summary['table_count']}): {', '.join(summary['tables'])}")
    print(f"Admin aktif terdaftar: {summary['active_admins_count']} akun")
    for adm in store.list_admins():
        print(f" - {adm['full_name']} ({adm['username']} / {adm['email']})")


if __name__ == "__main__":
    init_database()
