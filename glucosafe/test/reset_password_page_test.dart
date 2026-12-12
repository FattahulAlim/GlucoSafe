import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/features/auth/presentation/pages/reset_password_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  Future<void> pumpResetPassword(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: ResetPasswordPage(userId: 42, token: 'reset-token'),
      ),
    );
  }

  testWidgets('menampilkan field kata sandi dan tombol simpan', (tester) async {
    await pumpResetPassword(tester);

    expect(find.text('Buat kata sandi baru'), findsOneWidget);
    expect(find.text('Kata sandi baru'), findsOneWidget);
    expect(find.text('Konfirmasi kata sandi'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.text('Simpan kata sandi baru'), findsOneWidget);
  });

  testWidgets('memvalidasi input kosong, password pendek, dan konfirmasi', (
    tester,
  ) async {
    await pumpResetPassword(tester);

    await tester.tap(find.text('Simpan kata sandi baru'));
    await tester.pumpAndSettle();
    expect(find.text('Kata sandi minimal 8 karakter.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(0), 'short');
    await tester.enterText(find.byType(TextFormField).at(1), 'different');
    await tester.tap(find.text('Simpan kata sandi baru'));
    await tester.pumpAndSettle();
    expect(find.text('Kata sandi minimal 8 karakter.'), findsOneWidget);
    expect(find.text('Konfirmasi kata sandi tidak cocok.'), findsOneWidget);
  });

  testWidgets('tombol simpan mengirim reset melalui HTTP client mock', (
    tester,
  ) async {
    await pumpResetPassword(tester);
    http.Request? capturedRequest;
    final mockClient = MockClient((request) async {
      capturedRequest = request;
      return http.Response(
        jsonEncode({
          'success': true,
          'message': 'Kata sandi berhasil direset.',
        }),
        200,
      );
    });

    await http.runWithClient(() async {
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'NewPassword123!',
      );
      await tester.enterText(
        find.byType(TextFormField).at(1),
        'NewPassword123!',
      );
      await tester.tap(find.text('Simpan kata sandi baru'));
      await tester.pumpAndSettle();
    }, () => mockClient);

    expect(capturedRequest?.method, 'POST');
    expect(capturedRequest?.url.path, '/api/auth/reset-password');
    expect(jsonDecode(capturedRequest!.body), {
      'id': 42,
      'token': 'reset-token',
      'newPassword': 'NewPassword123!',
    });
    expect(find.text('Kata sandi berhasil diubah.'), findsOneWidget);
  });
}
