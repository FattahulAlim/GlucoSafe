import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/features/screening/domain/risk_level.dart';
import 'package:glucosafe/features/screening/domain/screening_form.dart';
import 'package:glucosafe/features/screening/domain/screening_options.dart';

import 'helpers/screening_helpers.dart';

void main() {
  group('ScreeningForm', () {
    test('langkah 1 butuh jenis kelamin, usia, dan BMI yang valid', () {
      const base = ScreeningForm(heightCm: 168, weightKg: 70);

      expect(base.isStep1Valid, isFalse);
      expect(base.copyWith(sex: 0).isStep1Valid, isFalse);
      expect(base.copyWith(sex: 0, age: 2).isStep1Valid, isTrue);
    });

    test('batas tinggi 100–220 cm dan berat 30–250 kg', () {
      final cases = [
        (100.0, 30.0, true),
        (220.0, 250.0, true),
        (99.9, 70.0, false),
        (220.1, 70.0, false),
        (168.0, 29.9, false),
        (168.0, 250.1, false),
      ];

      for (final c in cases) {
        final form = ScreeningForm(heightCm: c.$1, weightKg: c.$2);
        expect(form.bmi != null, c.$3, reason: '${c.$1} cm, ${c.$2} kg');
      }
    });

    test('BMI 168 cm dan 70 kg dibulatkan menjadi 24.8', () {
      const form = ScreeningForm(heightCm: 168, weightKg: 70);

      expect(form.bmi, closeTo(24.80, 0.01));
      expect(form.bmiRounded, 24.8);
    });

    test('BMI kosong jika tinggi atau berat belum diisi', () {
      expect(const ScreeningForm().bmi, isNull);
      expect(const ScreeningForm().bmiRounded, isNull);
      expect(const ScreeningForm(heightCm: 168).bmi, isNull);
    });

    test('kelengkapan langkah 2, 3, 4, dan keseluruhan', () {
      expect(completeForm.isStep2Valid, isTrue);
      expect(completeForm.copyWith(stroke: null).isStep2Valid, isFalse);
      expect(completeForm.isStep3Valid, isTrue);
      expect(completeForm.copyWith(veggies: null).isStep3Valid, isFalse);

      expect(completeForm.isStep4Valid, isFalse);
      expect(fullForm.isStep4Valid, isTrue);

      expect(completeForm.isComplete, isFalse);
      expect(fullForm.isComplete, isTrue);
    });

    test('toBackendJson sesuai skema backend', () {
      expect(fullForm.toBackendJson(), expectedBackendBody());
    });

    test('toBackendJson dan toJson melempar StateError jika belum lengkap', () {
      expect(() => completeForm.toBackendJson(), throwsStateError);
      expect(() => completeForm.toJson(), throwsStateError);
    });

    test('toJson untuk API ML: 15 fitur dengan urutan tetap', () {
      final json = fullForm.toJson();

      expect(json.keys.toList(), [
        'HighBP', 'HighChol', 'BMI', 'Smoker', 'Stroke', 'HeartDiseaseorAttack',
        'PhysActivity', 'Fruits', 'Veggies', 'GenHlth', 'MentHlth', 'PhysHlth',
        'DiffWalk', 'Sex', 'Age',
      ]);
      expect(json['BMI'], 24.8);
      expect(json['Sex'], 0);
      expect(json['Age'], 2);
    });

    test('copyWith: yang tidak diisi tetap, null eksplisit mengosongkan', () {
      final changed = fullForm.copyWith(sex: 1);
      expect(changed.sex, 1);
      expect(changed.age, 2);
      expect(changed.heightCm, 168);

      final cleared = fullForm.copyWith(age: null);
      expect(cleared.age, isNull);
      expect(cleared.sex, 0);
    });
  });

  group('fungsi bantu', () {
    test('parseLocalizedDouble menerima koma dan titik', () {
      expect(parseLocalizedDouble('70,5'), 70.5);
      expect(parseLocalizedDouble('70.5'), 70.5);
      expect(parseLocalizedDouble(' 168 '), 168);
      expect(parseLocalizedDouble(''), isNull);
      expect(parseLocalizedDouble('abc'), isNull);
      expect(parseLocalizedDouble('1,2,3'), isNull);
    });

    test('formatNumber menghilangkan desimal nol', () {
      expect(formatNumber(168.0), '168');
      expect(formatNumber(70.5), '70.5');
      expect(formatNumber(null), '');
    });

    test('kategori BMI mengikuti batas WHO', () {
      expect(bmiCategoryOf(18.4), BmiCategory.kurang);
      expect(bmiCategoryOf(18.5), BmiCategory.normal);
      expect(bmiCategoryOf(24.9), BmiCategory.normal);
      expect(bmiCategoryOf(25), BmiCategory.berlebih);
      expect(bmiCategoryOf(29.9), BmiCategory.berlebih);
      expect(bmiCategoryOf(30), BmiCategory.obesitas);
    });

    test('tingkat risiko: batas 30 dan 60 persen', () {
      expect(riskOf(0), Risk.rendah);
      expect(riskOf(29.9), Risk.rendah);
      expect(riskOf(30), Risk.sedang);
      expect(riskOf(59.9), Risk.sedang);
      expect(riskOf(60), Risk.tinggi);
      expect(riskOf(100), Risk.tinggi);
    });

    test('label tingkat risiko', () {
      expect(Risk.rendah.label, 'Risiko Rendah');
      expect(Risk.sedang.label, 'Risiko Sedang');
      expect(Risk.tinggi.label, 'Risiko Tinggi');
    });

    test('pilihan dropdown: 2 jenis kelamin dan 13 kategori usia berurutan', () {
      expect(sexOptions.map((o) => o.value).toSet(), {0, 1});
      expect(ageOptions.map((o) => o.value).toList(), [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13]);
    });
  });
}