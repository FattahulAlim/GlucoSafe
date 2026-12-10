// E2E-API-07 Rate limit login. File terpisah karena limiter disimpan di memori
// proses, dan `node --test` menjalankan tiap file di proses sendiri.
const { test, before, after } = require('node:test');
const assert = require('node:assert/strict');
const { startTestServer } = require('./support/server');

let ctx;

before(async () => {
  ctx = await startTestServer();
  await ctx.api('POST', '/api/auth/register', {
    body: { name: 'Rate', email: 'rate@glucosafe.test', password: 'rahasia123' },
  });
});

after(async () => {
  await ctx.close();
});

test('E2E-API-07 percobaan login ke-11 dalam 15 menit → 429 + Retry-After', async () => {
  for (let i = 1; i <= 10; i += 1) {
    const res = await ctx.api('POST', '/api/auth/login', {
      body: { email: 'rate@glucosafe.test', password: `salah-${i}` },
    });
    assert.equal(res.status, 401, `percobaan ${i}`);
  }

  const blocked = await ctx.api('POST', '/api/auth/login', {
    body: { email: 'rate@glucosafe.test', password: 'rahasia123' },
  });
  assert.equal(blocked.status, 429);
  assert.ok(Number(blocked.headers.get('retry-after')) > 0);
});
