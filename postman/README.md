# Automated Testing & CI/CD — GlucoSafe

## 1. Struktur File Postman
- `postman/GlucoSafe_API.postman_collection.json` — Collection utama (urutan: Auth -> Profile -> Screening -> Negative/Security).
- `postman/local.postman_environment.json` — Environment lokal (`http://localhost:3000`).
- `postman/staging.postman_environment.json` — Environment staging/CI.

## 2. Variabel Environment
| Variabel | Fungsi |
| :--- | :--- |
| `base_url` | Base URL backend API (tanpa `/` di akhir) |
| `access_token` | JWT token user utama (terisi otomatis saat login) |
| `secondary_access_token` | JWT token user kedua untuk pengujian BOLA/IDOR |
| `created_screening_id` | ID hasil skrining terbaru (terisi otomatis saat submit skrining) |
| `test_email` | Email akun uji |
| `test_password` | Password akun uji |

## 3. Menjalankan Seluruh Test Secara Lokal
### Backend Node.js
```bash
cd backend
npm test
```

### Web Flask
```bash
cd web-flask
pytest -v
```

### Mobile Flutter
```bash
cd glucosafe
flutter test
```

### Automated API Test (Newman + HTML Report)
```bash
npx --yes -p newman -p newman-reporter-htmlextra newman run \
  postman/GlucoSafe_API.postman_collection.json \
  -e postman/local.postman_environment.json \
  --reporters cli,htmlextra \
  --reporter-htmlextra-export reports/api-execution-report.html
```

## 4. Laporan CI/CD di GitHub Actions
- `.github/workflows/backend-ci.yml`: Unit test `backend` dan `web-flask`.
- `.github/workflows/flutter-ci.yml`: Format, analyze, unit/widget test, dan build Flutter.
- `.github/workflows/api-testing.yml`: Menjalankan Newman dan mengunggah artifact `api-execution-report` (`reports/api-execution-report.html`) di halaman summary workflow run.