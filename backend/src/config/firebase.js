const { initializeApp, getApps, cert } = require('firebase-admin/app');
const { getMessaging } = require('firebase-admin/messaging');
const fs = require('fs');
const path = require('path');

const serviceAccountPath = path.join(__dirname, '../../firebase-service-account.json');

let firebaseInitialized = false;

function loadServiceAccount() {
  const envValue = process.env.FIREBASE_SERVICE_ACCOUNT_JSON;
  if (typeof envValue === 'string' && envValue.trim()) {
    const trimmed = envValue.trim();
    const rawJson = trimmed.startsWith('{')
      ? trimmed
      : Buffer.from(trimmed, 'base64').toString('utf8');
    return JSON.parse(rawJson);
  }

  if (fs.existsSync(serviceAccountPath)) {
    return require(serviceAccountPath);
  }

  return null;
}

try {
  const serviceAccount = loadServiceAccount();
  if (serviceAccount) {
    if (!getApps().length) {
      initializeApp({
        credential: cert(serviceAccount),
      });
    }
    firebaseInitialized = true;
  } else {
    console.warn(
      '[FCM] Konfigurasi Firebase (FIREBASE_SERVICE_ACCOUNT_JSON atau firebase-service-account.json) tidak ditemukan. Notifikasi push dinonaktifkan.'
    );
  }
} catch (error) {
  console.warn(`[FCM] Gagal memuat kredensial Firebase: ${error.message}`);
}

module.exports = { getMessaging, firebaseInitialized };
