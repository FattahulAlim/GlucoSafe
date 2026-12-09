<p align="center">
  <img src="glucosafe/assets/images/logo.png" alt="Logo GlucoSafe" width="110" />
</p>

<h1 align="center">GlucoSafe</h1>

<p align="center">
  <strong>Buku Panduan Pengguna, Admin, & Developer</strong><br />
  Skrining dini risiko diabetes berbasis Machine Learning (15 fitur BRFSS 2015) dengan aplikasi mobile Flutter, REST API Express, dan Portal Admin Telemetri Flask.
</p>

<p align="center">
  <code>Flutter</code> &middot; <code>Node.js Express 5</code> &middot; <code>Python Flask ML</code> &middot; <code>MySQL</code> &middot; <code>ANN · BRFSS 2015</code> &middot; <a href="https://github.com/FattahulAlim/GlucoSafe/actions/workflows/flutter-ci.yml">CI/CD Workflow</a>
</p>

---

## Tentang GlucoSafe

**GlucoSafe** membantu pengguna mengecek risiko diabetes tipe-2 secara mandiri hanya dalam 4 langkah singkat. Jawaban pengguna diproses oleh model **Artificial Neural Network (ANN)** yang dilatih menggunakan 15 indikator kesehatan dari dataset *CDC BRFSS 2015*, lalu menghasilkan persentase risiko, kategori risiko, dan rekomendasi gaya hidup yang bisa langsung diterapkan.

Di balik layar, GlucoSafe juga dilengkapi **Portal Admin Web** agar tim bisa memantau akurasi model, mencoba simulasi klinis secara langsung, memproses data CSV massal, hingga mengganti versi model ML tanpa mematikan server.

```mermaid
flowchart LR
    M["Aplikasi Mobile<br/>(Flutter)"] -- "REST API + JWT" --> B["Backend API<br/>(Express + MySQL)"]
    B -- "POST /api/predict" --> F["Layanan ML & Portal Admin<br/>(Flask)"]
    F -- "ANN / SVM" --> ML["Model BRFSS 2015"]
    F -- "Telemetri & Audit" --> B
```

> [!IMPORTANT]
> **Catatan Medis:** Hasil prediksi GlucoSafe bersifat edukatif untuk deteksi dini, bukan pengganti diagnosis dokter. Jika hasil menunjukkan risiko sedang atau tinggi, sebaiknya lakukan pemeriksaan lanjutan (seperti cek gula darah puasa atau HbA1c) di fasilitas kesehatan.

---

## Panduan Pengguna — Aplikasi Mobile

Bagian ini menjelaskan cara menggunakan aplikasi **GlucoSafe** di HP Android/iOS dari awal sampai membaca hasil skrining.

### Masuk & Atur Akun
1. **Daftar Akun:** Buka aplikasi → pilih **Daftar**, masukkan nama lengkap, email aktif, dan kata sandi.
2. **Login:** Masuk dengan email dan kata sandi yang sudah terdaftar. Sesi otomatis tersimpan aman di perangkat.
3. **Lupa Kata Sandi:** Tekan **Lupa Kata Sandi** di halaman login → masukkan email → buka tautan pemulihan yang masuk ke inbox → buat kata sandi baru.

### Melakukan Skrining (4 Langkah)
Dari halaman **Beranda**, tekan **Mulai Skrining** lalu isi formulir secara berurutan:

- **Langkah 1 — Data Diri**
  Isi jenis kelamin, kelompok usia (rentang 1–13 standar BRFSS), tinggi badan (`cm`), dan berat badan (`kg`). Nilai **BMI** otomatis terhitung oleh aplikasi.
- **Langkah 2 — Riwayat Kesehatan**
  Jawab pertanyaan Ya/Tidak seputar tekanan darah tinggi, kolesterol tinggi, riwayat stroke, riwayat penyakit jantung, dan kesulitan berjalan atau naik tangga.
- **Langkah 3 — Kebiasaan Sehari-hari**
  Isi kebiasaan merokok (≥100 batang seumur hidup), aktivitas fisik dalam 30 hari terakhir, serta konsumsi rutin buah dan sayuran setiap hari.
- **Langkah 4 — Kondisi Umum**
  Pilih penilaian kondisi kesehatan umum (skala `1` Sangat Baik sampai `5` Buruk), serta jumlah hari kesehatan mental dan fisik terasa kurang baik dalam 30 hari terakhir (`0–30` hari).

### Membaca Hasil Skrining
Setelah formulir dikirim, halaman hasil akan menampilkan persentase risiko, nilai BMI, dan rekomendasi terarah di kategori **Nutrisi**, **Aktivitas Fisik**, dan **Pemeriksaan**:

