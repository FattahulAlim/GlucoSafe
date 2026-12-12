import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/features/auth/presentation/pages/forgot_password_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  Future<void> pumpForgotPassword(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: ForgotPasswordPage()));
  }

  testWidgets('menampilkan field email dan tombol kirim tautan', (
    tester,
  ) async {
    await pumpForgotPassword(tester);

    expect(find.text('Lupa kata sandi'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(find.byType(TextFormField), findsOneWidget);
    expect(find.text('Kirim link reset'), findsOneWidget);
  });

  testWidgets('memvalidasi email kosong dan format yang salah', (tester) async {
    await pumpForgotPassword(tester);

    await tester.tap(find.text('Kirim link reset'));
    await tester.pumpAndSettle();
    expect(find.text('Email wajib diisi.'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), 'bukan-email');
    await tester.tap(find.text('Kirim link reset'));
    await tester.pumpAndSettle();
    expect(find.text('Masukkan alamat email yang valid.'), findsOneWidget);
  });

  testWidgets('tombol kirim memanggil layanan melalui HTTP client mock', (
    tester,
  ) async {
    await pumpForgotPassword(tester);
    http.Request? capturedRequest;
    final mockClient = MockClient((request) async {
      capturedRequest = request;
      return http.Response(
        jsonEncode({'success': true, 'message': 'Link reset sudah dikirim.'}),
        200,
      );
    });

    await http.runWithClient(() async {
      await tester.enterText(find.byType(TextFormField), 'qa@example.test');
      await tester.tap(find.text('Kirim link reset'));
      await tester.pumpAndSettle();
    }, () => mockClient);

    expect(capturedRequest?.method, 'POST');
    expect(capturedRequest?.url.path, '/api/auth/forgot-password');
    expect(jsonDecode(capturedRequest!.body), {'email': 'qa@example.test'});
    expect(find.text('Link reset sudah dikirim.'), findsOneWidget);
  });
}
