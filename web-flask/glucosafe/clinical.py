"""Konstanta klinis BRFSS 2015, pemetaan label usia/BMI, dan rekomendasi.

Kontrak label dan aturan rekomendasi diselaraskan dengan aplikasi mobile
Flutter GlucoSafe dan backend Node.js (screeningService.js).
"""

from datetime import datetime, timedelta, timezone
from typing import Any, Dict, List

WIB = timezone(timedelta(hours=7))

AGE_OPTIONS: List[Dict[str, Any]] = [
    {"code": 1, "label": "18-24 thn"},
    {"code": 2, "label": "25-29 thn"},
    {"code": 3, "label": "30-34 thn"},
    {"code": 4, "label": "35-39 thn"},
    {"code": 5, "label": "40-44 thn"},
    {"code": 6, "label": "45-49 thn"},
    {"code": 7, "label": "50-54 thn"},
    {"code": 8, "label": "55-59 thn"},
    {"code": 9, "label": "60-64 thn"},
    {"code": 10, "label": "65-69 thn"},
    {"code": 11, "label": "70-74 thn"},
    {"code": 12, "label": "75-79 thn"},
    {"code": 13, "label": "80+ thn"},
]

AGE_LABEL_MAP: Dict[int, str] = {item["code"]: item["label"] for item in AGE_OPTIONS}

GEN_HLTH_OPTIONS: List[Dict[str, Any]] = [
    {"code": 1, "label": "1 - Sangat Baik"},
    {"code": 2, "label": "2 - Baik"},
    {"code": 3, "label": "3 - Cukup"},
    {"code": 4, "label": "4 - Kurang"},
    {"code": 5, "label": "5 - Buruk"},
]

GEN_HLTH_SHORT: Dict[int, str] = {
    1: "Sangat Baik",
    2: "Baik",
    3: "Cukup",
    4: "Kurang",
    5: "Buruk",
}

BRFSS_TRAINING_REFERENCE_ROWS = 63197
BRFSS_TRAIN_SPLIT_ROWS = 50557
BRFSS_TEST_SPLIT_ROWS = 12640


def now_wib_str() -> str:
    """Mengembalikan timestamp WIB (UTC+7) berformat YYYY-MM-DD HH:MM:SS."""
    return datetime.now(WIB).strftime("%Y-%m-%d %H:%M:%S")


def age_label_of(age_code: Any) -> str:
    try:
        return AGE_LABEL_MAP.get(int(age_code), f"Kode {age_code}")
    except (TypeError, ValueError):
        return "-"


def bmi_category_of(bmi: Any) -> str:
    """Kategori BMI standar WHO yang dipakai GlucoSafe."""
    try:
        val = float(bmi)
    except (TypeError, ValueError):
        return "Tidak Diketahui"
    if val < 18.5:
        return "Kurang"
    if val < 25.0:
        return "Normal"
    if val < 30.0:
        return "Berlebih"
    return "Obesitas"


def format_input_summary(features: Dict[str, Any]) -> str:
    """Ringkasan ringkas 15 fitur klinis untuk tabel telemetri."""
    bmi = features.get("BMI", "-")
    age_txt = age_label_of(features.get("Age"))
    sex_txt = "L" if int(features.get("Sex", 0)) == 1 else "P"
    gen_hlth = features.get("GenHlth", "-")

    flags: List[str] = []
    if int(features.get("HighBP", 0)) == 1:
        flags.append("Hipertensi")
    if int(features.get("HighChol", 0)) == 1:
        flags.append("Kolesterol")
    if int(features.get("Smoker", 0)) == 1:
        flags.append("Perokok")
    if int(features.get("HeartDiseaseorAttack", 0)) == 1:
        flags.append("Jantung")
    if int(features.get("Stroke", 0)) == 1:
        flags.append("Stroke")
    if int(features.get("DiffWalk", 0)) == 1:
        flags.append("Sulit Jalan")

    flags_str = ", ".join(flags) if flags else "Tanpa komorbid mayor"
    return f"BMI {bmi} | {sex_txt}, {age_txt} | GenHlth {gen_hlth}/5 | {flags_str}"


def generate_clinical_recommendations(
    features: Dict[str, Any], risk_label: str, bmi: float
) -> List[Dict[str, str]]:
    """Menghasilkan rekomendasi klinis identik dengan backend/src/services/screeningService.js."""
    recs: List[Dict[str, str]] = []

    if risk_label == "Tinggi":
        recs.append(
            {
                "category": "Pemeriksaan",
                "title": "Segera Konsultasi ke Dokter",
                "description": (
                    "Risiko tergolong tinggi. Disarankan pemeriksaan gula darah puasa "
                    "atau HbA1c di fasilitas kesehatan terdekat."
                ),
            }
        )
    elif risk_label == "Sedang":
        recs.append(
            {
                "category": "Pemeriksaan",
                "title": "Tes Gula Darah dalam 1 Bulan",
                "description": (
                    "Risiko tergolong sedang. Jadwalkan pemeriksaan gula darah dalam "
                    "1 bulan ke depan sambil memperbaiki pola hidup."
                ),
            }
        )
    else:
        recs.append(
            {
                "category": "Pemeriksaan",
                "title": "Cek Gula Darah Berkala",
                "description": (
                    "Lakukan pemeriksaan gula darah minimal setahun sekali untuk "
                    "memantau stabilitas metabolik."
                ),
            }
        )

    if int(features.get("PhysActivity", 0)) == 0:
        recs.append(
            {
                "category": "Aktivitas Fisik",
                "title": "Mulai Olahraga Ringan 30 Menit/Hari",
                "description": (
                    "Targetkan jalan cepat atau aktivitas aerobik ringan minimal "
                    "150 menit per minggu untuk meningkatkan sensitivitas insulin."
                ),
            }
        )

    if int(features.get("Fruits", 0)) == 0 or int(features.get("Veggies", 0)) == 0:
        recs.append(
            {
                "category": "Nutrisi",
                "title": "Perbanyak Buah & Sayuran",
                "description": (
                    "Tingkatkan asupan serat harian dari buah segar dan sayuran "
                    "serta kurangi minuman bergula tambahan."
                ),
            }
        )

    if int(features.get("Smoker", 0)) == 1:
        recs.append(
            {
                "category": "Gaya Hidup",
                "title": "Pertimbangkan Berhenti Merokok",
                "description": (
                    "Kebiasaan merokok berkorelasi kuat dengan resistensi insulin "
                    "dan komplikasi vaskular."
                ),
            }
        )

    if int(features.get("HighBP", 0)) == 1:
        recs.append(
            {
                "category": "Kesehatan",
                "title": "Pantau Tekanan Darah Secara Berkala",
                "description": (
                    "Kontrol tekanan darah mingguan dan batasi asupan natrium harian."
                ),
            }
        )

    if int(features.get("HighChol", 0)) == 1:
        recs.append(
            {
                "category": "Kesehatan",
                "title": "Kendalikan Kadar Kolesterol",
                "description": (
                    "Kurangi lemak jenuh dan prioritaskan lemak tak jenuh serta serat larut."
                ),
            }
        )

    if bmi > 27.5:
        recs.append(
            {
                "category": "Nutrisi",
                "title": "Konsultasi Gizi untuk Berat Badan Ideal",
                "description": (
                    "BMI melebihi ambang populasi Asia (27.5). Susun target penurunan "
                    "berat badan bertahap yang berkelanjutan."
                ),
            }
        )

    return recs
