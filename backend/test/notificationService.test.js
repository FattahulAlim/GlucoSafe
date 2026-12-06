const test = require('node:test');
const assert = require('node:assert/strict');
const Module = require('module');
const path = require('path');

const firebaseMock = {
  firebaseInitialized: true,
  getMessaging: () => ({
    sendEach: async (messages) => ({
      successCount: messages.length,
      failureCount: 0,
      responses: messages.map(() => ({ error: null })),
    }),
  }),
};

const firebaseResolvedPath = require.resolve('../src/config/firebase');
const firebaseModule = new Module(firebaseResolvedPath, null);
firebaseModule.filename = firebaseResolvedPath;
firebaseModule.paths = Module._nodeModulePaths(path.dirname(firebaseResolvedPath));
firebaseModule.loaded = true;
firebaseModule.exports = firebaseMock;
Module._cache[firebaseResolvedPath] = firebaseModule;

const { sendWeeklyReminders } = require('../src/services/notificationService');
const db = require('../src/config/database');

const originalExecute = db.execute;
const originalQuery = db.query;

test.beforeEach(() => {
  db.execute = originalExecute;
  db.query = originalQuery;
});

test.afterEach(() => {
  db.execute = originalExecute;
  db.query = originalQuery;
});

test('notificationService: skip pengiriman jika Firebase belum dikonfigurasi', async () => {
  db.execute = async () => [[], []];

  const result = await sendWeeklyReminders();
  assert.deepStrictEqual(result, { sent: 0, failed: 0 });
});

test('notificationService: mengembalikan hasil ketika tidak ada user yang perlu diingatkan', async () => {
  db.execute = async () => [[], []];

  const result = await sendWeeklyReminders();
  assert.deepStrictEqual(result, { sent: 0, failed: 0 });
});

test('notificationService: mengirim pengingat ke user aktif', async () => {
  const users = [
    { id: 1, name: 'User A', fcm_token: 'token-a' },
    { id: 2, name: 'User B', fcm_token: 'token-b' },
  ];

  db.execute = async () => [users, []];

  const result = await sendWeeklyReminders();
  assert.deepStrictEqual(result, { sent: 2, failed: 0 });
});

test('notificationService: error handling saat pengiriman gagal', async () => {
  db.execute = async () => {
    throw new Error('DB connection failed');
  };

  const result = await sendWeeklyReminders();
  assert.deepStrictEqual(result, { sent: 0, failed: 0, error: 'DB connection failed' });
});
