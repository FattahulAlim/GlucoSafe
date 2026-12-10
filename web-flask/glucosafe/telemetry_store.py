"""Lapisan penyimpanan telemetri, admin, model registry, audit, dan batch dataset.

Mendukung dua mode penyimpanan secara transparan:
1. MySQL utama (terintegrasi langsung dengan database GlucoSafe).
2. SQLite fallback lokal (instance/glucosafe_admin.db) khusus saat MySQL tidak
   tersedia di lingkungan pengembangan atau pengujian unit.
"""

import logging
import os
import sqlite3
from contextlib import contextmanager
from pathlib import Path
from typing import Any, Dict, List, Optional, Tuple

from .auth import SEEDED_ADMINS, hash_password, resolve_initial_password
from .clinical import (
    AGE_OPTIONS,
    BRFSS_TRAIN_SPLIT_ROWS,
    BRFSS_TRAINING_REFERENCE_ROWS,
    age_label_of,
    bmi_category_of,
    now_wib_str,
)
from .database import DatabaseError, _connect as connect_mysql

logger = logging.getLogger(__name__)

# 5 model nyata GlucoSafe: 2 artefak siap aktif di disk + 3 hasil benchmark notebook
SEEDED_MODELS: List[Dict[str, Any]] = [
    {
        "version": "v1.1-ann",
        "algorithm": "Artificial Neural Network (MLPClassifier)",
        "artifact_dir": "model/artifacts",
        "is_active": 1,
        "is_deployable": 1,
        "accuracy": 0.7350,
        "precision_score": 0.7211,
        "recall_score": 0.8112,
        "f1_score": 0.7635,
        "roc_auc": 0.8056,
        "threshold_medium": 20.0,
        "threshold_high": 45.0,
        "training_samples": BRFSS_TRAIN_SPLIT_ROWS,
        "notes": "Model produksi utama (3 hidden layer 64-32-16, StandardScaler + IQR BMI clip, BRFSS 2015).",
    },
    {
        "version": "v1.0-svm",
        "algorithm": "Support Vector Machine (RBF)",
        "artifact_dir": "model/artifacts_backup_svm",
        "is_active": 0,
        "is_deployable": 1,
        "accuracy": 0.7385,
        "precision_score": 0.7257,
        "recall_score": 0.8103,
        "f1_score": 0.7657,
        "roc_auc": 0.7976,
        "threshold_medium": 35.0,
        "threshold_high": 65.0,
        "training_samples": BRFSS_TRAIN_SPLIT_ROWS,
        "notes": "Model cadangan terpaket di artifacts_backup_svm (RBF kernel C=1.0, siap diaktifkan).",
    },
    {
        "version": "bench-knn-241",
        "algorithm": "K-Nearest Neighbors (k=241)",
        "artifact_dir": None,
        "is_active": 0,
        "is_deployable": 0,
        "accuracy": 0.7324,
        "precision_score": 0.7232,
        "recall_score": 0.7978,
        "f1_score": 0.7587,
        "roc_auc": 0.8054,
        "threshold_medium": 20.0,
        "threshold_high": 45.0,
        "training_samples": BRFSS_TRAIN_SPLIT_ROWS,
        "notes": "Evaluasi 5-fold CV di notebook pengujian (waktu prediksi test 13.96 detik).",
    },
    {
        "version": "bench-rf",
        "algorithm": "Random Forest (200 trees)",
        "artifact_dir": None,
        "is_active": 0,
        "is_deployable": 0,
        "accuracy": 0.7290,
        "precision_score": 0.7234,
        "recall_score": 0.7869,
        "f1_score": 0.7538,
        "roc_auc": 0.8010,
        "threshold_medium": 20.0,
        "threshold_high": 45.0,
        "training_samples": BRFSS_TRAIN_SPLIT_ROWS,
        "notes": "Evaluasi notebook pengujian (200 estimator, min_samples_leaf=5).",
    },
    {
        "version": "bench-nb",
        "algorithm": "Gaussian Naive Bayes",
        "artifact_dir": None,
        "is_active": 0,
        "is_deployable": 0,
        "accuracy": 0.6904,
        "precision_score": 0.7439,
        "recall_score": 0.6294,
        "f1_score": 0.6819,
        "roc_auc": 0.7761,
        "threshold_medium": 20.0,
        "threshold_high": 45.0,
        "training_samples": BRFSS_TRAIN_SPLIT_ROWS,
        "notes": "Baseline probabilistik ringan (waktu latih 0.03 detik, recall kelas positif lebih rendah).",
    },
]

