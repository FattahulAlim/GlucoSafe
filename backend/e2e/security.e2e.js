// E2E-API-03 (keamanan/otorisasi) dan E2E-API-06 (foto profil).
const { describe, test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const jwt = require('jsonwebtoken');
const { startTestServer, validScreening, AVATAR_DIR } = require('./support/server');

// PNG 1x1 transparan.
const PNG_1PX = Buffer.from(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
  'base64',
);

function photoForm(buffer, filename, type) {
  const form = new FormData();
  form.append('photo', new Blob([buffer], { type }), filename);
  return form;
}

let ctx;
let alice;
let bob;
let aliceScreeningId;

before(async () => {
  ctx = await startTestServer();
  alice = await ctx.registerAndLogin({ name: 'Alice', email: 'alice@glucosafe.test', password: 'rahasia123' });
  bob = await ctx.registerAndLogin({ name: 'Bob', email: 'bob@glucosafe.test', password: 'rahasia123' });
  const res = await ctx.api('POST', '/api/screenings', { token: alice.token, body: validScreening });
  aliceScreeningId = res.body.data.id;
});

after(async () => {
  await ctx.close();
});

describe('E2E-API-03 Autentikasi & otorisasi', () => {
  const protectedRoutes = [
    ['GET', '/api/users/me'],
    ['PUT', '/api/users/me'],
    ['PATCH', '/api/users/me/password'],
    ['POST', '/api/screenings'],
    ['POST', '/api/screenings/predict'],
    ['GET', '/api/screenings/history'],
    ['GET', '/api/screenings/1'],
    ['GET', '/api/screenings/1/recommendations'],
  ];

  for (const [method, url] of protectedRoutes) {
    test(`${method} ${url} tanpa token → 401`, async () => {
      const res = await ctx.api(method, url, method === 'GET' ? {} : { body: {} });
      assert.equal(res.status, 401);
    });
  }

  test('token dengan secret palsu → 401', async () => {
    const forged = jwt.sign({ userId: alice.user.id }, 'secret-palsu');
    const res = await ctx.api('GET', '/api/users/me', { token: forged });
    assert.equal(res.status, 401);
  });

  test('token kedaluwarsa → 401', async () => {
    const expired = jwt.sign({ userId: alice.user.id, exp: Math.floor(Date.now() / 1000) - 60 }, 'e2e-test-secret');
    const res = await ctx.api('GET', '/api/users/me', { token: expired });
    assert.equal(res.status, 401);
  });

  test('Bob tidak bisa melihat detail skrining Alice (IDOR → 404)', async () => {
    const res = await ctx.api('GET', `/api/screenings/${aliceScreeningId}`, { token: bob.token });
    assert.equal(res.status, 404);
  });

  test('Bob tidak mendapat rekomendasi skrining Alice', async () => {
    const res = await ctx.api('GET', `/api/screenings/${aliceScreeningId}/recommendations`, { token: bob.token });
    assert.equal(res.status, 200);
    assert.deepEqual(res.body.data, []);
  });

  test('riwayat Bob tidak memuat data Alice', async () => {
    const res = await ctx.api('GET', '/api/screenings/history', { token: bob.token });
    assert.equal(res.status, 200);
    assert.deepEqual(res.body.data, []);
  });

  test('Bob tidak bisa mengganti email ke email Alice (409)', async () => {
    const res = await ctx.api('PUT', '/api/users/me', {
      token: bob.token,
      body: { name: 'Bob', email: 'alice@glucosafe.test' },
    });
    assert.equal(res.status, 409);
  });

  test('ID skrining tidak valid → 400', async () => {
    const res = await ctx.api('GET', '/api/screenings/abc', { token: alice.token });
    assert.equal(res.status, 400);
  });
});

describe('E2E-API-06 Foto profil', () => {
  test('upload PNG → photo_url tersimpan dan file bisa diakses', async () => {
    const res = await ctx.api('PUT', '/api/users/me/photo', {
      token: alice.token,
      form: photoForm(PNG_1PX, 'avatar.png', 'image/png'),
    });
    assert.equal(res.status, 200);
    const photoUrl = res.body.data.photo_url;
    assert.match(photoUrl, /^\/uploads\/avatars\/avatar-\d+-.+\.png$/);
    assert.ok(fs.existsSync(path.join(AVATAR_DIR, path.basename(photoUrl))));

    const served = await fetch(`${ctx.baseUrl}${photoUrl}`);
    assert.equal(served.status, 200);

    const me = await ctx.api('GET', '/api/users/me', { token: alice.token });
    assert.equal(me.body.data.photo_url, photoUrl);
  });

  test('upload ulang menghapus file foto lama', async () => {
    const before = (await ctx.api('GET', '/api/users/me', { token: alice.token })).body.data.photo_url;
    const res = await ctx.api('PUT', '/api/users/me/photo', {
      token: alice.token,
      form: photoForm(PNG_1PX, 'baru.png', 'image/png'),
    });
    assert.equal(res.status, 200);
    assert.ok(!fs.existsSync(path.join(AVATAR_DIR, path.basename(before))));
  });

  test('file > 2 MB ditolak (400)', async () => {
    const big = Buffer.alloc(2 * 1024 * 1024 + 1, 0);
    const res = await ctx.api('PUT', '/api/users/me/photo', {
      token: alice.token,
      form: photoForm(big, 'besar.png', 'image/png'),
    });
    assert.equal(res.status, 400);
    assert.match(res.body.message, /2MB/);
  });

  test('file non-gambar ditolak (400)', async () => {
    const res = await ctx.api('PUT', '/api/users/me/photo', {
      token: alice.token,
      form: photoForm(Buffer.from('bukan gambar'), 'catatan.txt', 'text/plain'),
    });
    assert.equal(res.status, 400);
    assert.match(res.body.message, /gambar/);
  });

  test('hapus foto → photo_url null dan file terhapus', async () => {
    const before = (await ctx.api('GET', '/api/users/me', { token: alice.token })).body.data.photo_url;
    const res = await ctx.api('DELETE', '/api/users/me/photo', { token: alice.token });
    assert.equal(res.status, 200);
    const me = await ctx.api('GET', '/api/users/me', { token: alice.token });
    assert.equal(me.body.data.photo_url, null);
    assert.ok(!fs.existsSync(path.join(AVATAR_DIR, path.basename(before))));
  });
});
