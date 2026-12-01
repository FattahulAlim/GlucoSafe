const express = require('express');
const cors = require('cors');
const multer = require('multer');
const path = require('path');
const userRoutes = require('./routes/userRoutes');
const screeningRoutes = require('./routes/screeningRoutes');
const authRoutes = require('./routes/authRoutes');

const app = express();

app.use(cors());
app.use(express.json());

app.use('/uploads', express.static(path.join(__dirname, '../uploads')));

app.get('/api/health', (req, res) => {
  res.json({
    success: true,
    message: 'GlucoSafe API is running',
  });
});

app.use('/api/auth', authRoutes);
app.use('/api/users', userRoutes);
app.use('/api/screenings', screeningRoutes);

app.use((err, req, res, next) => {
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
    console.error('Unhandled error:', err.message);
    return res.status(500).json({
      success: false,
      message: 'Terjadi kesalahan pada server.',
    });
  }

  return next();
});

module.exports = app;
