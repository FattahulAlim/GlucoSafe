# GlucoSafe: Portal Admin Telemetri & Model ML (`web-flask`)

Layanan web Flask untuk operasional model Machine Learning deteksi risiko diabetes GlucoSafe (15 fitur BRFSS 2015), dilengkapi autentikasi tertutup khusus 5 administrator tim PBL, telemetri inferensi real-time, Live Clinical Workbench, Model Registry, Statistik Klinis, Audit Trail, dan Dataset Manager (CSV batch hingga 500.000 baris + sinkronisasi MySQL mobile).

## Daftar 5 Akun Administrator Resmi

Registrasi publik ditutup. Portal hanya dapat diakses oleh 5 akun berikut menggunakan **Username** atau **Email**:

1. **Muhammad Rayhan Zamzami** (`mrayhan` / `zmuhammadrayhan@gmail.com`)
2. **Fattahul Alim** (`fattahul` / `fathalim1512@gmail.com`)
3. **Irfan Pandu Pratama** (`irfanpandu` / `irfanpanduutama@gmail.com`)
4. **Maulidya Afriani** (`maulidya` / `maulidyafriani@gmail.com`)
5. **Mufliha Hafsyah Shahieza** (`mufliha` / `muflihahafsyah@gmail.com`)

Kata sandi awal di-seed otomatis dari variabel lingkungan `ADMIN_DEFAULT_PASSWORD` (default dev: `GlucoSafe#Admin2026`, dapat di-override per akun di `.env`). Setiap admin dapat mengganti kata sandinya sendiri melalui tombol **Ubah Sandi** pada header dashboard.

## Fitur Utama

- **Autentikasi Ketat & Audit Trail**: Sesi terproteksi CSRF (`scrypt` password hashing, rate-limiting percobaan gagal, pencatatan lengkap `LOGIN_SUCCESS`, `LOGIN_FAILED`, `LOGOUT`, `LIVE_PREDICT`, `MODEL_SWITCH`, `BATCH_UPLOAD`, `PASSWORD_CHANGE`).
- **Ringkasan KPI & 2 Visualisasi Analitik**: ROC-AUC, Recall, F1-Score, Akurasi, rata-rata latensi server (`ms`), perbandingan 5 algoritma BRFSS 2015 (`ANN`, `SVM`, `KNN`, `Random Forest`, `Naive Bayes`), dan distribusi risiko per 13 kelompok usia.
- **Live Clinical Workbench**: Simulasi langsung 15 fitur BRFSS 2015 dengan kalkulasi BMI otomatis, preset profil cepat, tampilan rekomendasi klinis, perekaman otomatis ke `prediction_logs`, serta opsi sinkronisasi ke `screening_results` MySQL.
- **Model Registry Switchable**: Mengaktifkan pergantian artefak model secara langsung (`v1.1-ann` dan `v1.0-svm`) tanpa restart server.
- **Dataset Manager**: Pengolahan CSV streaming hingga 500.000 baris, unduh contoh CSV, unduh hasil prediksi, dan riwayat batch tersimpan.
- **Kompatibilitas API Mobile**:
  - `GET /api/health`
  - `POST /api/predict` (otomatis merekam telemetri `api_mobile` ke `prediction_logs`)

## Penyimpanan Data (MySQL Utama + SQLite Dev Fallback)

Saat MySQL GlucoSafe dapat dijangkau, 5 tabel admin & telemetri (`admin_users`, `prediction_logs`, `model_registry`, `audit_logs`, `dataset_batches`) berjalan langsung berdampingan dengan `users`, `screening_results`, dan `recommendations`. Jika MySQL tidak aktif saat pengembangan lokal atau pengujian, layanan otomatis fallback ke SQLite lokal (`instance/glucosafe_admin.db`) dengan status jujur pada header konsol.

## Menjalankan Aplikasi

```powershell
cd "D:\KULIAH\Semester 5\Project Base Learning\GlucoSafe\web-flask"
python -m pip install -r requirements.txt -r requirements-ml.txt
python app.py
```

Akses:
- Portal Admin: `http://localhost:5000/` (otomatis ke `/admin/login`)
- Health API: `http://localhost:5000/api/health`

## Menjalankan Pengujian

```powershell
cd "D:\KULIAH\Semester 5\Project Base Learning\GlucoSafe\web-flask"
pytest tests -v
```
