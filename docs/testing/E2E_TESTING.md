# Dokumentasi E2E Testing GlucoSafe (UI Mobile & API Flow)

Dokumen ini menjelaskan arsitektur, cara menjalankan, daftar skenario uji, serta hasil eksekusi aktual untuk pengujian **End-to-End (E2E) UI Mobile** (`glucosafe/integration_test/`) dan **End-to-End (E2E) API Flow** (`backend/e2e/`) pada proyek GlucoSafe.

---

## 1. Strategi & Arsitektur Pengujian

Pengujian E2E GlucoSafe dirancang **hermetic dan deterministik** agar dapat dijalankan kapan saja di laptop developer maupun CI GitHub Actions tanpa bergantung pada jaringan, database produksi Railway/TiDB, atau layanan ML Flask yang sedang aktif — namun tetap menyediakan opsi menjalankan E2E UI terhadap backend asli.

```mermaid
flowchart LR
  subgraph UI["E2E UI Mobile (Flutter integration_test)"]
    T1["Flow Tests<br/>(12 skenario)"] --> APP["GlucoSafeApp (asli)"]
    APP -- "ApiClient.clientOverride" --> FB["FakeBackend (MockClient, in-memory)"]
    APP -. "--dart-define E2E_REAL_BACKEND=true" .-> RB["Backend Asli (API_BASE_URL)"]
  end

  subgraph API["E2E API Flow (Node node:test)"]
    T2["API Flow Tests<br/>(43 test case / 7 grup)"] -- "HTTP fetch" --> EX["Express app asli (:0)"]
    EX -- "SQL asli controller" --> SQ["SQLite :memory:<br/>(adapter mysql2)"]
    EX -- "POST /api/predict" --> ML["Stub ML Server (:0)"]
  end
```

### Prinsip Desain
1. **E2E UI Mobile (`glucosafe/integration_test/`)**:
   - Menjalankan widget root `GlucoSafeApp` secara penuh (navigasi, state form skrining, validasi input, penyimpanan sesi `SharedPreferences` & `FlutterSecureStorage`).
   - Seluruh panggilan HTTP dicegat oleh `FakeBackend` in-memory melalui `ApiClient.clientOverride` dan `http.runWithClient`, meniru kontrak respons `{success, message, data, pagination}` milik backend Express.
   - Mendukung mode backend asli via `--dart-define=E2E_REAL_BACKEND=true --dart-define=API_BASE_URL=<url>`.
2. **E2E API Flow (`backend/e2e/`)**:
   - Menyalakan instance **Express asli** (`src/app.js`) pada port acak (`127.0.0.1:0`), melewati seluruh stack middleware (`cors`, `express.json`, `rateLimiter`, `authMiddleware`, `multer`, Zod validator, dan error handler).
   - Menggunakan **SQLite in-memory** (`node:sqlite` bawaan Node ≥ 22.5) dengan adapter antarmuka `mysql2` (`execute` & `query` termasuk bulk insert `VALUES ?`), sehingga query SQL di controller benar-benar dieksekusi terhadap skema tabel `users`, `screening_results`, dan `recommendations`.
   - Menggunakan server HTTP stub untuk layanan ML (`POST /api/predict`) yang menghitung skor secara deterministik dan dapat disimulasikan gagal (`503`).

---

## 2. Cara Menjalankan

### A. E2E API Flow (`backend/`)
Membutuhkan **Node.js ≥ 22.5** (untuk modul bawaan `node:sqlite`).

```powershell
cd backend
npm run test:e2e    # Menjalankan seluruh E2E API flow (43 test)
npm test            # Menjalankan unit test backend (88 test)
```

### B. E2E UI Mobile (`glucosafe/`)

**1. Headless (tanpa emulator & tanpa Visual Studio C++):**
```powershell
cd glucosafe
flutter test -d flutter-tester integration_test/auth_flow_test.dart
flutter test -d flutter-tester integration_test/screening_flow_test.dart
flutter test -d flutter-tester integration_test/profile_flow_test.dart
flutter test -d flutter-tester integration_test/session_flow_test.dart
```

**2. Di emulator Android / HP fisik / Desktop (Windows dengan Visual Studio C++ atau Linux dengan `xvfb-run`):**
```powershell
cd glucosafe
flutter test integration_test -d <device_id>
# Contoh Linux CI:
xvfb-run -a flutter test integration_test -d linux
```

**3. Mode backend asli (opsional):**
```powershell
cd glucosafe
flutter test integration_test/auth_flow_test.dart -d <device_id> `
  --dart-define=E2E_REAL_BACKEND=true `
  --dart-define=API_BASE_URL=http://localhost:3000
```

**4. Verifikasi kualitas & unit/widget test Flutter:**
```powershell
cd glucosafe
dart format --output=none --set-exit-if-changed lib test integration_test
flutter analyze
flutter test
```

---

## 3. Daftar Skenario & Hasil Eksekusi