| Kategori | Skor Risiko | Arti & Langkah yang Disarankan |
| :--- | :---: | :--- |
| **Risiko Rendah** | `< 20%` | Kondisi metabolik terpantau stabil dalam batas aman. Pertahankan pola hidup sehat dan cek berkala. |
| **Risiko Sedang** | `20% – 44,99%` | Ada kecenderungan risiko sedang. Perbaiki pola makan, tambah aktivitas fisik, dan pantau rutin. |
| **Risiko Tinggi** | `>= 45%` | Sangat dianjurkan berkonsultasi dengan dokter atau fasilitas kesehatan untuk pemeriksaan medis lanjutan. |

### Fitur Lainnya di Aplikasi
- **Riwayat Skrining:** Cek kembali seluruh hasil skrining sebelumnya lengkap dengan detail jawaban dan rekomendasinya.
- **Profil:** Ubah nama profil, unggah/hapus foto profil (gambar maksimal `2 MB`), ganti kata sandi, atau keluar akun.
- **Notifikasi:** Terima pengingat skrining dan pembaruan melalui push notification (Firebase Cloud Messaging).

---

## Panduan Admin — Portal Web & Telemetri ML

Portal Admin (`web-flask/`) dipakai oleh tim pengelola untuk memantau kinerja model Machine Learning dan data telemetri dari aplikasi mobile.

### Login Administrator
- Akses portal melalui halaman `/admin/login`.
- Pendaftaran publik **ditutup** — portal hanya bisa diakses oleh **5 akun administrator resmi** tim GlucoSafe (detail teknis ada di [`web-flask/README.md`](web-flask/README.md)).
- Setelah login pertama kali, segera ganti kata sandi default melalui tombol **Ubah Sandi** di pojok atas dashboard.

### Yang Bisa Dilakukan di Portal Admin
- **Dashboard KPI & Analitik:** Pantau metrik performa model (*ROC-AUC*, *Recall*, *F1-Score*, *Akurasi*, rata-rata latensi server), perbandingan 5 algoritma BRFSS 2015 (`ANN`, `SVM`, `KNN`, `Random Forest`, `Naive Bayes`), dan sebaran risiko per 13 kelompok usia.
- **Live Clinical Workbench:** Simulasikan langsung 15 fitur pasien dengan kalkulasi BMI otomatis dan preset profil cepat. Hasilnya tercatat otomatis di `prediction_logs` dan bisa disinkronkan ke `screening_results` MySQL.
- **Model Registry:** Ganti model aktif secara langsung antara **`v1.1-ann`** dan **`v1.0-svm`** tanpa perlu restart server.
- **Dataset Manager:** Unggah file CSV untuk prediksi massal hingga **500.000 baris** secara streaming, unduh templat CSV, dan ekspor hasil prediksinya.
- **Audit Trail:** Semua aksi penting (`LOGIN_SUCCESS`, `LOGIN_FAILED`, `LOGOUT`, `LIVE_PREDICT`, `MODEL_SWITCH`, `BATCH_UPLOAD`, `PASSWORD_CHANGE`) terekam otomatis.

---

## Panduan Developer — Menjalankan di Lokal

### Yang Perlu Disiapkan
- **Node.js** `v18+` & `npm`
- **Python** `3.10+` & `pip`
- **MySQL** `8.0+` / MariaDB
- **Flutter SDK** (Dart `^3.13.1`)

### 1. Siapkan Database MySQL
Clone repositori ini lalu impor skema database awal:

```bash
git clone https://github.com/FattahulAlim/GlucoSafe.git
cd GlucoSafe
mysql -u root -p < backend/database/glucosafe.sql
```

> [!NOTE]
> Tabel `users`, `screening_results`, dan `recommendations` dibuat dari `glucosafe.sql`. Lima tabel admin & telemetri (`admin_users`, `prediction_logs`, `model_registry`, `audit_logs`, `dataset_batches`) otomatis dibuat saat `web-flask` dijalankan. Kalau MySQL belum menyala saat dev lokal, `web-flask` otomatis fallback ke SQLite lokal (`web-flask/instance/glucosafe_admin.db`).

### 2. Jalankan Layanan ML & Portal Admin (`web-flask`)
```bash
cd web-flask
cp .env.example .env
python -m pip install -r requirements.txt -r requirements-ml.txt
python app.py
```
Buka `http://localhost:5000/` untuk Portal Admin atau `http://localhost:5000/api/health` untuk cek status API ML.

### 3. Jalankan Backend REST API (`backend`)
Buka terminal baru:
```bash
cd backend
cp .env.example .env
npm install
npm run dev
```
Cek `http://localhost:3000/api/health` — pastikan `ML_API_URL=http://127.0.0.1:5000` di `backend/.env`.

