import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/features/screening/domain/screening_state.dart';
import 'package:glucosafe/features/screening/presentation/pages/screening_step_4_page.dart';

void main() {
  setUp(resetScreeningForm);

  testWidgets('tombol Cek Risiko saya aktif untuk mulai skrining', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: ScreeningStep4Page()));

    expect(find.text('LANGKAH 4 DARI 4'), findsOneWidget);
    expect(find.text('100% Selesai'), findsOneWidget);

    final cekRisiko = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Cek Risiko Saya'),
    );
    expect(cekRisiko.onPressed, isNotNull);
  });

  testWidgets('pemilihan kondisi kesehatan umum dan sliders tersedia', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: ScreeningStep4Page()));

    expect(find.text('Kondisi kesehatan secara umum'), findsOneWidget);
    expect(
      find.text('Bagaimana Anda menilai kondisi kesehatan Anda saat ini?'),
      findsOneWidget,
    );

    expect(find.text('Hari kesehatan mental terganggu'), findsOneWidget);
    expect(find.text('Hari kesehatan fisik tidak fit'), findsOneWidget);
  });

  testWidgets(
    'tombol Cek Risiko menampilkan snackbar saat langkah belum lengkap',
    (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(const MaterialApp(home: ScreeningStep4Page()));

      await tester.tap(find.text('Baik'));
      await tester.pump();
      await tester.tap(find.widgetWithText(ElevatedButton, 'Cek Risiko Saya'));
      await tester.pump();

      expect(
        find.text(
          'Mohon lengkapi seluruh langkah skrining sebelum melanjutkan.',
        ),
        findsOneWidget,
      );
    },
  );

  testWidgets('tombol kembali ke langkah sebelumnya tersedia', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: ScreeningStep4Page()));

    expect(find.text('Kembali ke Langkah Sebelumnya'), findsOneWidget);
  });
}