MYSQL_DDL_STATEMENTS: List[str] = [
    """
    CREATE TABLE IF NOT EXISTS admin_users (
      id            INT UNSIGNED    NOT NULL AUTO_INCREMENT,
      username      VARCHAR(64)     NOT NULL,
      full_name     VARCHAR(120)    NOT NULL,
      email         VARCHAR(150)    NOT NULL,
      password_hash VARCHAR(255)    NOT NULL,
      role          VARCHAR(32)     NOT NULL DEFAULT 'admin',
      is_active     TINYINT(1)      NOT NULL DEFAULT 1,
      last_login_at DATETIME        DEFAULT NULL,
      created_at    DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
      updated_at    DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
      PRIMARY KEY (id),
      UNIQUE KEY uq_admin_username (username),
      UNIQUE KEY uq_admin_email (email)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    """,
    """
    CREATE TABLE IF NOT EXISTS prediction_logs (
      id            INT UNSIGNED    NOT NULL AUTO_INCREMENT,
      created_at    DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
      source        VARCHAR(32)     NOT NULL DEFAULT 'workbench',
      admin_id      INT UNSIGNED    DEFAULT NULL,
      actor_name    VARCHAR(120)    DEFAULT NULL,
      user_id       INT UNSIGNED    DEFAULT NULL,
      model_version VARCHAR(64)     NOT NULL,
      algorithm     VARCHAR(120)    DEFAULT NULL,
      risk_percent  DECIMAL(5,2)    DEFAULT NULL,
      risk_label    VARCHAR(32)     NOT NULL,
      bmi           DECIMAL(5,1)    DEFAULT NULL,
      age           TINYINT         DEFAULT NULL,
      sex           TINYINT(1)      DEFAULT NULL,
      high_bp       TINYINT(1)      DEFAULT NULL,
      high_chol     TINYINT(1)      DEFAULT NULL,
      gen_hlth      TINYINT         DEFAULT NULL,
      input_summary VARCHAR(255)    NOT NULL,
      latency_ms    DECIMAL(8,2)    NOT NULL DEFAULT 0.00,
      client_ip     VARCHAR(64)     DEFAULT NULL,
      PRIMARY KEY (id),
      INDEX idx_pred_logs_created (created_at),
      INDEX idx_pred_logs_label (risk_label),
      INDEX idx_pred_logs_source (source)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    """,
    """
    CREATE TABLE IF NOT EXISTS model_registry (
      id               INT UNSIGNED  NOT NULL AUTO_INCREMENT,
      version          VARCHAR(64)   NOT NULL,
      algorithm        VARCHAR(120)  NOT NULL,
      artifact_dir     VARCHAR(255)  DEFAULT NULL,
      is_active        TINYINT(1)    NOT NULL DEFAULT 0,
      is_deployable    TINYINT(1)    NOT NULL DEFAULT 0,
      accuracy         DECIMAL(6,4)  DEFAULT NULL,
      precision_score  DECIMAL(6,4)  DEFAULT NULL,
      recall_score     DECIMAL(6,4)  DEFAULT NULL,
      f1_score         DECIMAL(6,4)  DEFAULT NULL,
      roc_auc          DECIMAL(6,4)  DEFAULT NULL,
      threshold_medium DECIMAL(5,2)  DEFAULT 20.00,
      threshold_high   DECIMAL(5,2)  DEFAULT 45.00,
      training_samples INT UNSIGNED  DEFAULT 50557,
      notes            VARCHAR(255)  DEFAULT NULL,
      created_at       DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
      PRIMARY KEY (id),
      UNIQUE KEY uq_model_version (version)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    """,
    """
    CREATE TABLE IF NOT EXISTS audit_logs (
      id          INT UNSIGNED    NOT NULL AUTO_INCREMENT,
      created_at  DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
      admin_id    INT UNSIGNED    DEFAULT NULL,
      admin_name  VARCHAR(120)    NOT NULL,
      action      VARCHAR(64)     NOT NULL,
      target      VARCHAR(120)    DEFAULT NULL,
      detail      VARCHAR(255)    DEFAULT NULL,
      client_ip   VARCHAR(64)     DEFAULT NULL,
      status      VARCHAR(32)     NOT NULL DEFAULT 'SUCCESS',
      PRIMARY KEY (id),
      INDEX idx_audit_created (created_at),
      INDEX idx_audit_action (action),
      INDEX idx_audit_admin (admin_id)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    """,
    """
    CREATE TABLE IF NOT EXISTS dataset_batches (
      id                INT UNSIGNED  NOT NULL AUTO_INCREMENT,
      created_at        DATETIME      NOT NULL DEFAULT CURRENT_TIMESTAMP,
      admin_id          INT UNSIGNED  DEFAULT NULL,
      admin_name        VARCHAR(120)  NOT NULL,
      filename          VARCHAR(255)  NOT NULL,
      total_rows        INT UNSIGNED  NOT NULL DEFAULT 0,
      valid_count       INT UNSIGNED  NOT NULL DEFAULT 0,
      invalid_count     INT UNSIGNED  NOT NULL DEFAULT 0,
      saved_to_db_count INT UNSIGNED  NOT NULL DEFAULT 0,
      model_version     VARCHAR(64)   DEFAULT NULL,
      duration_ms       DECIMAL(10,2) NOT NULL DEFAULT 0.00,
      result_token      VARCHAR(64)   DEFAULT NULL,
      result_file_path  VARCHAR(500)  DEFAULT NULL,
      PRIMARY KEY (id),
      INDEX idx_batches_created (created_at),
      INDEX idx_batches_token (result_token)
    ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4
    """,
]

