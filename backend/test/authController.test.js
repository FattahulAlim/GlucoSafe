const test = require('node:test');
const assert = require('node:assert/strict');
const bcrypt = require('bcrypt');
const jwt = require('jsonwebtoken');
const nodemailer = require('nodemailer');
const db = require('../src/config/database');
const {
  register,
  login,
  forgotPassword,
  resetPassword,
  resetPasswordRedirect,
} = require('../src/controllers/authController');

function createMockRes() {
  return {
    statusCode: 200,
    body: null,
    contentType: null,
    status(code) {
      this.statusCode = code;
      return this;
    },
    type(mime) {
      this.contentType = mime;
      return this;
    },
    send(payload) {
      this.body = payload;
      return this;
    },
    json(data) {
      this.body = data;
      return this;
    },
  };
}

const originalExecute = db.execute;
const originalJwtSecret = process.env.JWT_SECRET;
const originalEmailUser = process.env.EMAIL_USER;
const originalEmailPass = process.env.EMAIL_PASS;
const originalBrevoApiKey = process.env.BREVO_API_KEY;
const originalAppUrl = process.env.APP_URL;
const originalCreateTransport = nodemailer.createTransport;
const originalFetch = global.fetch;

test.beforeEach(() => {
  process.env.JWT_SECRET = 'test_secret_for_auth_123';
  process.env.EMAIL_USER = 'glucosafe@example.com';
  process.env.EMAIL_PASS = 'test_email_password';
  delete process.env.BREVO_API_KEY;
  process.env.APP_URL = 'glucosafe://reset-password';
});

test.afterEach(() => {
  db.execute = originalExecute;
  nodemailer.createTransport = originalCreateTransport;
  global.fetch = originalFetch;
  for (const [key, value] of Object.entries({
    JWT_SECRET: originalJwtSecret,
    EMAIL_USER: originalEmailUser,
    EMAIL_PASS: originalEmailPass,
    BREVO_API_KEY: originalBrevoApiKey,
    APP_URL: originalAppUrl,
  })) {
    if (value === undefined) delete process.env[key];
    else process.env[key] = value;
  }
});

test('authController.register: tolak input tidak valid (400)', async () => {
  const req = { body: { name: '', email: 'notanemail', password: '123' } };
  const res = createMockRes();

  await register(req, res);

  assert.equal(res.statusCode, 400);
  assert.equal(res.body.success, false);
});

test('authController.register: tolak jika email sudah terdaftar (409)', async () => {
  db.execute = async (sql) => {
    if (sql.includes('SELECT id FROM users')) {
      return [[{ id: 1 }]]; // email found
    }
    return [[]];
  };

  const req = {
    body: { name: 'User Test', email: 'exist@example.com', password: 'Password123!' },
  };
  const res = createMockRes();

  await register(req, res);

  assert.equal(res.statusCode, 409);
  assert.equal(res.body.message, 'Email sudah terdaftar.');
});

test('authController.register: berhasil registrasi akun baru (201)', async () => {
  db.execute = async (sql) => {
    if (sql.includes('SELECT id FROM users')) {
      return [[]]; // email not taken
    }
    if (sql.includes('INSERT INTO users')) {
      return [{ insertId: 99 }];
    }
    return [[]];
  };

  const req = {
    body: { name: 'User Baru', email: 'baru@example.com', password: 'Password123!' },
  };
  const res = createMockRes();

  await register(req, res);

  assert.equal(res.statusCode, 201);
  assert.equal(res.body.success, true);
  assert.equal(res.body.data.id, 99);
  assert.equal(res.body.data.email, 'baru@example.com');
});

test('authController.login: tolak input kosong (400)', async () => {
  const req = { body: { email: '', password: '' } };
  const res = createMockRes();

  await login(req, res);

  assert.equal(res.statusCode, 400);
  assert.equal(res.body.success, false);
});

test('authController.login: tolak jika email tidak terdaftar (401)', async () => {
  db.execute = async () => [[]]; // user not found

  const req = { body: { email: 'unknown@example.com', password: 'Password123!' } };
  const res = createMockRes();

  await login(req, res);

  assert.equal(res.statusCode, 401);
  assert.equal(res.body.message, 'Email atau password salah.');
});

test('authController.login: tolak jika password keliru (401)', async () => {
  const hashedPassword = await bcrypt.hash('CorrectPassword123!', 10);
  db.execute = async () => [[{ id: 1, name: 'User', email: 'test@example.com', password: hashedPassword }]];

  const req = { body: { email: 'test@example.com', password: 'WrongPassword!' } };
  const res = createMockRes();

  await login(req, res);

  assert.equal(res.statusCode, 401);
  assert.equal(res.body.message, 'Email atau password salah.');
});

test('authController.login: berhasil login dan kembalikan token jwt (200)', async () => {
  const plainPassword = 'CorrectPassword123!';
  const hashedPassword = await bcrypt.hash(plainPassword, 10);
  db.execute = async () => [[{ id: 42, name: 'Budi', email: 'budi@example.com', password: hashedPassword }]];

  const req = { body: { email: 'budi@example.com', password: plainPassword } };
  const res = createMockRes();

  await login(req, res);

  assert.equal(res.statusCode, 200);
  assert.equal(res.body.success, true);
  assert.equal(res.body.data.user.id, 42);
  assert.ok(typeof res.body.data.token === 'string');

  const decoded = jwt.verify(res.body.data.token, process.env.JWT_SECRET);
  assert.equal(decoded.userId, 42);
});

