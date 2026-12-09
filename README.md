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
