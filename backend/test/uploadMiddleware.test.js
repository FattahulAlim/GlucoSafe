const test = require('node:test');
const assert = require('node:assert/strict');
const http = require('node:http');
const fs = require('node:fs/promises');
const express = require('express');
const multer = require('multer');
const upload = require('../src/middleware/uploadMiddleware');

function createUploadTestApp() {
    const app = express();

    app.put(
        '/test-upload',
        (req, _res, next) => {
            req.user = { id: 999 };
            next();
        },
        upload.single('photo'),
        (req, res) => {
            res.status(200).json({
                success: true,
                filename: req.file ? req.file.filename : null,
                path: req.file ? req.file.path : null,
            });
        }
    );

    app.use((err, _req, res, next) => {
        if (err instanceof multer.MulterError) {
            const message =
                err.code === 'LIMIT_FILE_SIZE'
                    ? 'Ukuran file maksimal 2MB.'
                    : `Gagal mengunggah file: ${err.message}`;
            return res.status(400).json({ success: false, message });
        }

        if (err && err.message === 'Hanya file gambar yang diizinkan') {
            return res.status(400).json({ success: false, message: err.message });
        }

        if (err) {
            return res.status(500).json({ success: false, message: err.message });
        }

        return next();
    });

    return app;
}

async function withServer(fn) {
    const app = createUploadTestApp();
    const server = http.createServer(app);
    await new Promise((resolve) => server.listen(0, '127.0.0.1', resolve));
    const { port } = server.address();
    try {
        await fn(`http://127.0.0.1:${port}`);
    } finally {
        await new Promise((resolve) => server.close(resolve));
    }
}

test('uploadMiddleware: menerima file gambar valid (png) dan menamai dengan prefix avatar-<userId>', async () => {
    let savedFilePath = null;

    try {
        await withServer(async (baseUrl) => {
            const form = new FormData();
            const fakePng = new Blob([new Uint8Array([137, 80, 78, 71])], {
                type: 'image/png',
            });
            form.append('photo', fakePng, 'avatar.png');

            const res = await fetch(`${baseUrl}/test-upload`, {
                method: 'PUT',
                body: form,
            });
            const body = await res.json();

            assert.equal(res.status, 200);
            assert.equal(body.success, true);
            assert.match(body.filename, /^avatar-999-\d+-\d+\.png$/);
            savedFilePath = body.path;
        });
    } finally {
        if (savedFilePath) {
            await fs.unlink(savedFilePath).catch(() => { });
        }
    }
});

test('uploadMiddleware: menolak file non-gambar (.pdf) dengan status 400', async () => {
    await withServer(async (baseUrl) => {
        const form = new FormData();
        const fakePdf = new Blob(['%PDF-1.4'], { type: 'application/pdf' });
        form.append('photo', fakePdf, 'dokumen.pdf');

        const res = await fetch(`${baseUrl}/test-upload`, {
            method: 'PUT',
            body: form,
        });
        const body = await res.json();

        assert.equal(res.status, 400);
        assert.equal(body.success, false);
        assert.equal(body.message, 'Hanya file gambar yang diizinkan');
    });
});

test('uploadMiddleware: menolak file melebihi batas 2MB dengan status 400', async () => {
    await withServer(async (baseUrl) => {
        const form = new FormData();
        const oversizedBuffer = new Uint8Array(2 * 1024 * 1024 + 1);
        const oversizedImg = new Blob([oversizedBuffer], { type: 'image/jpeg' });
        form.append('photo', oversizedImg, 'besar.jpg');

        const res = await fetch(`${baseUrl}/test-upload`, {
            method: 'PUT',
            body: form,
        });
        const body = await res.json();

        assert.equal(res.status, 400);
        assert.equal(body.success, false);
        assert.equal(body.message, 'Ukuran file maksimal 2MB.');
    });
});