Tanggal eksekusi terakhir: **10 Desember 2026**
Lingkungan eksekusi lokal: Windows 11, Node.js `v24.21.0`, Flutter SDK (`flutter-tester` untuk UI E2E; target `-d windows` memerlukan Visual Studio Desktop C++ workload dan tervalidasi di CI Linux).

### A. E2E UI Mobile (`glucosafe/integration_test/`) — 12/12 Lulus

| ID | File | Judul Skenario | Prasyarat | Langkah Utama | Hasil yang Diharapkan | Status | Hasil Aktual |
| :--- | :--- | :--- | :--- | :--- | :--- | :---: | :--- |
| **E2E-UI-01** | `auth_flow_test.dart` | Register → Login → Home | Belum login | Buka Daftar → isi nama, email, sandi, konfirmasi → submit → klik Masuk → login dengan akun baru | Masuk ke `HomePage`, menampilkan sapaan `Halo, Budi Santoso` dan tombol `Mulai Skrining Baru` | **LULUS** | Lulus (`auth_flow_test.dart`) |
| **E2E-UI-02** | `auth_flow_test.dart` | Login password salah | Akun terdaftar | Buka Masuk → isi email benar & sandi salah → klik Masuk | Muncul pesan `Email atau password salah.`, tetap di halaman Login | **LULUS** | Lulus (`auth_flow_test.dart`) |
| **E2E-UI-03** | `auth_flow_test.dart` | Validasi form kosong | Belum login | Submit form kosong di Login dan Register | Muncul pesan validasi lokal, 0 request HTTP dikirim ke server | **LULUS** | Lulus (`auth_flow_test.dart`) |
| **E2E-UI-04** | `auth_flow_test.dart` | Logout menghapus sesi | Sudah login | Buka Profil → klik `Keluar dari Akun` → konfirmasi `Keluar` | Kembali ke halaman Login, token di `StorageService` menjadi `null` | **LULUS** | Lulus (`auth_flow_test.dart`) |
| **E2E-UI-05** | `screening_flow_test.dart` | Skrining 4 langkah (Risiko Rendah) | Sudah login | Klik `Mulai Skrining Baru` → isi Langkah 1–4 profil sehat → klik `Cek Risiko Saya` | Halaman `Hasil Skrining` tampil dengan `Risiko Rendah`, rekomendasi, dan payload 16 field terkirim ke `/api/screenings/predict` | **LULUS** | Lulus (`screening_flow_test.dart`) |
| **E2E-UI-06** | `screening_flow_test.dart` | Skrining Risiko Tinggi | Sudah login | Isi Langkah 1–4 dengan faktor risiko tinggi (BMI obesitas, hipertensi, kolesterol, kesehatan buruk) | Menampilkan kategori `Risiko Tinggi` dan rekomendasi `Segera Konsultasi ke Dokter` | **LULUS** | Lulus (`screening_flow_test.dart`) |
| **E2E-UI-07** | `screening_flow_test.dart` | Simpan ke Riwayat → Detail Skrining | Sudah login | Selesaikan skrining → klik `Simpan ke Riwayat` → ketuk kartu `Terbaru` | Pindah ke `HistoryPage` (`Total 1 Pemeriksaan`), lalu membuka `Detail Skrining` lengkap dengan jawaban & rekomendasi | **LULUS** | Lulus (`screening_flow_test.dart`) |
| **E2E-UI-08** | `screening_flow_test.dart` | Error server saat prediksi | Sudah login, `/predict` diset `502` | Selesaikan Langkah 1–4 → klik `Cek Risiko Saya` | Aplikasi tidak crash, tetap di Langkah 4, menampilkan pesan error dari server di SnackBar | **LULUS** | Lulus (`screening_flow_test.dart`) |
| **E2E-UI-09** | `profile_flow_test.dart` | Edit nama profil | Sudah login | Buka Profil → `Edit Profil` → ubah nama → `Simpan Perubahan` → kembali ke Home | Nama baru tampil di halaman Profil dan ikut terbarui di `HomePage` (`Halo, Citra Baru`) | **LULUS** | Lulus (`profile_flow_test.dart`) |
| **E2E-UI-10** | `profile_flow_test.dart` | Ganti kata sandi → Login ulang | Sudah login | Buka Profil → `Ganti Kata Sandi` → isi sandi lama & baru → simpan → login dengan sandi baru | Otomatis keluar ke halaman Login, lalu login dengan kata sandi baru berhasil masuk Home | **LULUS** | Lulus (`profile_flow_test.dart`) |
| **E2E-UI-11** | `session_flow_test.dart` | Token kedaluwarsa saat start | Token JWT `exp` lampau tersimpan | Jalankan aplikasi (`GlucoSafeApp`) | Diarahkan ke `WelcomePage` dan token kedaluwarsa otomatis dihapus dari storage | **LULUS** | Lulus (`session_flow_test.dart`) |
| **E2E-UI-12** | `session_flow_test.dart` | Token valid saat start | Token JWT valid tersimpan | Jalankan aplikasi (`GlucoSafeApp`) | Langsung masuk ke `HomePage` tanpa melalui login ulang | **LULUS** | Lulus (`session_flow_test.dart`) |