test('authController.forgotPassword: response tidak membocorkan keberadaan email', async () => {
  const oldPasswordHash = await bcrypt.hash('OldPassword123!', 10);
  let sendEmail;
  db.execute = async (sql) => {
    if (sql.includes('SELECT id, email, password FROM users')) {
      return [[{
        id: 42,
        email: 'budi@example.com',
        password: oldPasswordHash,
      }]];
    }
    return [[]];
  };
  nodemailer.createTransport = () => ({
    sendMail: async (message) => {
      sendEmail = message;
    },
  });

  const registeredResponse = createMockRes();
  await forgotPassword(
    { body: { email: 'Budi@Example.com' } },
    registeredResponse
  );

  db.execute = async () => [[]];
  const unknownResponse = createMockRes();
  await forgotPassword(
    { body: { email: 'unknown@example.com' } },
    unknownResponse
  );

  assert.equal(registeredResponse.statusCode, 200);
  assert.deepEqual(registeredResponse.body, unknownResponse.body);
  assert.equal(registeredResponse.body.message, 'Link reset sudah dikirim ke email');
  assert.equal(sendEmail.to, 'budi@example.com');

  const resetUrl = new URL(sendEmail.text.match(/glucosafe:\S+/)[0]);
  const decoded = jwt.verify(
    resetUrl.searchParams.get('token'),
    `${process.env.JWT_SECRET}${oldPasswordHash}`
  );
  assert.equal(resetUrl.searchParams.get('id'), '42');
  assert.equal(decoded.userId, 42);
  assert.ok(decoded.exp - decoded.iat <= 60 * 60);
});

test('authController.resetPassword: tolak kata sandi di bawah 8 karakter', async () => {
  const req = {
    body: { id: 42, token: 'token', newPassword: '1234567' },
  };
  const res = createMockRes();

  await resetPassword(req, res);

  assert.equal(res.statusCode, 400);
  assert.equal(res.body.success, false);
});

test('authController.resetPassword: simpan hash baru dan tolak pemakaian ulang token', async () => {
  const oldPasswordHash = await bcrypt.hash('OldPassword123!', 10);
  const token = jwt.sign(
    { userId: 42 },
    `${process.env.JWT_SECRET}${oldPasswordHash}`,
    { expiresIn: '1h' }
  );
  let storedPasswordHash = oldPasswordHash;
  db.execute = async (sql, params) => {
    if (sql.includes('SELECT id, password FROM users')) {
      return [[{ id: 42, password: storedPasswordHash }]];
    }
    if (sql.includes('UPDATE users SET password')) {
      storedPasswordHash = params[0];
      return [{ affectedRows: 1 }];
    }
    return [[]];
  };

  const req = {
    body: { id: 42, token, newPassword: 'NewPassword123!' },
  };
  const res = createMockRes();

  await resetPassword(req, res);

  assert.equal(res.statusCode, 200);
  assert.equal(res.body.success, true);
  assert.equal(await bcrypt.compare('NewPassword123!', storedPasswordHash), true);

  const reusedTokenRes = createMockRes();
  await resetPassword(req, reusedTokenRes);
  assert.equal(reusedTokenRes.statusCode, 400);
});

test('authController.forgotPassword: mendukung APP_URL bertipe https://', async () => {
  process.env.APP_URL = 'https://backend-glucosafe-production.up.railway.app/api/auth/reset-password-redirect';
  const oldPasswordHash = await bcrypt.hash('OldPassword123!', 10);
  let sentMessage = null;
  db.execute = async () => [[{ id: 7, email: 'budi@example.com', password: oldPasswordHash }]];
  nodemailer.createTransport = () => ({
    sendMail: async (message) => {
      sentMessage = message;
    },
  });

  const res = createMockRes();
  await forgotPassword({ body: { email: 'budi@example.com' } }, res);

  assert.equal(res.statusCode, 200);
  assert.ok(sentMessage);
  assert.match(
    sentMessage.html,
    /https:\/\/backend-glucosafe-production\.up\.railway\.app\/api\/auth\/reset-password-redirect\?id=7&amp;token=/
  );
});

test('authController.resetPasswordRedirect: kembalikan HTML redirect ke glucosafe://reset-password', () => {
  const invalidRes = createMockRes();
  resetPasswordRedirect({ query: { id: 'abc', token: '' } }, invalidRes);
  assert.equal(invalidRes.statusCode, 400);

  const validRes = createMockRes();
  resetPasswordRedirect({ query: { id: '42', token: 'tok_123' } }, validRes);
  assert.equal(validRes.statusCode, 200);
  assert.equal(validRes.contentType, 'html');
  assert.match(validRes.body, /glucosafe:\/\/reset-password\?id=42&amp;token=tok_123/);
});

test('authController.forgotPassword: kirim email lewat Brevo HTTP API saat BREVO_API_KEY disetel', async () => {
  process.env.BREVO_API_KEY = 'xkeysib-test-key';
  delete process.env.EMAIL_PASS;
  const oldPasswordHash = await bcrypt.hash('OldPassword123!', 10);
  let calledUrl = null;
  let calledOptions = null;

  db.execute = async () => [[{ id: 9, email: 'budi@example.com', password: oldPasswordHash }]];
  global.fetch = async (url, options) => {
    calledUrl = url;
    calledOptions = options;
    return new Response(JSON.stringify({ messageId: '<123@brevo>' }), { status: 201 });
  };

  const res = createMockRes();
  await forgotPassword({ body: { email: 'budi@example.com' } }, res);

  assert.equal(res.statusCode, 200);
  assert.equal(calledUrl, 'https://api.brevo.com/v3/smtp/email');
  assert.equal(calledOptions.headers['api-key'], 'xkeysib-test-key');
  const body = JSON.parse(calledOptions.body);
  assert.equal(body.sender.email, 'glucosafe@example.com');
  assert.equal(body.to[0].email, 'budi@example.com');
});
