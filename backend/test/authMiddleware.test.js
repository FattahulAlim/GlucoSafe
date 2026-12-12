const test = require('node:test');
const assert = require('node:assert/strict');
const jwt = require('jsonwebtoken');
const authMiddleware = require('../src/middleware/authMiddleware');

function createMockRes() {
  return {
    statusCode: 200,
    body: null,
    status(code) {
      this.statusCode = code;
      return this;
    },
    json(data) {
      this.body = data;
      return this;
    },
  };
}

const originalJwtSecret = process.env.JWT_SECRET;

test.beforeEach(() => {
  process.env.JWT_SECRET = 'test_secret_for_auth_123';
});

test.after(() => {
  if (originalJwtSecret === undefined) delete process.env.JWT_SECRET;
  else process.env.JWT_SECRET = originalJwtSecret;
});

test('authMiddleware: token valid mengisi req.user dan memanggil next', () => {
  const token = jwt.sign({ userId: 42 }, process.env.JWT_SECRET);
  const req = { headers: { authorization: `Bearer ${token}` } };
  const res = createMockRes();
  let nextCalled = false;

  authMiddleware(req, res, () => {
    nextCalled = true;
  });

  assert.equal(nextCalled, true);
  assert.deepEqual(req.user, { id: 42 });
  assert.equal(res.statusCode, 200);
  assert.equal(res.body, null);
});

test('authMiddleware: header Authorization hilang menghasilkan 401', () => {
  const req = { headers: {} };
  const res = createMockRes();
  let nextCalled = false;

  authMiddleware(req, res, () => {
    nextCalled = true;
  });

  assert.equal(nextCalled, false);
  assert.equal(res.statusCode, 401);
  assert.deepEqual(res.body, {
    success: false,
    message: 'Token autentikasi diperlukan.',
  });
});

test('authMiddleware: format header Authorization salah menghasilkan 401', () => {
  const req = { headers: { authorization: 'Basic token' } };
  const res = createMockRes();
  let nextCalled = false;

  authMiddleware(req, res, () => {
    nextCalled = true;
  });

  assert.equal(nextCalled, false);
  assert.equal(res.statusCode, 401);
  assert.equal(res.body.success, false);
});

test('authMiddleware: token salah menghasilkan 401', () => {
  const req = { headers: { authorization: 'Bearer abc.def.ghi' } };
  const res = createMockRes();
  let nextCalled = false;

  authMiddleware(req, res, () => {
    nextCalled = true;
  });

  assert.equal(nextCalled, false);
  assert.equal(res.statusCode, 401);
  assert.deepEqual(res.body, {
    success: false,
    message: 'Token tidak valid atau sudah kedaluwarsa.',
  });
});

test('authMiddleware: token expired menghasilkan 401', () => {
  const token = jwt.sign(
    { userId: 42 },
    process.env.JWT_SECRET,
    { expiresIn: -1 }
  );
  const req = { headers: { authorization: `Bearer ${token}` } };
  const res = createMockRes();
  let nextCalled = false;

  authMiddleware(req, res, () => {
    nextCalled = true;
  });

  assert.equal(nextCalled, false);
  assert.equal(res.statusCode, 401);
  assert.deepEqual(res.body, {
    success: false,
    message: 'Token tidak valid atau sudah kedaluwarsa.',
  });
});
