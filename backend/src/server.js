
require('dotenv').config();

const cron = require('node-cron');
const app = require('./app');
const { sendWeeklyReminders } = require('./services/notificationService');

const PORT = process.env.PORT || 3000;

app.listen(PORT, () => {
  console.log(`GlucoSafe API running at http://localhost:${PORT}`);

  // Jadwalkan pengecekan pengingat skrining setiap hari pukul 08:00 WIB
  cron.schedule(
    '0 8 * * *',
    () => {
      console.log('[Cron] Memeriksa pengingat skrining hari ke-7...');
      sendWeeklyReminders();
    },
    { timezone: 'Asia/Jakarta' }
  );

  console.log('[Cron] Pengingat hari ke-7 dijadwalkan setiap hari pukul 08:00 WIB');
});
