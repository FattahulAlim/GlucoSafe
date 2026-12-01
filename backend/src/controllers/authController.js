
const bcrypt = require('bcrypt');
const jwt = require('jsonwebtoken');
const nodemailer = require('nodemailer');
const db = require('../config/database');

async function register(req, res) {
  try {
    const { name, email, password } = req.body;

    if (
      typeof name !== 'string' ||
      !name.trim() ||
      typeof email !== 'string' ||
      !email.trim() ||
      typeof password !== 'string' ||
      password.length < 8
    ) {
      return res.status(400).json({
        success: false,
        message: 'Nama, email, dan password minimal 8 karakter wajib diisi dengan benar.',
      });
    }

    const normalizedEmail = email.trim().toLowerCase();

    const [existing] = await db.execute(
      'SELECT id FROM users WHERE email = ? LIMIT 1',
      [normalizedEmail]
    );

    if (existing.length > 0) {
      return res.status(409).json({
        success: false,
        message: 'Email sudah terdaftar.',
      });
    }

    const passwordHash = await bcrypt.hash(password, 12);

    const [result] = await db.execute(
      'INSERT INTO users (name, email, password) VALUES (?, ?, ?)',
      [name.trim(), normalizedEmail, passwordHash]
    );

    return res.status(201).json({
      success: true,
      message: 'Registrasi berhasil.',
      data: {
        id: result.insertId,
        name: name.trim(),
        email: normalizedEmail,
      },
    });
  } catch (error) {
    console.error('Register error:', error.message);

    return res.status(500).json({
      success: false,
      message: 'Terjadi kesalahan pada server.',
    });
  }
}

async function login(req, res) {
  try {
    const { email, password } = req.body;

    if (
      typeof email !== 'string' ||
      typeof password !== 'string' ||
      !email.trim() ||
      !password
    ) {
      return res.status(400).json({
        success: false,
        message: 'Email dan password wajib diisi.',
      });
    }

    const [users] = await db.execute(
      'SELECT id, name, email, password, photo_url FROM users WHERE email = ? LIMIT 1',
      [email.trim().toLowerCase()]
    );

    if (users.length === 0) {
      return res.status(401).json({
        success: false,
        message: 'Email atau password salah.',
      });
    }

    const user = users[0];
    const passwordValid = await bcrypt.compare(password, user.password);

    if (!passwordValid) {
      return res.status(401).json({
        success: false,
        message: 'Email atau password salah.',
      });
    }

    if (!process.env.JWT_SECRET) {
      throw new Error('JWT_SECRET belum dikonfigurasi.');
    }

    const token = jwt.sign(
      { userId: user.id },
      process.env.JWT_SECRET,
      { expiresIn: '7d' }
    );

    return res.json({
      success: true,
      message: 'Login berhasil.',
      data: {
        token,
        user: {
          id: user.id,
          name: user.name,
          email: user.email,
          photo_url: user.photo_url ?? null,
        },
      },
    });
  } catch (error) {
    console.error('Login error:', error.message);

    return res.status(500).json({
      success: false,
      message: 'Terjadi kesalahan pada server.',
    });
  }
}

async function sendResetPasswordEmail({ to, subject, text, html }) {
  if (process.env.BREVO_API_KEY) {
    const response = await fetch('https://api.brevo.com/v3/smtp/email', {
      method: 'POST',
      headers: {
        'api-key': process.env.BREVO_API_KEY,
        'Content-Type': 'application/json',
        Accept: 'application/json',
      },
      body: JSON.stringify({
        sender: { name: 'GlucoSafe', email: process.env.EMAIL_USER },
        to: [{ email: to }],
        subject,
        textContent: text,
        htmlContent: html,
      }),
      signal: AbortSignal.timeout(10000),
    });

    if (!response.ok) {
      const errorBody = await response.text().catch(() => '');
      throw new Error(`Brevo API error (${response.status}): ${errorBody}`);
    }
    return;
  }

  const transporter = nodemailer.createTransport({
    service: 'gmail',
    auth: {
      user: process.env.EMAIL_USER,
      pass: process.env.EMAIL_PASS,
    },
    connectionTimeout: 10000,
    greetingTimeout: 10000,
    socketTimeout: 15000,
  });

  await transporter.sendMail({
    from: process.env.EMAIL_USER,
    to,
    subject,
    text,
    html,
  });
}