SQLITE_DDL_STATEMENTS: List[str] = [
    """
    CREATE TABLE IF NOT EXISTS admin_users (
      id            INTEGER PRIMARY KEY AUTOINCREMENT,
      username      TEXT NOT NULL UNIQUE,
      full_name     TEXT NOT NULL,
      email         TEXT NOT NULL UNIQUE,
      password_hash TEXT NOT NULL,
      role          TEXT NOT NULL DEFAULT 'admin',
      is_active     INTEGER NOT NULL DEFAULT 1,
      last_login_at TEXT DEFAULT NULL,
      created_at    TEXT NOT NULL,
      updated_at    TEXT NOT NULL
    )
    """,
    """
    CREATE TABLE IF NOT EXISTS prediction_logs (
      id            INTEGER PRIMARY KEY AUTOINCREMENT,
      created_at    TEXT NOT NULL,
      source        TEXT NOT NULL DEFAULT 'workbench',
      admin_id      INTEGER DEFAULT NULL,
      actor_name    TEXT DEFAULT NULL,
      user_id       INTEGER DEFAULT NULL,
      model_version TEXT NOT NULL,
      algorithm     TEXT DEFAULT NULL,
      risk_percent  REAL DEFAULT NULL,
      risk_label    TEXT NOT NULL,
      bmi           REAL DEFAULT NULL,
      age           INTEGER DEFAULT NULL,
      sex           INTEGER DEFAULT NULL,
      high_bp       INTEGER DEFAULT NULL,
      high_chol     INTEGER DEFAULT NULL,
      gen_hlth      INTEGER DEFAULT NULL,
      input_summary TEXT NOT NULL,
      latency_ms    REAL NOT NULL DEFAULT 0.0,
      client_ip     TEXT DEFAULT NULL
    )
    """,
    """
    CREATE TABLE IF NOT EXISTS model_registry (
      id               INTEGER PRIMARY KEY AUTOINCREMENT,
      version          TEXT NOT NULL UNIQUE,
      algorithm        TEXT NOT NULL,
      artifact_dir     TEXT DEFAULT NULL,
      is_active        INTEGER NOT NULL DEFAULT 0,
      is_deployable    INTEGER NOT NULL DEFAULT 0,
      accuracy         REAL DEFAULT NULL,
      precision_score  REAL DEFAULT NULL,
      recall_score     REAL DEFAULT NULL,
      f1_score         REAL DEFAULT NULL,
      roc_auc          REAL DEFAULT NULL,
      threshold_medium REAL DEFAULT 20.0,
      threshold_high   REAL DEFAULT 45.0,
      training_samples INTEGER DEFAULT 50557,
      notes            TEXT DEFAULT NULL,
      created_at       TEXT NOT NULL
    )
    """,
    """
    CREATE TABLE IF NOT EXISTS audit_logs (
      id          INTEGER PRIMARY KEY AUTOINCREMENT,
      created_at  TEXT NOT NULL,
      admin_id    INTEGER DEFAULT NULL,
      admin_name  TEXT NOT NULL,
      action      TEXT NOT NULL,
      target      TEXT DEFAULT NULL,
      detail      TEXT DEFAULT NULL,
      client_ip   TEXT DEFAULT NULL,
      status      TEXT NOT NULL DEFAULT 'SUCCESS'
    )
    """,
    """
    CREATE TABLE IF NOT EXISTS dataset_batches (
      id                INTEGER PRIMARY KEY AUTOINCREMENT,
      created_at        TEXT NOT NULL,
      admin_id          INTEGER DEFAULT NULL,
      admin_name        TEXT NOT NULL,
      filename          TEXT NOT NULL,
      total_rows        INTEGER NOT NULL DEFAULT 0,
      valid_count       INTEGER NOT NULL DEFAULT 0,
      invalid_count     INTEGER NOT NULL DEFAULT 0,
      saved_to_db_count INTEGER NOT NULL DEFAULT 0,
      model_version     TEXT DEFAULT NULL,
      duration_ms       REAL NOT NULL DEFAULT 0.0,
      result_token      TEXT DEFAULT NULL,
      result_file_path  TEXT DEFAULT NULL
    )
    """,
]


def _normalize_row(row: Any) -> Dict[str, Any]:
    if row is None:
        return {}
    if isinstance(row, sqlite3.Row):
        data = dict(row)
    elif isinstance(row, dict):
        data = dict(row)
    else:
        return {}
    for key, val in list(data.items()):
        if hasattr(val, "strftime"):
            data[key] = val.strftime("%Y-%m-%d %H:%M:%S")
        elif hasattr(val, "__float__") and not isinstance(val, (int, float, bool)):
            data[key] = float(val)
    return data


