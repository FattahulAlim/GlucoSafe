const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const jwt = require('jsonwebtoken');
const app = require('../src/app');

async function withAppServer(fn) {
    const server = http.createServer(app);
    await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
    const { port } = server.address();
    try {
        await fn(`http://127.0.0.1:${port}`);
    } finally {
        await new Promise((resolve) => server.close(resolve));
    }
}

test('GET /api/health mengembalikan 200 OK dan JSON sukses', async () => {
    await withAppServer(async (baseUrl) => {
        const res = await fetch(`${baseUrl}/api/health`);
        const body = await res.json();

        assert.equal(res.status, 200);
        assert.match(res.headers.get('content-type') || '', /application\/json/);
        assert.equal(body.success, true);
        assert.equal(body.message, 'GlucoSafe API is running');
    });
});

test('GET /api/users/me tanpa Authorization mengembalikan 401', async () => {
    await withAppServer(async (baseUrl) => {
        const res = await fetch(`${baseUrl}/api/users/me`);
        const body = await res.json();

        assert.equal(res.status, 401);
        assert.equal(body.success, false);
        assert.equal(body.message, 'Token autentikasi diperlukan.');
    });
});

test('GET /api/screenings/history dengan token tidak valid mengembalikan 401', async () => {
    process.env.JWT_SECRET = process.env.JWT_SECRET || 'integration-test-secret';

    await withAppServer(async (baseUrl) => {
        const res = await fetch(`${baseUrl}/api/screenings/history`, {
            headers: { Authorization: 'Bearer token.palsu.invalid' },
        });
        const body = await res.json();

        assert.equal(res.status, 401);
        assert.equal(body.success, false);
        assert.equal(body.message, 'Token tidak valid atau sudah kedaluwarsa.');
    });
});

test('PUT /api/users/me/photo menolak file non-gambar dengan status 400 dari app error handler', async () => {
    process.env.JWT_SECRET = process.env.JWT_SECRET || 'integration-test-secret';
    const validToken = jwt.sign({ userId: 1 }, process.env.JWT_SECRET, {
        expiresIn: '5m',
    });

    await withAppServer(async (baseUrl) => {
        const form = new FormData();
        form.append(
            'photo',
            new Blob(['plain text'], { type: 'text/plain' }),
            'catatan.txt'
        );

        const res = await fetch(`${baseUrl}/api/users/me/photo`, {
            method: 'PUT',
            headers: { Authorization: `Bearer ${validToken}` },
            body: form,
        });
        const body = await res.json();

        assert.equal(res.status, 400);
        assert.equal(body.success, false);
        assert.equal(body.message, 'Hanya file gambar yang diizinkan');
    });
});