### 4. Jalankan Aplikasi Mobile (`glucosafe`)
Buka terminal baru:
```bash
cd glucosafe
flutter pub get
flutter run
```
Secara default [`glucosafe/lib/core/config/api_config.dart`](glucosafe/lib/core/config/api_config.dart) mengarah ke server produksi. Kalau ingin tes ke backend lokal, ubah `ApiConfig.baseUrl` ke:
- **Android Emulator:** `http://10.0.2.2:3000`
- **HP Fisik (Wi-Fi yang sama):** `http://<IP-LOKAL-LAPTOP>:3000`

<details>
<summary><strong>Lihat daftar konfigurasi variabel <code>.env</code> (backend &amp; web-flask)</strong></summary>

**`backend/.env`**
- `PORT` — port Express (default `3000`)
- `DB_HOST`, `DB_USER`, `DB_PASSWORD`, `DB_NAME` — koneksi MySQL (`glucosafe`)
- `JWT_SECRET` — secret token JWT
- `ML_API_URL` — URL layanan Flask (`http://127.0.0.1:5000`)
- `EMAIL_USER`, `EMAIL_PASS` — SMTP Gmail (App Password) untuk lokal, atau isi `BREVO_API_KEY` untuk produksi
- `APP_URL` — target deep link reset password (`glucosafe://reset-password`)
- `FIREBASE_SERVICE_ACCOUNT_JSON` — kredensial Firebase Admin (JSON/Base64) untuk FCM

**`web-flask/.env`**
- `PORT`, `FLASK_DEBUG` — port Flask (`5000`) & mode debug (`0`/`1`)
- `DB_HOST`, `DB_PORT`, `DB_USER`, `DB_PASSWORD`, `DB_NAME`, `DB_SSL_DISABLED` — koneksi MySQL
- `SECRET_KEY` — secret sesi & CSRF Flask
- `ADMIN_DEFAULT_PASSWORD` — kata sandi awal untuk seed 5 akun admin (wajib ganti di produksi)

</details>

---

## Peta Folder, API, & Model ML

| Folder | Isi & Peran |
| :--- | :--- |
| [`glucosafe/`](glucosafe/) | Kode sumber aplikasi mobile Flutter (auth, home, screening 4 langkah, history, profile) |
| [`backend/`](backend/) | REST API Express 5 (`/api/auth`, `/api/users`, `/api/screenings`) & skema SQL |
| [`web-flask/`](web-flask/) | Layanan prediksi (`POST /api/predict`) & Portal Admin Telemetri ([panduan detail](web-flask/README.md)) |
| [`ml-model/`](ml-model/) | Notebook eksperimen, `train_pipeline.py`, `config.json`, `ann_glucosafe.keras`, `scaler.pkl` |
| [`docs/`](docs/) | Kontrak endpoint lengkap ([`API_CONTRACT.md`](docs/API_CONTRACT.md)) |
| [`.github/workflows/`](.github/workflows/) | CI/CD otomatis: format, analyze, test, & build `release-apk` / `release-aab` |

### Melatih Ulang Model & Menjalankan Pengujian
Model utama menggunakan arsitektur **ANN 3 hidden layer (`64 → 32 → 16`)**, `dropout 0.4`, `BMI clipping [11.5, 47.5]`, `StandardScaler` pada 5 kolom numerik, dan **threshold `0.45`**.

```bash
# Uji pipeline ML tanpa dataset eksternal
python ml-model/train_pipeline.py --self-test

# Latih ulang seluruh 5 algoritma dari CSV BRFSS 2015
python ml-model/train_pipeline.py --data path/ke/BRFSS2015.csv --model all

# Jalankan pengujian tiap modul
cd backend && npm test
cd web-flask && pytest tests -v
cd glucosafe && flutter analyze && flutter test
```

---

## Kalau Menemui Kendala

- **Emulator tidak bisa konek ke backend lokal:** Gunakan `http://10.0.2.2:3000`, bukan `localhost`.
- **Prediksi skrining gagal / timeout:** Pastikan `web-flask` sudah berjalan di port `5000` dan `ML_API_URL` di `backend/.env` sesuai.
- **Portal Admin tampil dengan status SQLite fallback:** Layanan MySQL belum aktif atau kredensial `DB_*` di `web-flask/.env` belum cocok.
- **Upload foto profil ditolak:** Pastikan format gambar (JPG/PNG) dan ukuran maksimal **2 MB**.
- **CI GitHub Actions gagal di `google-services.json`:** Pastikan secret `GOOGLE_SERVICES_JSON` (isi file dalam format Base64) sudah ditambahkan di **Settings → Secrets and variables → Actions**.

---

## Tim Pengembang

Dikembangkan oleh Tim PBL **GlucoSafe**:

- **Muhammad Rayhan Zamzami**
- **Fattahul Alim**
- **Irfan Pandu Pratama**
- **Maulidya Afriani**
- **Mufliha Hafsyah Shahieza**

---

<p align="center">
  <em>GlucoSafe — Deteksi Lebih Awal, Hidup Lebih Terkendali.</em>
</p>
