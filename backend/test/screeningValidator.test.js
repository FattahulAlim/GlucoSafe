const test = require('node:test');
const assert = require('node:assert/strict');
const { screeningSchema } = require('../src/validators/screeningValidator');

function makeValidData() {
  return {
    sex: 1,
    age: 5,
    height_cm: 170,
    weight_kg: 70,
    high_bp: 0,
    high_chol: 0,
    stroke: 0,
    heart_disease: 0,
    diff_walk: 0,
    smoker: 0,
    phys_activity: 1,
    fruits: 1,
    veggies: 1,
    gen_hlth: 2,
    ment_hlth: 0,
    phys_hlth: 0,
  };
}

test('screeningValidator: data valid diterima (safeParse sukses)', () => {
  const valid = makeValidData();
  const result = screeningSchema.safeParse(valid);
  assert.strictEqual(result.success, true);
});

test('screeningValidator: sex out of range (0-1) ditolak', () => {
  const invalid = { ...makeValidData(), sex: 99 };
  const result = screeningSchema.safeParse(invalid);
  assert.strictEqual(result.success, false);
  assert.ok(result.error.flatten().fieldErrors.sex);
});

test('screeningValidator: age di bawah 1 ditolak', () => {
  const invalid = { ...makeValidData(), age: 0 };
  const result = screeningSchema.safeParse(invalid);
  assert.strictEqual(result.success, false);
  assert.ok(result.error.flatten().fieldErrors.age);
});

test('screeningValidator: age di atas 13 ditolak', () => {
  const invalid = { ...makeValidData(), age: 14 };
  const result = screeningSchema.safeParse(invalid);
  assert.strictEqual(result.success, false);
  assert.ok(result.error.flatten().fieldErrors.age);
});

test('screeningValidator: height_cm di bawah 50 ditolak', () => {
  const invalid = { ...makeValidData(), height_cm: 40 };
  const result = screeningSchema.safeParse(invalid);
  assert.strictEqual(result.success, false);
  assert.ok(result.error.flatten().fieldErrors.height_cm);
});

test('screeningValidator: height_cm di atas 250 ditolak', () => {
  const invalid = { ...makeValidData(), height_cm: 300 };
  const result = screeningSchema.safeParse(invalid);
  assert.strictEqual(result.success, false);
  assert.ok(result.error.flatten().fieldErrors.height_cm);
});

test('screeningValidator: weight_kg di bawah 10 ditolak', () => {
  const invalid = { ...makeValidData(), weight_kg: 5 };
  const result = screeningSchema.safeParse(invalid);
  assert.strictEqual(result.success, false);
  assert.ok(result.error.flatten().fieldErrors.weight_kg);
});

test('screeningValidator: weight_kg di atas 400 ditolak', () => {
  const invalid = { ...makeValidData(), weight_kg: 500 };
  const result = screeningSchema.safeParse(invalid);
  assert.strictEqual(result.success, false);
  assert.ok(result.error.flatten().fieldErrors.weight_kg);
});

test('screeningValidator: gen_hlth di bawah 1 ditolak', () => {
  const invalid = { ...makeValidData(), gen_hlth: 0 };
  const result = screeningSchema.safeParse(invalid);
  assert.strictEqual(result.success, false);
  assert.ok(result.error.flatten().fieldErrors.gen_hlth);
});

test('screeningValidator: gen_hlth di atas 5 ditolak', () => {
  const invalid = { ...makeValidData(), gen_hlth: 6 };
  const result = screeningSchema.safeParse(invalid);
  assert.strictEqual(result.success, false);
  assert.ok(result.error.flatten().fieldErrors.gen_hlth);
});

test('screeningValidator: ment_hlth di bawah 0 ditolak', () => {
  const invalid = { ...makeValidData(), ment_hlth: -1 };
  const result = screeningSchema.safeParse(invalid);
  assert.strictEqual(result.success, false);
  assert.ok(result.error.flatten().fieldErrors.ment_hlth);
});

test('screeningValidator: ment_hlth di atas 30 ditolak', () => {
  const invalid = { ...makeValidData(), ment_hlth: 31 };
  const result = screeningSchema.safeParse(invalid);
  assert.strictEqual(result.success, false);
  assert.ok(result.error.flatten().fieldErrors.ment_hlth);
});

test('screeningValidator: phys_hlth di bawah 0 ditolak', () => {
  const invalid = { ...makeValidData(), phys_hlth: -1 };
  const result = screeningSchema.safeParse(invalid);
  assert.strictEqual(result.success, false);
  assert.ok(result.error.flatten().fieldErrors.phys_hlth);
});

test('screeningValidator: phys_hlth di atas 30 ditolak', () => {
  const invalid = { ...makeValidData(), phys_hlth: 31 };
  const result = screeningSchema.safeParse(invalid);
  assert.strictEqual(result.success, false);
  assert.ok(result.error.flatten().fieldErrors.phys_hlth);
});

test('screeningValidator: risk_percent di atas 100 ditolak', () => {
  const invalid = { ...makeValidData(), risk_percent: 101 };
  const result = screeningSchema.safeParse(invalid);
  assert.strictEqual(result.success, false);
  assert.ok(result.error.flatten().fieldErrors.risk_percent);
});

test('screeningValidator: risk_label nilai invalid ditolak', () => {
  const invalid = { ...makeValidData(), risk_label: 'Sangat Tinggi' };
  const result = screeningSchema.safeParse(invalid);
  assert.strictEqual(result.success, false);
  assert.ok(result.error.flatten().fieldErrors.risk_label);
});

test('screeningValidator: data dengan field tambahan ditolak (strict mode)', () => {
  const valid = { ...makeValidData(), extraField: 'should be rejected' };
  const result = screeningSchema.safeParse(valid);
  assert.strictEqual(result.success, false);
});

test('screeningValidator: data hilang sex gagal validasi', () => {
  const invalid = { age: 5, height_cm: 170, weight_kg: 70 };
  const result = screeningSchema.safeParse(invalid);
  assert.strictEqual(result.success, false);
});

test('screeningValidator: data hilang age gagal validasi', () => {
  const invalid = { sex: 1, height_cm: 170, weight_kg: 70 };
  const result = screeningSchema.safeParse(invalid);
  assert.strictEqual(result.success, false);
});

test('screeningValidator: data hilang height_cm gagal validasi', () => {
  const invalid = { sex: 1, age: 5, weight_kg: 70 };
  const result = screeningSchema.safeParse(invalid);
  assert.strictEqual(result.success, false);
});