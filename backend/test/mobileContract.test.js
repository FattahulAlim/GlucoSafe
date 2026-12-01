const test = require('node:test');
const assert = require('node:assert/strict');
const jwt = require('jsonwebtoken');
const request = require('supertest');
const { mock } = require('node:test');

process.env.JWT_SECRET = 'rahasia-khusus-test';

const db = require('../src/config/database');
const app = require('../src/app');

const originalExecute = db.execute;

test.beforeEach(() => {
  mock.method(console, 'error', () => {});
  db.execute = async () => {
    throw new Error('database tidak boleh dipanggil');
  };
});

test.afterEach(() => {
  db.execute = originalExecute;
  mock.restoreAll();
});

// Alamat yang dipanggil aplikasi Flutter (lib/core/services/*.dart).
const mobileCalls = [
  ['post', '/api/auth/login'],
  ['post', '/api/auth/register'],
  ['get', '/api/users/me'],
  ['put', '/api/users/me'],
  ['put', '/api/users/me/photo'],
  ['delete', '/api/users/me/photo'],
  ['post', '/api/users/fcm-token'],
  ['post', '/api/screenings/predict'],
  ['post', '/api/screenings'],
  ['get', '/api/screenings'],
  ['get', '/api/screenings/1'],
  ['get', '/api/screenings/1/recommendations'],
];

test('setiap alamat yang dipanggil aplikasi mobile ada di backend (bukan 404)', async () => {
  for (const [method, url] of mobileCalls) {
    const res = await request(app)[method](url).send({});

    assert.notEqual(res.status, 404, `${method.toUpperCase()} ${url} tidak ada di backend`);
  }
});

test('ganti kata sandi tersedia lewat PATCH /api/users/me/password', async () => {
  const token = jwt.sign({ userId: 7 }, process.env.JWT_SECRET, { expiresIn: '1h' });

  const res = await request(app)
    .patch('/api/users/me/password')
    .set('Authorization', `Bearer ${token}`)
    .send({});

  assert.equal(res.status, 400); // rute ada; ditolak karena isian kosong
});

test(
  'ganti kata sandi: alamat yang dipanggil aplikasi mobile (POST /api/users/me/password) ada di backend',
  { todo: 'UserService (Flutter) memakai POST, sedangkan backend hanya menyediakan PATCH' },
  async () => {
    const res = await request(app).post('/api/users/me/password').send({});

    assert.notEqual(res.status, 404);
  }
);