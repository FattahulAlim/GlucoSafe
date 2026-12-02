import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/features/screening/domain/screening_form.dart';
import 'package:glucosafe/features/screening/domain/screening_state.dart';
import 'package:glucosafe/features/screening/presentation/pages/screening_step1_page.dart';
import 'package:glucosafe/features/screening/presentation/pages/screening_step2_page.dart';
import 'package:glucosafe/features/screening/presentation/pages/screening_step_3_page.dart';

import 'helpers/screening_helpers.dart';
import 'helpers/widget_host.dart';

const wide = 500.0;

final lanjut = find.widgetWithText(ElevatedButton, 'Lanjut');
final kembali = find.widgetWithText(ElevatedButton, 'Kembali');

bool lanjutAktif(WidgetTester tester) => tester.widget<ElevatedButton>(lanjut).onPressed != null;

String fieldText(WidgetTester tester, int index) =>
    tester.widget<TextField>(find.byType(TextField).at(index)).controller!.text;

const pertanyaanLangkah2 = [
  'Dokter pernah menyatakan tekanan darah tinggi',
  'Dokter pernah menyatakan kolesterol tinggi',
  'Pernah terkena stroke',
  'Penyakit jantung atau pernah serangan jantung',
  'Sangat kesulitan berjalan atau naik tangga',
];

const pertanyaanLangkah3 = [
  'Merokok minimal 100 batang seumur hidup?',
  'Aktif berolahraga dalam 30 hari terakhir?',
  'Konsumsi buah minimal 1x sehari?',
  'Konsumsi sayur minimal 1x sehari?',
];

