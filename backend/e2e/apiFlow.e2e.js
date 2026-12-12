// E2E API flow: Express asli + SQLite in-memory + stub ML.
// Jalankan: npm run test:e2e   (Node >= 22.5)
const { describe, test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { startTestServer, validScreening } = require('./support/server');

let ctx;

before(async () => {
  ctx = await startTestServer();
});

after(async () => {
  await ctx.close();
});

describe('E2E-API-01 Journey utama pengguna', () => {
  const user = { name: 'Budi Santoso', email: 'Budi.E2E@GlucoSafe.test', password: 'rahasia123' };
  const newPassword = 'rahasiaBaru456';
  let token;
  let screeningId;

  test('health check aktif', async () => {
    const res = await ctx.api('GET', '/api/health');
    assert.equal(res.status, 200);
    assert.equal(res.body.success, true);
  });

  test('register akun baru (201) dan email dinormalisasi', async () => {
    const res = await ctx.api('POST', '/api/auth/register', { body: user });
    assert.equal(res.status, 201);
    assert.equal(res.body.data.email, 'budi.e2e@glucosafe.test');
    assert.equal(ctx.db.count('users'), 1);
    const stored = ctx.db.sqlite.prepare('SELECT password FROM users').get();
    assert.notEqual(stored.password, user.password, 'password harus di-hash');
    assert.match(stored.password, /^\$2[aby]\$12\$/);
  });

  test('register email yang sama ditolak (409)', async () => {
    const res = await ctx.api('POST', '/api/auth/register', {
      body: { ...user, email: 'budi.e2e@glucosafe.test' },
    });
    assert.equal(res.status, 409);
    assert.equal(ctx.db.count('users'), 1);
  });

  test('login mengembalikan JWT dan data user', async () => {
    const res = await ctx.api('POST', '/api/auth/login', {
      body: { email: user.email, password: user.password },
    });
    assert.equal(res.status, 200);
    token = res.body.data.token;
    assert.equal(token.split('.').length, 3);
    assert.equal(res.body.data.user.name, user.name);
    assert.equal(res.body.data.user.password, undefined, 'hash tidak boleh bocor');
  });

  test('GET /users/me memakai token tersebut', async () => {
    const res = await ctx.api('GET', '/api/users/me', { token });
    assert.equal(res.status, 200);
    assert.equal(res.body.data.email, 'budi.e2e@glucosafe.test');
  });

  test('PUT /users/me memperbarui nama', async () => {
    const res = await ctx.api('PUT', '/api/users/me', {
      token,
      body: { name: 'Budi S.', email: 'budi.e2e@glucosafe.test' },
    });
    assert.equal(res.status, 200);
    assert.equal(res.body.data.name, 'Budi S.');
    const me = await ctx.api('GET', '/api/users/me', { token });
    assert.equal(me.body.data.name, 'Budi S.');
  });

  test('predict mengirim 15 fitur BRFSS ke ML tanpa menyimpan data', async () => {
    const callsBefore = ctx.ml.calls.length;
    const res = await ctx.api('POST', '/api/screenings/predict', { token, body: validScreening });
    assert.equal(res.status, 200);
    assert.equal(res.body.data.risk_label, 'Rendah');
    assert.equal(res.body.data.bmi, 22.5);
    assert.ok(res.body.data.recommendations.length > 0);
    assert.equal(ctx.db.count('screening_results'), 0, 'predict tidak boleh menyimpan');

    const sent = ctx.ml.calls[callsBefore].features;
    assert.deepEqual(Object.keys(sent).sort(), [
      'Age', 'BMI', 'DiffWalk', 'Fruits', 'GenHlth', 'HeartDiseaseorAttack', 'HighBP',
      'HighChol', 'MentHlth', 'PhysActivity', 'PhysHlth', 'Sex', 'Smoker', 'Stroke', 'Veggies',
    ]);
    assert.equal(sent.BMI, 22.5);
  });

  test('submit skrining menyimpan hasil + rekomendasi (201)', async () => {
    const res = await ctx.api('POST', '/api/screenings', { token, body: validScreening });
    assert.equal(res.status, 201);
    screeningId = res.body.data.id;
    assert.ok(screeningId > 0);
    assert.ok(res.body.data.created_at);
    assert.equal(ctx.db.count('screening_results', 'user_id = ?', [1]), 1);
    assert.equal(
      ctx.db.count('recommendations', 'result_id = ?', [screeningId]),
      res.body.data.recommendations.length,
    );
  });

  test('riwayat berisi skrining tadi, dengan pagination', async () => {
    const res = await ctx.api('GET', '/api/screenings/history?page=1&limit=10', { token });
    assert.equal(res.status, 200);
    assert.equal(res.body.data.length, 1);
    assert.equal(res.body.data[0].id, screeningId);
    assert.equal(res.body.data[0].risk_level, 'Rendah');
    assert.deepEqual(res.body.pagination, { page: 1, limit: 10, total: 1, hasMore: false });
  });

  test('detail skrining memuat semua jawaban', async () => {
    const res = await ctx.api('GET', `/api/screenings/${screeningId}`, { token });
    assert.equal(res.status, 200);
    for (const [key, value] of Object.entries(validScreening)) {
      assert.equal(Number(res.body.data[key]), value, `field ${key}`);
    }
  });

  test('rekomendasi skrining bisa diambil terpisah', async () => {
    const res = await ctx.api('GET', `/api/screenings/${screeningId}/recommendations`, { token });
    assert.equal(res.status, 200);
    const categories = new Set(res.body.data.map((r) => r.category));
    assert.ok(categories.has('Pemeriksaan'));
    assert.equal(res.body.data[0].title, 'Cek Gula Darah Berkala');
  });

  test('ganti password lalu login ulang', async () => {
    const wrong = await ctx.api('PATCH', '/api/users/me/password', {
      token,
      body: { currentPassword: 'salah123', newPassword, confirmNewPassword: newPassword },
    });
    assert.equal(wrong.status, 401);

    const res = await ctx.api('PATCH', '/api/users/me/password', {
      token,
      body: { currentPassword: user.password, newPassword, confirmNewPassword: newPassword },
    });
    assert.equal(res.status, 200);

    const oldLogin = await ctx.api('POST', '/api/auth/login', {
      body: { email: user.email, password: user.password },
    });
    assert.equal(oldLogin.status, 401);

    const newLogin = await ctx.api('POST', '/api/auth/login', {
      body: { email: user.email, password: newPassword },
    });
    assert.equal(newLogin.status, 200);
  });
});

describe('E2E-API-02 Kategori risiko & rekomendasi', () => {
  let token;

  before(async () => {
    ({ token } = await ctx.registerAndLogin({
      name: 'Sari', email: 'sari@glucosafe.test', password: 'rahasia123',
    }));
  });

  const cases = [
    { label: 'Rendah', input: {}, title: 'Cek Gula Darah Berkala' },
    { label: 'Sedang', input: { high_bp: 1 }, title: 'Tes Gula Darah dalam 1 Bulan' },
    {
      label: 'Tinggi',
      input: { high_bp: 1, high_chol: 1, weight_kg: 95 },
      title: 'Segera Konsultasi ke Dokter',
    },
  ];

  for (const c of cases) {
    test(`risiko ${c.label} tersimpan dengan rekomendasi "${c.title}"`, async () => {
      const res = await ctx.api('POST', '/api/screenings', {
        token,
        body: { ...validScreening, ...c.input },
      });
      assert.equal(res.status, 201);
      assert.equal(res.body.data.risk_label, c.label);
      const pemeriksaan = res.body.data.recommendations.find((r) => r.category === 'Pemeriksaan');
      assert.equal(pemeriksaan.title, c.title);
    });
  }

  test('riwayat terurut terbaru dulu dan pagination hasMore benar', async () => {
    const page1 = await ctx.api('GET', '/api/screenings/history?page=1&limit=2', { token });
    assert.equal(page1.status, 200);
    assert.deepEqual(page1.body.data.map((r) => r.risk_label), ['Tinggi', 'Sedang']);
    assert.equal(page1.body.pagination.total, 3);
    assert.equal(page1.body.pagination.hasMore, true);

    const page2 = await ctx.api('GET', '/api/screenings/history?page=2&limit=2', { token });
    assert.deepEqual(page2.body.data.map((r) => r.risk_label), ['Rendah']);
    assert.equal(page2.body.pagination.hasMore, false);
  });

  test('parameter pagination tidak valid ditolak (400)', async () => {
    const res = await ctx.api('GET', '/api/screenings/history?page=0&limit=500', { token });
    assert.equal(res.status, 400);
  });
});

describe('E2E-API-04 Validasi input skrining', () => {
  let token;

  before(async () => {
    ({ token } = await ctx.registerAndLogin({
      name: 'Validasi', email: 'validasi@glucosafe.test', password: 'rahasia123',
    }));
  });

  test('field tidak valid → 400 dengan detail errors, tidak ada data tersimpan', async () => {
    const before = ctx.db.count('screening_results');
    const res = await ctx.api('POST', '/api/screenings', {
      token,
      body: { ...validScreening, age: 14, high_bp: 2, gen_hlth: 9 },
    });
    assert.equal(res.status, 400);
    assert.ok(res.body.errors.age);
    assert.ok(res.body.errors.high_bp);
    assert.ok(res.body.errors.gen_hlth);
    assert.equal(ctx.db.count('screening_results'), before);
  });

  test('field tambahan tak dikenal ditolak (schema strict)', async () => {
    const res = await ctx.api('POST', '/api/screenings/predict', {
      token,
      body: { ...validScreening, user_id: 1 },
    });
    assert.equal(res.status, 400);
  });

  test('register dengan password < 8 karakter ditolak', async () => {
    const res = await ctx.api('POST', '/api/auth/register', {
      body: { name: 'X', email: 'pendek@glucosafe.test', password: '123' },
    });
    assert.equal(res.status, 400);
  });
});

describe('E2E-API-05 Layanan ML tidak tersedia', () => {
  let token;

  before(async () => {
    ({ token } = await ctx.registerAndLogin({
      name: 'Offline', email: 'offline@glucosafe.test', password: 'rahasia123',
    }));
  });

  after(() => ctx.ml.recover());

  test('ML 503 → submit 502, tidak ada baris tersimpan', async () => {
    ctx.ml.fail(503);
    const before = ctx.db.count('screening_results');
    const res = await ctx.api('POST', '/api/screenings', { token, body: validScreening });
    assert.equal(res.status, 502);
    assert.match(res.body.message, /tidak tersedia/);
    assert.equal(ctx.db.count('screening_results'), before);
  });

  test('ML pulih → submit kembali berhasil', async () => {
    ctx.ml.recover();
    const res = await ctx.api('POST', '/api/screenings', { token, body: validScreening });
    assert.equal(res.status, 201);
  });
});