class TelemetryStore:
    """Repository admin, telemetri, model registry, audit trail, dan dataset."""

    def __init__(self, config: Dict[str, Any], base_dir: Path):
        self.config = dict(config)
        self.base_dir = Path(base_dir)
        sqlite_path = self.config.get("SQLITE_DB_PATH")
        if sqlite_path:
            self.sqlite_path = Path(sqlite_path)
        else:
            self.sqlite_path = self.base_dir / "instance" / "glucosafe_admin.db"

        self.engine = "sqlite"
        self.mysql_error: Optional[str] = None
        self._detect_engine()
        self.ensure_initialized()

    def _detect_engine(self) -> None:
        forced = str(self.config.get("STORAGE_BACKEND", "")).lower().strip()
        if forced == "sqlite" or self.config.get("TESTING"):
            self.engine = "sqlite"
            self.mysql_error = "Mode pengujian / SQLite lokal aktif."
            return

        try:
            conn = connect_mysql(self.config)
            conn.close()
            self.engine = "mysql"
            self.mysql_error = None
        except DatabaseError as exc:
            self.engine = "sqlite"
            self.mysql_error = str(exc)
            logger.warning("MySQL tidak terjangkau, menggunakan fallback SQLite: %s", exc)

    def status(self) -> Dict[str, Any]:
        return {
            "engine": self.engine,
            "is_mysql": self.engine == "mysql",
            "db_name": self.config.get("DB_NAME", "glucosafe")
            if self.engine == "mysql"
            else self.sqlite_path.name,
            "label": "MySQL Terhubung" if self.engine == "mysql" else "SQLite Lokal (Fallback Dev)",
            "mysql_error": self.mysql_error,
        }

    def _sql(self, query: str) -> str:
        if self.engine == "sqlite":
            return query.replace("%s", "?")
        return query

    @contextmanager
    def _connection(self):
        if self.engine == "mysql":
            conn = connect_mysql(self.config)
            try:
                yield conn
                conn.commit()
            except Exception:
                conn.rollback()
                raise
            finally:
                conn.close()
        else:
            self.sqlite_path.parent.mkdir(parents=True, exist_ok=True)
            conn = sqlite3.connect(str(self.sqlite_path))
            conn.row_factory = sqlite3.Row
            try:
                yield conn
                conn.commit()
            except Exception:
                conn.rollback()
                raise
            finally:
                conn.close()

    def _fetchall(self, query: str, params: Tuple[Any, ...] = ()) -> List[Dict[str, Any]]:
        sql = self._sql(query)
        with self._connection() as conn:
            if self.engine == "mysql":
                with conn.cursor() as cur:
                    cur.execute(sql, params)
                    return [_normalize_row(r) for r in cur.fetchall()]
            cur = conn.execute(sql, params)
            return [_normalize_row(r) for r in cur.fetchall()]

    def _fetchone(self, query: str, params: Tuple[Any, ...] = ()) -> Optional[Dict[str, Any]]:
        rows = self._fetchall(query, params)
        return rows[0] if rows else None

    def _execute(self, query: str, params: Tuple[Any, ...] = ()) -> int:
        sql = self._sql(query)
        with self._connection() as conn:
            if self.engine == "mysql":
                with conn.cursor() as cur:
                    cur.execute(sql, params)
                    return int(cur.lastrowid or 0)
            cur = conn.execute(sql, params)
            return int(cur.lastrowid or 0)

    def ensure_initialized(self) -> None:
        """Membuat tabel jika belum ada, lalu seed 5 admin dan 5 entri model."""
        statements = MYSQL_DDL_STATEMENTS if self.engine == "mysql" else SQLITE_DDL_STATEMENTS
        with self._connection() as conn:
            if self.engine == "mysql":
                with conn.cursor() as cur:
                    for stmt in statements:
                        cur.execute(stmt)
            else:
                for stmt in statements:
                    conn.execute(stmt)

        self.seed_admins()
        self.seed_models()

    def seed_admins(self) -> int:
        """Seed idempoten 5 admin resmi GlucoSafe tanpa menimpa password yang sudah diubah."""
        inserted = 0
        now_str = now_wib_str()
        for spec in SEEDED_ADMINS:
            existing = self._fetchone(
                "SELECT id FROM admin_users WHERE LOWER(username) = LOWER(%s) OR LOWER(email) = LOWER(%s) LIMIT 1",
                (spec["username"], spec["email"]),
            )
            if existing:
                continue
            raw_pwd = resolve_initial_password(spec, self.config)
            pwd_hash = hash_password(raw_pwd)
            self._execute(
                """
                INSERT INTO admin_users
                  (username, full_name, email, password_hash, role, is_active, created_at, updated_at)
                VALUES (%s, %s, %s, %s, %s, 1, %s, %s)
                """,
                (
                    spec["username"],
                    spec["full_name"],
                    spec["email"],
                    pwd_hash,
                    spec["role"],
                    now_str,
                    now_str,
                ),
            )
            inserted += 1
        return inserted

    def seed_models(self) -> int:
        """Seed idempoten 5 model nyata GlucoSafe."""
        inserted = 0
        now_str = now_wib_str()
        for item in SEEDED_MODELS:
            existing = self._fetchone(
                "SELECT id FROM model_registry WHERE version = %s LIMIT 1",
                (item["version"],),
            )
            if existing:
                continue
            self._execute(
                """
                INSERT INTO model_registry
                  (version, algorithm, artifact_dir, is_active, is_deployable,
                   accuracy, precision_score, recall_score, f1_score, roc_auc,
                   threshold_medium, threshold_high, training_samples, notes, created_at)
                VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
                """,
                (
                    item["version"],
                    item["algorithm"],
                    item["artifact_dir"],
                    item["is_active"],
                    item["is_deployable"],
                    item["accuracy"],
                    item["precision_score"],
                    item["recall_score"],
                    item["f1_score"],
                    item["roc_auc"],
                    item["threshold_medium"],
                    item["threshold_high"],
                    item["training_samples"],
                    item["notes"],
                    now_str,
                ),
            )
            inserted += 1
        return inserted

    # ---- Admin operations ----

    def get_admin_by_identity(self, identity: str) -> Optional[Dict[str, Any]]:
        ident = str(identity or "").strip().lower()
        if not ident:
            return None
        return self._fetchone(
            """
            SELECT id, username, full_name, email, password_hash, role, is_active, last_login_at, created_at
            FROM admin_users
            WHERE LOWER(username) = %s OR LOWER(email) = %s
            LIMIT 1
            """,
            (ident, ident),
        )

    def get_admin_by_id(self, admin_id: int) -> Optional[Dict[str, Any]]:
        return self._fetchone(
            """
            SELECT id, username, full_name, email, password_hash, role, is_active, last_login_at, created_at
            FROM admin_users
            WHERE id = %s
            LIMIT 1
            """,
            (int(admin_id),),
        )

    def list_admins(self) -> List[Dict[str, Any]]:
        return self._fetchall(
            """
            SELECT id, username, full_name, email, role, is_active, last_login_at, created_at
            FROM admin_users
            ORDER BY id ASC
            """
        )

    def update_last_login(self, admin_id: int) -> None:
        now_str = now_wib_str()
        self._execute(
            "UPDATE admin_users SET last_login_at = %s, updated_at = %s WHERE id = %s",
            (now_str, now_str, int(admin_id)),
        )

    def update_admin_password(self, admin_id: int, new_password_hash: str) -> None:
        now_str = now_wib_str()
        self._execute(
            "UPDATE admin_users SET password_hash = %s, updated_at = %s WHERE id = %s",
            (new_password_hash, now_str, int(admin_id)),
        )

    # ---- Prediction telemetry operations ----

    def log_prediction(
        self,
        *,
        source: str,
        model_version: str,
        algorithm: Optional[str],
        risk_percent: Optional[float],
        risk_label: str,
        features: Dict[str, Any],
        input_summary: str,
        latency_ms: float,
        client_ip: str,
        admin_id: Optional[int] = None,
        actor_name: Optional[str] = None,
        user_id: Optional[int] = None,
    ) -> int:
        return self._execute(
            """
            INSERT INTO prediction_logs
              (created_at, source, admin_id, actor_name, user_id, model_version, algorithm,
               risk_percent, risk_label, bmi, age, sex, high_bp, high_chol, gen_hlth,
               input_summary, latency_ms, client_ip)
            VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
            """,
            (
                now_wib_str(),
                source,
                admin_id,
                actor_name,
                user_id,
                model_version,
                algorithm,
                risk_percent,
                risk_label,
                float(features["BMI"]) if features.get("BMI") is not None else None,
                int(features["Age"]) if features.get("Age") is not None else None,
                int(features["Sex"]) if features.get("Sex") is not None else None,
                int(features["HighBP"]) if features.get("HighBP") is not None else None,
                int(features["HighChol"]) if features.get("HighChol") is not None else None,
                int(features["GenHlth"]) if features.get("GenHlth") is not None else None,
                input_summary[:255],
                round(float(latency_ms), 2),
                client_ip[:64] if client_ip else None,
            ),
        )

    def list_predictions(
        self,
        limit: int = 25,
        offset: int = 0,
        risk_label: Optional[str] = None,
        source: Optional[str] = None,
        search: Optional[str] = None,
    ) -> Dict[str, Any]:
        safe_limit = max(1, min(int(limit), 100))
        safe_offset = max(0, int(offset))

        clauses: List[str] = []
        params: List[Any] = []

        if risk_label and risk_label in ("Rendah", "Sedang", "Tinggi"):
            clauses.append("risk_label = %s")
            params.append(risk_label)

        if source and source in ("workbench", "api_mobile", "batch_csv"):
            clauses.append("source = %s")
            params.append(source)

        if search and search.strip():
            like = f"%{search.strip()}%"
            clauses.append(
                "(input_summary LIKE %s OR actor_name LIKE %s OR model_version LIKE %s OR client_ip LIKE %s)"
            )
            params.extend([like, like, like, like])

        where_sql = f"WHERE {' AND '.join(clauses)}" if clauses else ""

        total_row = self._fetchone(
            f"SELECT COUNT(*) AS total FROM prediction_logs {where_sql}",
            tuple(params),
        )
        total = int(total_row.get("total", 0)) if total_row else 0

        items = self._fetchall(
            f"""
            SELECT id, created_at, source, admin_id, actor_name, user_id,
                   model_version, algorithm, risk_percent, risk_label,
                   bmi, age, sex, high_bp, high_chol, gen_hlth,
                   input_summary, latency_ms, client_ip
            FROM prediction_logs
            {where_sql}
            ORDER BY id DESC
            LIMIT {safe_limit} OFFSET {safe_offset}
            """,
            tuple(params),
        )
        for item in items:
            item["age_label"] = age_label_of(item.get("age"))
        return {"items": items, "total": total, "limit": safe_limit, "offset": safe_offset}

    def get_latency_stats(self) -> Dict[str, Any]:
        row = self._fetchone(
            """
            SELECT COUNT(*) AS total_count,
                   AVG(latency_ms) AS avg_ms,
                   MAX(latency_ms) AS max_ms,
                   MIN(latency_ms) AS min_ms
            FROM prediction_logs
            """
        )
        total = int(row.get("total_count", 0)) if row else 0
        avg_ms = round(float(row["avg_ms"]), 2) if row and row.get("avg_ms") is not None else None
        max_ms = round(float(row["max_ms"]), 2) if row and row.get("max_ms") is not None else None
        return {
            "total_inferences": total,
            "avg_latency_ms": avg_ms,
            "max_latency_ms": max_ms,
            "nfr_target_ms": 500.0,
            "nfr_passed": (avg_ms is not None and avg_ms < 500.0),
        }

    # ---- Model registry operations ----

    def _artifact_exists(self, artifact_dir: Optional[str]) -> bool:
        if not artifact_dir:
            return False
        path = Path(artifact_dir)
        if not path.is_absolute():
            path = self.base_dir / path
        if not path.is_dir():
            return False
        return bool(list(path.glob("model*.joblib")) or list(path.glob("model*.pkl")))

    def list_models(self, active_version_override: Optional[str] = None) -> List[Dict[str, Any]]:
        rows = self._fetchall(
            """
            SELECT id, version, algorithm, artifact_dir, is_active, is_deployable,
                   accuracy, precision_score, recall_score, f1_score, roc_auc,
                   threshold_medium, threshold_high, training_samples, notes, created_at
            FROM model_registry
            ORDER BY is_deployable DESC, roc_auc DESC, id ASC
            """
        )
        for row in rows:
            exists = self._artifact_exists(row.get("artifact_dir"))
            row["artifact_available"] = exists
            row["is_deployable"] = bool(row.get("is_deployable")) and exists
            if active_version_override is not None:
                row["is_active"] = row["version"] == active_version_override
            else:
                row["is_active"] = bool(row.get("is_active"))
        return rows

    def get_model_by_version(self, version: str) -> Optional[Dict[str, Any]]:
        row = self._fetchone(
            """
            SELECT id, version, algorithm, artifact_dir, is_active, is_deployable,
                   accuracy, precision_score, recall_score, f1_score, roc_auc,
                   threshold_medium, threshold_high, training_samples, notes, created_at
            FROM model_registry
            WHERE version = %s
            LIMIT 1
            """,
            (version,),
        )
        if not row:
            return None
        exists = self._artifact_exists(row.get("artifact_dir"))
        row["artifact_available"] = exists
        row["is_deployable"] = bool(row.get("is_deployable")) and exists
        row["is_active"] = bool(row.get("is_active"))
        return row

    def set_active_model(self, version: str) -> bool:
        target = self.get_model_by_version(version)
        if not target:
            return False
        self._execute("UPDATE model_registry SET is_active = 0")
        self._execute("UPDATE model_registry SET is_active = 1 WHERE version = %s", (version,))
        return True

    # ---- Clinical statistics (equivalent domain to Statistik Pasar) ----

    def _has_mysql_table_rows(self, table_name: str) -> int:
        if self.engine != "mysql":
            return 0
        try:
            row = self._fetchone(f"SELECT COUNT(*) AS cnt FROM `{table_name}`")
            return int(row.get("cnt", 0)) if row else 0
        except Exception:
            return 0

    def get_clinical_statistics(self) -> Dict[str, Any]:
        """Agregasi statistik klinis per kelompok usia, kategori BMI, dan faktor risiko."""
        mysql_screenings = self._has_mysql_table_rows("screening_results")
        if mysql_screenings > 0:
            source_table = "screening_results"
            rows = self._fetchall(
                """
                SELECT age, bmi, risk_percent, risk_label, high_bp, high_chol, smoker, gen_hlth
                FROM screening_results
                """
            )
        else:
            source_table = "prediction_logs"
            rows = self._fetchall(
                """
                SELECT age, bmi, risk_percent, risk_label, high_bp, high_chol,
                       NULL AS smoker, gen_hlth
                FROM prediction_logs
                WHERE age IS NOT NULL
                """
            )

        age_buckets: Dict[int, Dict[str, Any]] = {
            opt["code"]: {
                "age_code": opt["code"],
                "age_label": opt["label"],
                "count": 0,
                "risk_sum": 0.0,
                "risk_count": 0,
                "bmi_sum": 0.0,
                "bmi_count": 0,
                "high_risk_count": 0,
                "medium_risk_count": 0,
                "low_risk_count": 0,
            }
            for opt in AGE_OPTIONS
        }

        bmi_buckets: Dict[str, Dict[str, Any]] = {
            cat: {
                "category": cat,
                "count": 0,
                "risk_sum": 0.0,
                "risk_count": 0,
                "high_risk_count": 0,
            }
            for cat in ("Kurang", "Normal", "Berlebih", "Obesitas")
        }

        label_dist = {"Rendah": 0, "Sedang": 0, "Tinggi": 0}
        risk_factors = {
            "Hipertensi (HighBP)": {"positive": 0, "total": 0, "high_risk_in_pos": 0},
            "Kolesterol Tinggi (HighChol)": {"positive": 0, "total": 0, "high_risk_in_pos": 0},
            "Kesehatan Kurang/Buruk (GenHlth >= 4)": {"positive": 0, "total": 0, "high_risk_in_pos": 0},
        }

        for r in rows:
            lbl = r.get("risk_label")
            if lbl in label_dist:
                label_dist[lbl] += 1

            age_val = r.get("age")
            risk_val = r.get("risk_percent")
            bmi_val = r.get("bmi")

            if age_val is not None:
                try:
                    code = int(age_val)
                    if code in age_buckets:
                        b = age_buckets[code]
                        b["count"] += 1
                        if risk_val is not None:
                            b["risk_sum"] += float(risk_val)
                            b["risk_count"] += 1
                        if bmi_val is not None:
                            b["bmi_sum"] += float(bmi_val)
                            b["bmi_count"] += 1
                        if lbl == "Tinggi":
                            b["high_risk_count"] += 1
                        elif lbl == "Sedang":
                            b["medium_risk_count"] += 1
                        elif lbl == "Rendah":
                            b["low_risk_count"] += 1
                except (TypeError, ValueError):
                    pass

            if bmi_val is not None:
                cat = bmi_category_of(bmi_val)
                if cat in bmi_buckets:
                    bb = bmi_buckets[cat]
                    bb["count"] += 1
                    if risk_val is not None:
                        bb["risk_sum"] += float(risk_val)
                        bb["risk_count"] += 1
                    if lbl == "Tinggi":
                        bb["high_risk_count"] += 1

            if r.get("high_bp") is not None:
                rf = risk_factors["Hipertensi (HighBP)"]
                rf["total"] += 1
                if int(r["high_bp"]) == 1:
                    rf["positive"] += 1
                    if lbl == "Tinggi":
                        rf["high_risk_in_pos"] += 1

            if r.get("high_chol") is not None:
                rf = risk_factors["Kolesterol Tinggi (HighChol)"]
                rf["total"] += 1
                if int(r["high_chol"]) == 1:
                    rf["positive"] += 1
                    if lbl == "Tinggi":
                        rf["high_risk_in_pos"] += 1

            if r.get("gen_hlth") is not None:
                rf = risk_factors["Kesehatan Kurang/Buruk (GenHlth >= 4)"]
                rf["total"] += 1
                if int(r["gen_hlth"]) >= 4:
                    rf["positive"] += 1
                    if lbl == "Tinggi":
                        rf["high_risk_in_pos"] += 1

        by_age: List[Dict[str, Any]] = []
        for b in age_buckets.values():
            by_age.append(
                {
                    "age_code": b["age_code"],
                    "age_label": b["age_label"],
                    "count": b["count"],
                    "avg_risk": round(b["risk_sum"] / b["risk_count"], 2) if b["risk_count"] else 0.0,
                    "avg_bmi": round(b["bmi_sum"] / b["bmi_count"], 1) if b["bmi_count"] else 0.0,
                    "high_risk_count": b["high_risk_count"],
                    "high_risk_pct": round((b["high_risk_count"] / b["count"]) * 100.0, 1)
                    if b["count"]
                    else 0.0,
                }
            )

        by_bmi: List[Dict[str, Any]] = []
        for bb in bmi_buckets.values():
            by_bmi.append(
                {
                    "category": bb["category"],
                    "count": bb["count"],
                    "avg_risk": round(bb["risk_sum"] / bb["risk_count"], 2) if bb["risk_count"] else 0.0,
                    "high_risk_count": bb["high_risk_count"],
                    "high_risk_pct": round((bb["high_risk_count"] / bb["count"]) * 100.0, 1)
                    if bb["count"]
                    else 0.0,
                }
            )

        factor_list: List[Dict[str, Any]] = []
        for name, vals in risk_factors.items():
            prevalence = round((vals["positive"] / vals["total"]) * 100.0, 1) if vals["total"] else 0.0
            high_rate = (
                round((vals["high_risk_in_pos"] / vals["positive"]) * 100.0, 1)
                if vals["positive"]
                else 0.0
            )
            factor_list.append(
                {
                    "factor": name,
                    "positive_count": vals["positive"],
                    "total_count": vals["total"],
                    "prevalence_pct": prevalence,
                    "high_risk_rate_pct": high_rate,
                }
            )

        return {
            "source_table": source_table,
            "total_records": len(rows),
            "label_distribution": label_dist,
            "by_age": by_age,
            "by_bmi": by_bmi,
            "risk_factors": factor_list,
        }

    # ---- Audit trail operations ----

    def log_audit(
        self,
        *,
        action: str,
        admin_name: str,
        target: str = "",
        detail: str = "",
        client_ip: str = "",
        status: str = "SUCCESS",
        admin_id: Optional[int] = None,
    ) -> int:
        return self._execute(
            """
            INSERT INTO audit_logs
              (created_at, admin_id, admin_name, action, target, detail, client_ip, status)
            VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
            """,
            (
                now_wib_str(),
                admin_id,
                admin_name[:120],
                action[:64],
                target[:120],
                detail[:255],
                client_ip[:64],
                status[:32],
            ),
        )

    def list_audit_logs(
        self,
        limit: int = 30,
        admin_id: Optional[int] = None,
        action: Optional[str] = None,
    ) -> Dict[str, Any]:
        safe_limit = max(1, min(int(limit), 100))
        clauses: List[str] = []
        params: List[Any] = []

        if admin_id is not None:
            clauses.append("admin_id = %s")
            params.append(int(admin_id))
        if action and action.strip():
            clauses.append("action = %s")
            params.append(action.strip())

        where_sql = f"WHERE {' AND '.join(clauses)}" if clauses else ""
        total_row = self._fetchone(
            f"SELECT COUNT(*) AS total FROM audit_logs {where_sql}", tuple(params)
        )
        total = int(total_row.get("total", 0)) if total_row else 0

        items = self._fetchall(
            f"""
            SELECT id, created_at, admin_id, admin_name, action, target, detail, client_ip, status
            FROM audit_logs
            {where_sql}
            ORDER BY id DESC
            LIMIT {safe_limit}
            """,
            tuple(params),
        )
        return {"items": items, "total": total}

    # ---- Dataset batch manager operations ----

    def log_dataset_batch(
        self,
        *,
        admin_id: Optional[int],
        admin_name: str,
        filename: str,
        total_rows: int,
        valid_count: int,
        invalid_count: int,
        saved_to_db_count: int,
        model_version: Optional[str],
        duration_ms: float,
        result_token: str,
        result_file_path: str,
    ) -> int:
        return self._execute(
            """
            INSERT INTO dataset_batches
              (created_at, admin_id, admin_name, filename, total_rows, valid_count,
               invalid_count, saved_to_db_count, model_version, duration_ms,
               result_token, result_file_path)
            VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s, %s)
            """,
            (
                now_wib_str(),
                admin_id,
                admin_name[:120],
                filename[:255],
                int(total_rows),
                int(valid_count),
                int(invalid_count),
                int(saved_to_db_count),
                model_version,
                round(float(duration_ms), 2),
                result_token[:64],
                result_file_path[:500],
            ),
        )

    def list_dataset_batches(self, limit: int = 25) -> Dict[str, Any]:
        safe_limit = max(1, min(int(limit), 100))
        total_row = self._fetchone("SELECT COUNT(*) AS total FROM dataset_batches")
        total = int(total_row.get("total", 0)) if total_row else 0
        items = self._fetchall(
            f"""
            SELECT id, created_at, admin_id, admin_name, filename, total_rows,
                   valid_count, invalid_count, saved_to_db_count, model_version,
                   duration_ms, result_token, result_file_path
            FROM dataset_batches
            ORDER BY id DESC
            LIMIT {safe_limit}
            """
        )
        for item in items:
            path = item.get("result_file_path")
            item["download_available"] = bool(path and os.path.exists(path))
            # Jangan kirim path absolut server ke frontend JSON
            item.pop("result_file_path", None)
        return {"items": items, "total": total}

    def get_dataset_batch_by_token(self, token: str) -> Optional[Dict[str, Any]]:
        if not token:
            return None
        return self._fetchone(
            """
            SELECT id, created_at, admin_name, filename, total_rows, valid_count,
                   invalid_count, saved_to_db_count, model_version, duration_ms,
                   result_token, result_file_path
            FROM dataset_batches
            WHERE result_token = %s
            LIMIT 1
            """,
            (token,),
        )

    # ---- Schema & overview summary ----

    def get_schema_summary(self) -> Dict[str, Any]:
        tables: List[str] = []
        if self.engine == "mysql":
            try:
                rows = self._fetchall("SHOW TABLES")
                for row in rows:
                    tables.extend(str(v) for v in row.values())
            except Exception:
                tables = []
        else:
            rows = self._fetchall(
                "SELECT name FROM sqlite_master WHERE type='table' AND name NOT LIKE 'sqlite_%'"
            )
            tables = [str(r["name"]) for r in rows if r.get("name")]

        screening_rows = self._has_mysql_table_rows("screening_results")
        pred_row = self._fetchone("SELECT COUNT(*) AS cnt FROM prediction_logs")
        pred_count = int(pred_row.get("cnt", 0)) if pred_row else 0
        audit_row = self._fetchone("SELECT COUNT(*) AS cnt FROM audit_logs")
        audit_count = int(audit_row.get("cnt", 0)) if audit_row else 0
        batch_row = self._fetchone("SELECT COUNT(*) AS cnt FROM dataset_batches")
        batch_count = int(batch_row.get("cnt", 0)) if batch_row else 0
        admin_row = self._fetchone("SELECT COUNT(*) AS cnt FROM admin_users WHERE is_active = 1")
        admin_count = int(admin_row.get("cnt", 0)) if admin_row else 0

        return {
            "engine": self.engine,
            "engine_label": "MYSQL" if self.engine == "mysql" else "SQLITE",
            "table_count": len(tables),
            "tables": sorted(tables),
            "screening_rows": screening_rows,
            "prediction_logs_count": pred_count,
            "audit_logs_count": audit_count,
            "dataset_batches_count": batch_count,
            "active_admins_count": admin_count,
            "brfss_reference_rows": BRFSS_TRAINING_REFERENCE_ROWS,
        }
