"""Model service abstraction for GlucoSafe.

Mematuhi ketentuan PRD:
- Tidak mengunci satu jenis algoritma (ANN, Naive Bayes, SVM, dsb).
- Jika artefak model belum tersedia di model/artifacts, status: model_ready=False.
- API mengembalikan 503 saat model belum siap; TIDAK MENGHASILKAN PREDIKSI PALSU.
- Mendukung pengukuran latensi presisi dan pergantian model aktif secara aman
  dari Model Registry pada portal admin.
"""

import json
import logging
import threading
import time
from dataclasses import dataclass
from pathlib import Path
from typing import Any, Dict, List, Optional

from .features import FEATURE_COLUMNS

logger = logging.getLogger(__name__)


@dataclass
class PredictionResult:
    risk_label: str
    model_version: str
    risk_percent: Optional[float] = None
    confidence_score: Optional[float] = None
    latency_ms: float = 0.0
    algorithm: Optional[str] = None


class ModelService:
    def __init__(self, artifacts_dir: str):
        self._lock = threading.RLock()
        self.artifacts_dir = Path(artifacts_dir)
        self.model = None
        self.preprocessor = None
        self.metadata: Dict[str, Any] = {}
        self.load_error: Optional[str] = None
        self._load_dir(self.artifacts_dir)

    def _load_dir(self, target_dir: Path) -> bool:
        """Mencari dan memuat artefak model dari direktori target secara atomik."""
        if not target_dir.exists():
            with self._lock:
                self.artifacts_dir = target_dir
                self.model = None
                self.preprocessor = None
                self.metadata = {}
                self.load_error = f"Direktori artefak {target_dir} belum dibuat."
            return False

        metadata: Dict[str, Any] = {}
        metadata_file = target_dir / "metadata.json"
        if metadata_file.is_file():
            try:
                with open(metadata_file, "r", encoding="utf-8") as f:
                    metadata = json.load(f)
            except Exception as e:
                logger.warning("Gagal membaca metadata model: %s", e)

        model_candidates = list(target_dir.glob("model*.joblib")) + list(
            target_dir.glob("model*.pkl")
        )

        if not model_candidates:
            with self._lock:
                self.artifacts_dir = target_dir
                self.model = None
                self.preprocessor = None
                self.metadata = metadata
                self.load_error = "Artefak model belum tersedia di direktori artefak."
            return False

        chosen_model_file = model_candidates[0]
        try:
            import joblib  # type: ignore

            loaded_model = joblib.load(chosen_model_file)
            logger.info("Model berhasil dimuat dari %s", chosen_model_file)
        except ImportError:
            with self._lock:
                self.load_error = (
                    "Paket machine learning belum terpasang. Jalankan: pip install -r requirements-ml.txt"
                )
            return False
        except Exception as e:
            with self._lock:
                self.load_error = f"Gagal memuat file model: {e}"
            logger.exception("Error loading model: %s", e)
            return False

        loaded_preprocessor = None
        preprocessor_candidates = list(target_dir.glob("scaler*.joblib")) + list(
            target_dir.glob("preprocessor*.joblib")
        )
        if preprocessor_candidates:
            try:
                import joblib  # type: ignore

                loaded_preprocessor = joblib.load(preprocessor_candidates[0])
            except Exception as e:
                logger.warning("Gagal memuat preprocessor: %s", e)

        with self._lock:
            self.artifacts_dir = target_dir
            self.model = loaded_model
            self.preprocessor = loaded_preprocessor
            self.metadata = metadata
            self.load_error = None
        return True

    def reload_from(self, artifacts_dir: str, allowed_root: Optional[Path] = None) -> bool:
        """Memuat ulang model dari direktori baru dengan validasi keamanan path."""
        target = Path(artifacts_dir).resolve()
        if allowed_root is not None:
            root = Path(allowed_root).resolve()
            try:
                target.relative_to(root)
            except ValueError as exc:
                raise ValueError("Direktori model berada di luar area model yang diizinkan.") from exc
        return self._load_dir(target)

    @property
    def is_ready(self) -> bool:
        return self.model is not None

    @property
    def version(self) -> str:
        if not self.is_ready:
            return "none"
        return self.metadata.get("version", "v1.0")

    def status(self) -> Dict[str, Any]:
        with self._lock:
            return {
                "model_ready": self.is_ready,
                "version": self.version if self.is_ready else None,
                "algorithm": self.metadata.get("algorithm") if self.is_ready else None,
                "feature_count": len(FEATURE_COLUMNS),
                "metrics": self.metadata.get("metrics", {}) if self.is_ready else {},
                "thresholds": self.metadata.get("thresholds", {}) if self.is_ready else {},
                "artifacts_dir": str(self.artifacts_dir),
                "message": (
                    "Model siap digunakan."
                    if self.is_ready
                    else (self.load_error or "Model belum tersedia.")
                ),
            }

    def predict(self, features: Dict[str, Any]) -> PredictionResult:
        """Menjalankan inferensi model terlatih sekaligus mengukur latensi server (ms)."""
        with self._lock:
            if not self.is_ready:
                raise RuntimeError(
                    self.load_error or "Model belum tersedia. Prediksi tidak dapat dijalankan."
                )
            model = self.model
            preprocessor = self.preprocessor
            metadata = dict(self.metadata)
            version = self.version

        started = time.perf_counter()

        row = [features[col] for col in FEATURE_COLUMNS]

        import numpy as np  # type: ignore

        x = np.array([row], dtype=float)

        if preprocessor is not None:
            x = preprocessor.transform(x)

        raw_pred = model.predict(x)[0]

        risk_percent: Optional[float] = None
        confidence: Optional[float] = None

        if hasattr(model, "predict_proba"):
            try:
                proba = model.predict_proba(x)[0]
                if len(proba) == 2:
                    p = float(proba[1])
                    risk_percent = round(p * 100.0, 2)
                    confidence = round(p, 4)
                elif len(proba) > 2:
                    confidence = round(float(np.max(proba)), 4)
            except Exception as e:
                logger.warning("predict_proba gagal: %s", e)

        latency_ms = round((time.perf_counter() - started) * 1000.0, 2)

        label_map = metadata.get("label_map", {})
        if str(raw_pred) in label_map:
            label = label_map[str(raw_pred)]
        elif raw_pred in (1, "1", "High", "Tinggi", "diabetes"):
            label = "Tinggi"
        elif raw_pred in (0, "0", "Low", "Rendah", "no_diabetes"):
            label = "Rendah"
        else:
            label = str(raw_pred)

        if risk_percent is not None and "thresholds" in metadata:
            t = metadata["thresholds"]
            mid_th = t.get("medium", 30.0)
            high_th = t.get("high", 65.0)
            if risk_percent < mid_th:
                label = "Rendah"
            elif risk_percent < high_th:
                label = "Sedang"
            else:
                label = "Tinggi"

        return PredictionResult(
            risk_label=label,
            model_version=version,
            risk_percent=risk_percent,
            confidence_score=confidence,
            latency_ms=latency_ms,
            algorithm=metadata.get("algorithm"),
        )

    def predict_matrix(self, rows_list: List[List[Any]]) -> List[Dict[str, Any]]:
        """Menjalankan inferensi massal untuk matriks fitur 2D (vektorisasi numpy)."""
        with self._lock:
            if not self.is_ready:
                raise RuntimeError(
                    self.load_error or "Model belum tersedia. Prediksi tidak dapat dijalankan."
                )
            model = self.model
            preprocessor = self.preprocessor
            metadata = dict(self.metadata)
            version = self.version

        import numpy as np  # type: ignore

        x = np.array(rows_list, dtype=float)
        if preprocessor is not None:
            x = preprocessor.transform(x)

        raw_preds = model.predict(x)

        probas = None
        if hasattr(model, "predict_proba"):
            try:
                p_arr = np.asarray(model.predict_proba(x))
                if p_arr.ndim == 2 and p_arr.shape[1] == 2:
                    probas = p_arr[:, 1]
            except Exception as e:
                logger.warning("predict_proba massal gagal: %s", e)

        label_map = metadata.get("label_map", {})
        thresholds = metadata.get("thresholds")

        results = []
        for i in range(len(raw_preds)):
            raw_p = raw_preds[i]
            r_str = str(raw_p)

            p_val = float(probas[i]) if probas is not None else None
            score_pct = round(p_val * 100.0, 2) if p_val is not None else None

            if r_str in label_map:
                lbl = label_map[r_str]
            elif raw_p in (1, "1", "High", "Tinggi", "diabetes"):
                lbl = "Tinggi"
            elif raw_p in (0, "0", "Low", "Rendah", "no_diabetes"):
                lbl = "Rendah"
            else:
                lbl = r_str

            if score_pct is not None and thresholds:
                mid_th = thresholds.get("medium", 30.0)
                high_th = thresholds.get("high", 65.0)
                if score_pct < mid_th:
                    lbl = "Rendah"
                elif score_pct < high_th:
                    lbl = "Sedang"
                else:
                    lbl = "Tinggi"

            results.append(
                {
                    "label": lbl,
                    "score": score_pct,
                    "version": version,
                }
            )

        return results