void main() {
  setUp(resetScreeningForm);

  group('langkah 1: data diri', () {
    testWidgets('tampilan awal: Lanjut nonaktif sampai semua terisi', (tester) async {
      await pumpPage(tester, const ScreeningStep1Page(), width: wide);

      expect(find.text('LANGKAH 1 DARI 4'), findsOneWidget);
      expect(find.text('25% Selesai'), findsOneWidget);
      expect(find.text('Data Diri'), findsOneWidget);
      expect(find.text('Pilih jenis kelamin'), findsOneWidget);
      expect(find.text('Pilih rentang usia'), findsOneWidget);
      expect(lanjutAktif(tester), isFalse);
      expect(find.text('Lengkapi semua isian untuk melanjutkan.'), findsOneWidget);
    });

    testWidgets('semua terisi: Lanjut aktif, kartu BMI tampil, state tersimpan', (tester) async {
      await pumpPage(tester, const ScreeningStep1Page(), width: wide);

      await pickOption(tester, 'Pilih jenis kelamin', 'Perempuan');
      await pickOption(tester, 'Pilih rentang usia', '25–29 tahun');
      await fillBody(tester);

      expect(lanjutAktif(tester), isTrue);
      expect(find.text('BMI: 24.8 kg/m² • Normal'), findsOneWidget);
      expect(find.text('Lengkapi semua isian untuk melanjutkan.'), findsNothing);
      expect(screeningFormNotifier.value.sex, 0);
      expect(screeningFormNotifier.value.age, 2);
      expect(screeningFormNotifier.value.heightCm, 168);
      expect(screeningFormNotifier.value.weightKg, 70);
    });

    for (final c in [
      ('168', '70', 'BMI: 24.8 kg/m² • Normal'),
      ('180', '90', 'BMI: 27.8 kg/m² • Berlebih'),
      ('160', '90', 'BMI: 35.2 kg/m² • Obesitas'),
      ('180', '50', 'BMI: 15.4 kg/m² • Kurang'),
    ]) {
      testWidgets('kategori BMI untuk ${c.$1} cm dan ${c.$2} kg', (tester) async {
        await pumpPage(tester, const ScreeningStep1Page(), width: wide);

        await fillBody(tester, height: c.$1, weight: c.$2);

        expect(find.text(c.$3), findsOneWidget);
      });
    }

    testWidgets('di luar rentang: pesan error muncul setelah kolom ditinggalkan', (tester) async {
      await pumpPage(tester, const ScreeningStep1Page(), width: wide);

      await tester.tap(find.byType(TextField).at(0));
      await tester.enterText(find.byType(TextField).at(0), '50');
      await tester.pump();
      expect(find.text('Isi antara 100–220 cm'), findsNothing); // belum disentuh

      await tester.tap(find.byType(TextField).at(1));
      await tester.enterText(find.byType(TextField).at(1), '10');
      await tester.pump();
      expect(find.text('Isi antara 100–220 cm'), findsOneWidget);

      await tester.tap(find.text('Data Diri')); // melepas fokus
      await tester.pump();
      expect(find.text('Isi antara 30–250 kg'), findsOneWidget);
      expect(lanjutAktif(tester), isFalse);
    });

    testWidgets('kolom kosong setelah disentuh: "Wajib diisi"', (tester) async {
      await pumpPage(tester, const ScreeningStep1Page(), width: wide);

      await tester.tap(find.byType(TextField).at(0));
      await tester.pump();
      await tester.tap(find.byType(TextField).at(1));
      await tester.pump();
      expect(find.text('Wajib diisi'), findsOneWidget);

      await tester.tap(find.text('Data Diri'));
      await tester.pump();
      expect(find.text('Wajib diisi'), findsNWidgets(2));
    });

    testWidgets('koma desimal diterima dan huruf ditolak', (tester) async {
      await pumpPage(tester, const ScreeningStep1Page(), width: wide);

      await tester.enterText(find.byType(TextField).at(1), '70,5');
      await tester.pump();
      expect(screeningFormNotifier.value.weightKg, 70.5);

      await tester.enterText(find.byType(TextField).at(0), '17a0');
      await tester.pump();
      expect(fieldText(tester, 0), '170');
      expect(screeningFormNotifier.value.heightCm, 170);
    });

    testWidgets('jawaban sebelumnya terisi kembali dari state bersama', (tester) async {
      updateScreeningForm(
        (_) => const ScreeningForm(sex: 0, age: 2, heightCm: 168, weightKg: 70),
      );

      await pumpPage(tester, const ScreeningStep1Page(), width: wide);

      expect(fieldText(tester, 0), '168');
      expect(fieldText(tester, 1), '70');
      expect(find.text('Perempuan'), findsOneWidget);
      expect(find.text('25–29 tahun'), findsOneWidget);
      expect(find.text('BMI: 24.8 kg/m² • Normal'), findsOneWidget);
      expect(lanjutAktif(tester), isTrue);
    });

    testWidgets('Lanjut membuka langkah 2', (tester) async {
      updateScreeningForm(
        (_) => const ScreeningForm(sex: 0, age: 2, heightCm: 168, weightKg: 70),
      );
      await pumpPage(tester, const ScreeningStep1Page(), width: wide);

      await tapVisible(tester, lanjut);
      await tester.pumpAndSettle();

      expect(find.text('LANGKAH 2 DARI 4'), findsOneWidget);
    });

    testWidgets('onNext kustom dipanggil sebagai pengganti navigasi', (tester) async {
      var dipanggil = false;
      updateScreeningForm(
        (_) => const ScreeningForm(sex: 0, age: 2, heightCm: 168, weightKg: 70),
      );
      await pumpPage(tester, ScreeningStep1Page(onNext: () => dipanggil = true), width: wide);

      await tapVisible(tester, lanjut);
      await tester.pumpAndSettle();

      expect(dipanggil, isTrue);
      expect(find.text('LANGKAH 2 DARI 4'), findsNothing);
    });

    testWidgets('panah kembali menutup halaman', (tester) async {
      await pumpOnTopOfHome(tester, const ScreeningStep1Page(), width: wide);

      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();

      expect(find.text('LANGKAH 1 DARI 4'), findsNothing);
      expect(find.text('Beranda'), findsOneWidget);
    });
  });

  group('langkah 2: riwayat diagnosis', () {
    testWidgets('tampilan awal: lima pertanyaan, Lanjut nonaktif', (tester) async {
      await pumpPage(tester, const ScreeningStep2Page(), width: wide);

      expect(find.text('LANGKAH 2 DARI 4'), findsOneWidget);
      expect(find.text('50% Selesai'), findsOneWidget);
      expect(find.text('Riwayat Diagnosis'), findsOneWidget);
      for (final q in pertanyaanLangkah2) {
        expect(find.text(q), findsOneWidget);
      }
      expect(lanjutAktif(tester), isFalse);
      expect(find.text('Jawab semua pertanyaan untuk melanjutkan.'), findsOneWidget);
    });

    testWidgets('menjawab semua: Lanjut aktif dan nilai tersimpan', (tester) async {
      await pumpPage(tester, const ScreeningStep2Page(), width: wide);

      await answerAll(tester, ['Ya', 'Tidak', 'Ya', 'Tidak', 'Ya']);

      final form = screeningFormNotifier.value;
      expect(
        [form.highBp, form.highChol, form.stroke, form.heartDiseaseOrAttack, form.diffWalk],
        [1, 0, 1, 0, 1],
      );
      expect(lanjutAktif(tester), isTrue);
      expect(find.text('Jawab semua pertanyaan untuk melanjutkan.'), findsNothing);
    });

    testWidgets('jawaban bisa diubah dari Ya ke Tidak', (tester) async {
      await pumpPage(tester, const ScreeningStep2Page(), width: wide);

      await tapVisible(tester, find.text('Ya').at(0));
      expect(screeningFormNotifier.value.highBp, 1);

      await tapVisible(tester, find.text('Tidak').at(0));
      expect(screeningFormNotifier.value.highBp, 0);
    });

    testWidgets('baru empat dijawab: Lanjut tetap nonaktif', (tester) async {
      await pumpPage(tester, const ScreeningStep2Page(), width: wide);

      await answerAll(tester, ['Ya', 'Ya', 'Ya', 'Ya']);

      expect(lanjutAktif(tester), isFalse);
    });

    testWidgets('jawaban sebelumnya terbaca dari state bersama', (tester) async {
      updateScreeningForm((_) => completeForm);

      await pumpPage(tester, const ScreeningStep2Page(), width: wide);

      expect(lanjutAktif(tester), isTrue);
    });

    testWidgets('Lanjut membuka langkah 3', (tester) async {
      updateScreeningForm((_) => completeForm);
      await pumpPage(tester, const ScreeningStep2Page(), width: wide);

      await tapVisible(tester, lanjut);
      await tester.pumpAndSettle();

      expect(find.text('LANGKAH 3 DARI 4'), findsOneWidget);
    });

    testWidgets('tombol Kembali menutup halaman', (tester) async {
      await pumpOnTopOfHome(tester, const ScreeningStep2Page(), width: wide);

      await tapVisible(tester, kembali);
      await tester.pumpAndSettle();

      expect(find.text('LANGKAH 2 DARI 4'), findsNothing);
      expect(find.text('Beranda'), findsOneWidget);
    });
  });

  group('langkah 3: pola gaya hidup', () {
    testWidgets('tampilan awal: empat pertanyaan, Lanjut nonaktif', (tester) async {
      await pumpPage(tester, const ScreeningStep3Page(), width: wide);

      expect(find.text('LANGKAH 3 DARI 4'), findsOneWidget);
      expect(find.text('75% Selesai'), findsOneWidget);
      expect(find.text('Pola Gaya Hidup'), findsOneWidget);
      for (final q in pertanyaanLangkah3) {
        expect(find.text(q), findsOneWidget);
      }
      expect(lanjutAktif(tester), isFalse);
    });

    testWidgets('menjawab semua: Lanjut aktif dan nilai tersimpan', (tester) async {
      await pumpPage(tester, const ScreeningStep3Page(), width: wide);

      await answerAll(tester, ['Tidak', 'Ya', 'Ya', 'Tidak']);

      final form = screeningFormNotifier.value;
      expect([form.smoker, form.physActivity, form.fruits, form.veggies], [0, 1, 1, 0]);
      expect(lanjutAktif(tester), isTrue);
    });

    testWidgets('baru tiga dijawab: Lanjut tetap nonaktif', (tester) async {
      await pumpPage(tester, const ScreeningStep3Page(), width: wide);

      await answerAll(tester, ['Ya', 'Ya', 'Ya']);

      expect(lanjutAktif(tester), isFalse);
    });

    testWidgets('jawaban sebelumnya terbaca dari state bersama', (tester) async {
      updateScreeningForm((_) => completeForm);

      await pumpPage(tester, const ScreeningStep3Page(), width: wide);

      expect(lanjutAktif(tester), isTrue);
    });

    testWidgets('Lanjut membuka langkah 4', (tester) async {
      updateScreeningForm((_) => completeForm);
      await pumpPage(tester, const ScreeningStep3Page(), width: wide);

      await tapVisible(tester, lanjut);
      await tester.pumpAndSettle();

      expect(find.text('LANGKAH 4 DARI 4'), findsOneWidget);
    });

    testWidgets('tombol Kembali menutup halaman dan jawaban tetap tersimpan', (tester) async {
      await pumpOnTopOfHome(tester, const ScreeningStep3Page(), width: wide);

      await tapVisible(tester, find.text('Ya').at(0));
      await tapVisible(tester, kembali);
      await tester.pumpAndSettle();

      expect(find.text('LANGKAH 3 DARI 4'), findsNothing);
      expect(find.text('Beranda'), findsOneWidget);
      expect(screeningFormNotifier.value.smoker, 1);
    });
  });
}