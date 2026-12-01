
const express = require('express');
const router = express.Router();

const {
  register,
  login,
  forgotPassword,
  resetPassword,
  resetPasswordRedirect,
} = require('../controllers/authController');
const { createRateLimiter, loginLimiter } = require('../middleware/rateLimiter');

const forgotPasswordLimiter = createRateLimiter({
  windowMs: 15 * 60 * 1000,
  max: 5,
  message: 'Terlalu banyak permintaan reset kata sandi. Silakan coba lagi nanti.',
});

router.post('/register', register);
router.post('/login', loginLimiter, login);
router.post('/forgot-password', forgotPasswordLimiter, forgotPassword);
router.post('/reset-password', resetPassword);
router.get('/reset-password-redirect', resetPasswordRedirect);

module.exports = router;