---

### B. E2E API Flow (`backend/e2e/`) — 43/43 Lulus (7 Grup Skenario)

| ID | File | Grup Skenario | Cakupan Endpoint & Verifikasi | Jumlah Test | Status |
| :--- | :--- | :--- | :--- | :---: | :---: |
| **E2E-API-01** | `apiFlow.e2e.js` | Journey utama pengguna | `GET /health` → `POST /auth/register` (normalisasi email, bcrypt hash, duplikat `409`) → `POST /auth/login` (JWT, hash tidak bocor) → `GET/PUT /users/me` → `POST /screenings/predict` (15 fitur BRFSS terkirim ke ML, tidak simpan DB) → `POST /screenings` (`201`, simpan hasil + rekomendasi) → `GET /screenings/history` (pagination) → `GET /screenings/:id` → `GET /screenings/:id/recommendations` → `PATCH /users/me/password` (sandi lama `401`, sandi baru `200`) | 12 | **LULUS** |
| **E2E-API-02** | `apiFlow.e2e.js` | Kategori risiko & pagination | Penyimpanan dan rekomendasi untuk kategori `Rendah`, `Sedang`, `Tinggi`; urutan terbaru-dulu; pagination `hasMore` & validasi parameter pagination (`400`) | 5 | **LULUS** |
| **E2E-API-03** | `security.e2e.js` | Autentikasi & otorisasi (IDOR) | 8 endpoint terproteksi tanpa token (`401`), token secret palsu (`401`), token kedaluwarsa (`401`), akses lintas-user/IDOR (`404` detail, list kosong rekomendasi & riwayat), bentrok email (`409`), ID non-numerik (`400`) | 15 | **LULUS** |
| **E2E-API-04** | `apiFlow.e2e.js` | Validasi input skrining & auth | Field skrining di luar rentang (`400` + `errors`, 0 baris tersimpan), field tambahan tak dikenal ditolak (Zod strict), password register < 8 karakter (`400`) | 3 | **LULUS** |
| **E2E-API-05** | `apiFlow.e2e.js` | Ketahanan saat ML tidak tersedia | Stub ML mengembalikan `503` → submit mengembalikan `502` & tidak menyimpan baris korup; saat ML pulih → submit kembali `201` | 2 | **LULUS** |
| **E2E-API-06** | `security.e2e.js` | Upload & hapus foto profil | Upload PNG 1×1 (`photo_url` tersimpan & file dapat diakses via `/uploads/...`), upload ulang menghapus file lama, file > 2 MB ditolak (`400`), file non-gambar ditolak (`400`), `DELETE /users/me/photo` menghapus file & mengosongkan `photo_url` | 5 | **LULUS** |
| **E2E-API-07** | `rateLimit.e2e.js` | Rate limiting login | 10 percobaan login gagal mengembalikan `401`; percobaan ke-11 dalam jendela 15 menit diblokir `429` dengan header `Retry-After` | 1 | **LULUS** |

---

## 4. Matriks Cakupan Fitur vs. Lapisan Pengujian

| Area Fitur | Unit Test Backend (`backend/test/`) | E2E API Flow (`backend/e2e/`) | Postman / Newman (`postman/`) | Widget / Unit Test Flutter (`glucosafe/test/`) | E2E UI Mobile (`glucosafe/integration_test/`) |
| :--- | :---: | :---: | :---: | :---: | :---: |
| Registrasi & Login (JWT, validasi, duplikat) | ✓ | ✓ | ✓ | ✓ | ✓ |
| Sesi & kedaluwarsa token | — | ✓ | ✓ | ✓ | ✓ |
| Rate limiting login (`429`) | ✓ | ✓ | ✓ | — | — |
| Profil (lihat & edit nama/email) | ✓ | ✓ | ✓ | ✓ | ✓ |
| Ganti kata sandi & login ulang | ✓ | ✓ | ✓ | ✓ | ✓ |
| Upload & hapus foto profil (`multer`) | ✓ | ✓ | — | — | — *(native picker)* |
| Form skrining 4 langkah & kalkulasi BMI | ✓ | ✓ | ✓ | ✓ | ✓ |
| Prediksi ML (`POST /predict`) & fallback error `502` | ✓ | ✓ | ✓ | ✓ | ✓ |
| Simpan skrining, riwayat, pagination & detail | ✓ | ✓ | ✓ | ✓ | ✓ |
| Keamanan lintas-user (IDOR / BOLA) | ✓ | ✓ | ✓ | — | — |
| **Total Test Lulus Saat Ini** | **88** | **43** | *(staging/prod CI)* | **104** | **12** |

---

## 5. Integrasi CI/CD

- **`.github/workflows/backend-ci.yml`** → job `backend-e2e` (Node 22) menjalankan `npm run test:e2e` pada setiap push/PR ke `main` dan `develop`.
- **`.github/workflows/flutter-ci.yml`** → job `integration-test` (Ubuntu Linux + `xvfb-run`) menjalankan `flutter test integration_test -d linux` pada setiap push/PR yang menyentuh `glucosafe/`.
