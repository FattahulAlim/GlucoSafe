import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/features/screening/domain/screening_state.dart';
import 'package:glucosafe/features/screening/presentation/pages/screening_step_3_page.dart';

void main() {
  setUp(resetScreeningForm);

  testWidgets('tombol Lanjut nonaktif sebelum semua pertanyaan dijawab', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: ScreeningStep3Page()));

    final lanjut = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Lanjut'),
    );
    expect(lanjut.onPressed, isNull);
  });

  testWidgets('Lanjut aktif setelah keempat pertanyaan gaya hidup dijawab', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: ScreeningStep3Page()));

    expect(
      find.text('Merokok minimal 100 batang seumur hidup?'),
      findsOneWidget,
    );
    expect(
      find.text('Aktif berolahraga dalam 30 hari terakhir?'),
      findsOneWidget,
    );
    expect(find.text('Konsumsi buah minimal 1x sehari?'), findsOneWidget);
    expect(find.text('Konsumsi sayur minimal 1x sehari?'), findsOneWidget);

    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('Ya').at(i));
      await tester.pump();
    }

    final lanjut = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Lanjut'),
    );
    expect(lanjut.onPressed, isNotNull);

    final form = screeningFormNotifier.value;
    expect(
      [form.smoker, form.physActivity, form.fruits, form.veggies],
      [1, 1, 1, 1],
    );
  });

  testWidgets('tombol Kembali menutup halaman tanpa error', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: const ScreeningStep3Page(),
        onGenerateRoute: (settings) =>
            MaterialPageRoute(builder: (_) => const ScreeningStep3Page()),
      ),
    );

    final kembali = tester.widget<ElevatedButton>(
      find.widgetWithText(ElevatedButton, 'Kembali'),
    );
    expect(kembali.onPressed, isNotNull);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Kembali'));
    await tester.pumpAndSettle();
  });
}
