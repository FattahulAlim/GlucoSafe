// Menyalakan Express app asli di port acak dengan DB SQLite in-memory dan stub ML.
const fs = require('node:fs');
const path = require('node:path');
const { createSqliteDb } = require('./sqliteDb');
const { startMlStub } = require('./mlStub');

const BACKEND_ROOT = path.resolve(__dirname, '..', '..');
const AVATAR_DIR = path.join(BACKEND_ROOT, 'uploads', 'avatars');

function listAvatars() {
  return fs.existsSync(AVATAR_DIR) ? new Set(fs.readdirSync(AVATAR_DIR)) : new Set();
}

async function startTestServer() {
  // uploadMiddleware memakai path relatif './uploads/avatars'.
  process.chdir(BACKEND_ROOT);

  const ml = await startMlStub();

  // Di-set sebelum require app: dotenv tidak menimpa env yang sudah ada,
  // jadi kredensial asli di backend/.env tidak pernah dipakai.
  Object.assign(process.env, {
    NODE_ENV: 'test',
    JWT_SECRET: 'e2e-test-secret',
    ML_API_URL: ml.url,
    ML_MOCK_MODE: 'false',
    DB_HOST: '127.0.0.1',
    DB_USER: 'e2e',
    DB_PASSWORD: 'e2e',
    DB_NAME: 'glucosafe_e2e',
    DB_SSL_DISABLED: 'true',
    BREVO_API_KEY: '',
    EMAIL_PASS: '',
  });
  delete process.env.DB_SSL_CA;

  const db = createSqliteDb();
  const pool = require('../../src/config/database');
  const originalPool = { execute: pool.execute, query: pool.query, end: pool.end };
  pool.execute = db.execute;
  pool.query = db.query;

  const app = require('../../src/app');
  const server = await new Promise((resolve) => {
    const s = app.listen(0, '127.0.0.1', () => resolve(s));
  });
  const baseUrl = `http://127.0.0.1:${server.address().port}`;
  const avatarsBefore = listAvatars();

  async function api(method, urlPath, { token, body, form } = {}) {
    const headers = {};
    if (token) headers.Authorization = `Bearer ${token}`;
    let payload;
    if (form) {
      payload = form;
    } else if (body !== undefined) {
      headers['Content-Type'] = 'application/json';
      payload = JSON.stringify(body);
    }
    const res = await fetch(`${baseUrl}${urlPath}`, { method, headers, body: payload });
    const text = await res.text();
    let json = null;
    try { json = JSON.parse(text); } catch { /* bukan JSON */ }
    return { status: res.status, headers: res.headers, body: json, text };
  }

  async function registerAndLogin({ name, email, password }) {
    const reg = await api('POST', '/api/auth/register', { body: { name, email, password } });
    const login = await api('POST', '/api/auth/login', { body: { email, password } });
    return { reg, login, token: login.body?.data?.token, user: login.body?.data?.user };
  }

  async function close() {
    await new Promise((resolve) => server.close(resolve));
    await ml.close();
    pool.execute = originalPool.execute;
    pool.query = originalPool.query;
    await pool.end().catch(() => {});
    db.close();
    for (const file of listAvatars()) {
      if (!avatarsBefore.has(file)) fs.unlinkSync(path.join(AVATAR_DIR, file));
    }
  }

  return { baseUrl, api, registerAndLogin, db, ml, close };
}

const validScreening = Object.freeze({
  sex: 1,
  age: 5,
  height_cm: 170,
  weight_kg: 65,
  high_bp: 0,
  high_chol: 0,
  stroke: 0,
  heart_disease: 0,
  diff_walk: 0,
  smoker: 0,
  phys_activity: 1,
  fruits: 1,
  veggies: 1,
  gen_hlth: 2,
  ment_hlth: 0,
  phys_hlth: 0,
});

module.exports = { startTestServer, validScreening, AVATAR_DIR };
