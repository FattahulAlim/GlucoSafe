const test = require('node:test');
const assert = require('node:assert/strict');
const { calculateBmi, generateRecommendations } = require('../src/services/screeningService');

test('screeningService.calculateBmi: menghitung BMI benar (170cm, 70kg)', () => {
  const bmi = calculateBmi(170, 70);
  assert.strictEqual(bmi, 24.2);
});

test('screeningService.calculateBmi: menghitung BMI benar (160cm, 60kg)', () => {
  const bmi = calculateBmi(160, 60);
  assert.strictEqual(bmi, 23.4);
});

test('screeningService.calculateBmi: hasil pembulatan satu desimal', () => {
  const bmi = calculateBmi(175, 80);
  assert.strictEqual(bmi, 26.1);
});

test('screeningService.generateRecommendations: risiko Tinggi menghasilkan rekomendasi konsultasi dokter', () => {
  const form = { phys_activity: 1, fruits: 1, veggies: 1, smoker: 0, high_bp: 0, high_chol: 0 };
  const recs = generateRecommendations(form, 'Tinggi', 25);
  assert.ok(recs.some((r) => r.category === 'Pemeriksaan' && r.title.includes('Segera Konsultasi ke Dokter')));
});

test('screeningService.generateRecommendations: risiko Sedang menghasilkan tes gula darah 1 bulan', () => {
  const form = { phys_activity: 1, fruits: 1, veggies: 1, smoker: 0, high_bp: 0, high_chol: 0 };
  const recs = generateRecommendations(form, 'Sedang', 25);
  assert.ok(recs.some((r) => r.category === 'Pemeriksaan' && r.title.includes('Tes Gula Darah')));
});

test('screeningService.generateRecommendations: risiko Rendah menghasilkan cek berkala', () => {
  const form = { phys_activity: 1, fruits: 1, veggies: 1, smoker: 0, high_bp: 0, high_chol: 0 };
  const recs = generateRecommendations(form, 'Rendah', 25);
  assert.ok(recs.some((r) => r.category === 'Pemeriksaan' && r.title.includes('Cek Gula Darah Berkala')));
});

test('screeningService.generateRecommendations: tidak aktif berolahraga menyarankan olahraga ringan', () => {
  const form = { phys_activity: 0, fruits: 1, veggies: 1, smoker: 0, high_bp: 0, high_chol: 0 };
  const recs = generateRecommendations(form, 'Rendah', 25);
  assert.ok(recs.some((r) => r.category === 'Aktivitas Fisik' && r.title.includes('Mulai Olahraga Ringan')));
});

test('screeningService.generateRecommendations: aktif berolahraga menyarankan pertahankan kebiasaan', () => {
  const form = { phys_activity: 1, fruits: 1, veggies: 1, smoker: 0, high_bp: 0, high_chol: 0 };
  const recs = generateRecommendations(form, 'Rendah', 25);
  assert.ok(recs.some((r) => r.category === 'Aktivitas Fisik' && r.title.includes('Pertahankan Kebiasaan Olahraga')));
});

test('screeningService.generateRecommendations: tidak konsumsi buah dan sayuran menyarankan perbanyak buah sayur', () => {
  const form = { phys_activity: 1, fruits: 0, veggies: 0, smoker: 0, high_bp: 0, high_chol: 0 };
  const recs = generateRecommendations(form, 'Rendah', 25);
  assert.ok(recs.some((r) => r.category === 'Nutrisi' && r.title.includes('Perbanyak Buah & Sayuran')));
});

test('screeningService.generateRecommendations: konsumsi buah dan sayur baik menyarankan pertahankan pola makan sehat', () => {
  const form = { phys_activity: 1, fruits: 1, veggies: 1, smoker: 0, high_bp: 0, high_chol: 0 };
  const recs = generateRecommendations(form, 'Rendah', 25);
  assert.ok(recs.some((r) => r.category === 'Nutrisi' && r.title.includes('Pertahankan Pola Makan Sehat')));
});

test('screeningService.generateRecommendations: merokok menyarankan berhenti merokok', () => {
  const form = { phys_activity: 1, fruits: 1, veggies: 1, smoker: 1, high_bp: 0, high_chol: 0 };
  const recs = generateRecommendations(form, 'Rendah', 25);
  assert.ok(recs.some((r) => r.category === 'Gaya Hidup' && r.title.includes('Berhenti Merokok')));
});

test('screeningService.generateRecommendations: tekanan darah tinggi menyarankan pantau tekanan darah', () => {
  const form = { phys_activity: 1, fruits: 1, veggies: 1, smoker: 0, high_bp: 1, high_chol: 0 };
  const recs = generateRecommendations(form, 'Rendah', 25);
  assert.ok(recs.some((r) => r.category === 'Kesehatan' && r.title.includes('Pantau Tekanan Darah Secara Berkala')));
});

test('screeningService.generateRecommendations: kolesterol tinggi menyarankan kendalikan kadar kolesterol', () => {
  const form = { phys_activity: 1, fruits: 1, veggies: 1, smoker: 0, high_bp: 0, high_chol: 1 };
  const recs = generateRecommendations(form, 'Rendah', 25);
  assert.ok(recs.some((r) => r.category === 'Kesehatan' && r.title.includes('Kendalikan Kadar Kolesterol')));
});

test('screeningService.generateRecommendations: BMI di atas 27.5 menyarankan konsultasi gizi', () => {
  const form = { phys_activity: 1, fruits: 1, veggies: 1, smoker: 0, high_bp: 0, high_chol: 0 };
  const recs = generateRecommendations(form, 'Rendah', 28);
  assert.ok(recs.some((r) => r.category === 'Nutrisi' && r.title.includes('Konsultasi Gizi untuk Berat Badan Ideal')));
});

test('screeningService.generateRecommendations: BMI di bawah 27.5 tidak menambahkan rekomendasi gizi', () => {
  const form = { phys_activity: 1, fruits: 1, veggies: 1, smoker: 0, high_bp: 0, high_chol: 0 };
  const recs = generateRecommendations(form, 'Rendah', 24);
  assert.ok(recs.every((r) => !r.title.includes('Konsultasi Gizi untuk Berat Badan Ideal')));
});