async function forgotPassword(req, res) {
  try {
    const { email } = req.body || {};

    if (typeof email !== 'string' || !email.trim()) {
      return res.status(400).json({
        success: false,
        message: 'Email wajib diisi.',
      });
    }

    if (!process.env.JWT_SECRET) {
      throw new Error('JWT_SECRET belum dikonfigurasi.');
    }
    const hasEmailProvider = Boolean(process.env.BREVO_API_KEY || process.env.EMAIL_PASS);
    if (!process.env.EMAIL_USER || !hasEmailProvider || !process.env.APP_URL) {
      throw new Error('EMAIL_USER, BREVO_API_KEY/EMAIL_PASS, dan APP_URL harus dikonfigurasi.');
    }
    const resetUrlTemplate = new URL(process.env.APP_URL);
    const isCustomDeepLink =
      resetUrlTemplate.protocol === 'glucosafe:' &&
      resetUrlTemplate.host === 'reset-password';
    const isHttpsUrl = resetUrlTemplate.protocol === 'https:';
    if (!isCustomDeepLink && !isHttpsUrl) {
      throw new Error('APP_URL harus berupa glucosafe://reset-password atau URL https://.');
    }

    const [users] = await db.execute(
      'SELECT id, email, password FROM users WHERE email = ? LIMIT 1',
      [email.trim().toLowerCase()]
    );

    if (users.length > 0) {
      const user = users[0];
      const token = jwt.sign(
        { userId: user.id },
        `${process.env.JWT_SECRET}${user.password}`,
        { expiresIn: '1h' }
      );
      const resetUrl = new URL(resetUrlTemplate.toString());
      resetUrl.searchParams.set('id', String(user.id));
      resetUrl.searchParams.set('token', token);
      const htmlResetUrl = resetUrl.toString().replaceAll('&', '&amp;');

      await sendResetPasswordEmail({
        to: user.email,
        subject: 'Reset kata sandi GlucoSafe',
        text: `Buka tautan berikut untuk mengatur ulang kata sandi Anda. Tautan berlaku selama 1 jam: ${resetUrl}`,
        html: `<p>Gunakan tautan berikut untuk mengatur ulang kata sandi Anda. Tautan berlaku selama 1 jam.</p><p><a href="${htmlResetUrl}">Reset kata sandi</a></p>`,
      });
    }

    return res.json({
      success: true,
      message: 'Link reset sudah dikirim ke email',
    });
  } catch (error) {
    console.error('Forgot password error:', error.message);

    return res.status(500).json({
      success: false,
      message: 'Tidak dapat memproses permintaan reset kata sandi.',
    });
  }
}

async function resetPassword(req, res) {
  try {
    const { id, token, newPassword } = req.body || {};
    const userId = Number(id);

    if (
      !Number.isSafeInteger(userId) ||
      userId <= 0 ||
      typeof token !== 'string' ||
      !token ||
      typeof newPassword !== 'string' ||
      newPassword.length < 8
    ) {
      return res.status(400).json({
        success: false,
        message: 'ID, token, dan kata sandi baru minimal 8 karakter wajib diisi.',
      });
    }

    if (!process.env.JWT_SECRET) {
      throw new Error('JWT_SECRET belum dikonfigurasi.');
    }

    const [users] = await db.execute(
      'SELECT id, password FROM users WHERE id = ? LIMIT 1',
      [userId]
    );

    if (users.length === 0) {
      return res.status(400).json({
        success: false,
        message: 'Token reset tidak valid atau sudah kedaluwarsa.',
      });
    }

    const user = users[0];
    let decoded;

    try {
      decoded = jwt.verify(token, `${process.env.JWT_SECRET}${user.password}`);
    } catch {
      return res.status(400).json({
        success: false,
        message: 'Token reset tidak valid atau sudah kedaluwarsa.',
      });
    }

    if (decoded.userId !== user.id) {
      return res.status(400).json({
        success: false,
        message: 'Token reset tidak valid atau sudah kedaluwarsa.',
      });
    }

    const passwordHash = await bcrypt.hash(newPassword, 12);
    const [result] = await db.execute(
      'UPDATE users SET password = ? WHERE id = ? AND password = ?',
      [passwordHash, userId, user.password]
    );

    if (result.affectedRows !== 1) {
      return res.status(400).json({
        success: false,
        message: 'Token reset tidak valid atau sudah kedaluwarsa.',
      });
    }

    return res.json({
      success: true,
      message: 'Kata sandi berhasil direset.',
    });
  } catch (error) {
    console.error('Reset password error:', error.message);

    return res.status(500).json({
      success: false,
      message: 'Terjadi kesalahan pada server.',
    });
  }
}

function escapeHtml(value) {
  return String(value)
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');
}

function resetPasswordRedirect(req, res) {
  const userId = Number(req.query?.id);
  const token = req.query?.token;

  if (
    !Number.isSafeInteger(userId) ||
    userId <= 0 ||
    typeof token !== 'string' ||
    !token.trim()
  ) {
    return res
      .status(400)
      .type('html')
      .send(
        '<!doctype html><html><body style="font-family:sans-serif;padding:24px;"><h2>Tautan tidak valid</h2><p>Parameter id atau token reset kata sandi tidak valid.</p></body></html>'
      );
  }

  const deepLink = new URL('glucosafe://reset-password');
  deepLink.searchParams.set('id', String(userId));
  deepLink.searchParams.set('token', token.trim());
  const deepLinkStr = deepLink.toString();
  const safeHtmlUrl = escapeHtml(deepLinkStr);
  const safeJsUrl = JSON.stringify(deepLinkStr);

  return res
    .status(200)
    .type('html')
    .send(
      `<!doctype html><html><head><meta charset="utf-8"><meta http-equiv="refresh" content="0;url=${safeHtmlUrl}"><title>Reset Kata Sandi GlucoSafe</title></head><body style="font-family:sans-serif;padding:24px;text-align:center;"><h2>Membuka aplikasi GlucoSafe...</h2><p>Jika aplikasi tidak terbuka otomatis, ketuk tombol di bawah ini:</p><p><a href="${safeHtmlUrl}" style="display:inline-block;padding:12px 20px;background:#0d9488;color:#fff;text-decoration:none;border-radius:8px;">Buka GlucoSafe</a></p><script>window.location.href = ${safeJsUrl};</script></body></html>`
    );
}

module.exports = {
  register,
  login,
  forgotPassword,
  resetPassword,
  resetPasswordRedirect,
};
