import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/features/auth/presentation/pages/register_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  Future<void> pumpRegister(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: RegisterPage()));
  }

  testWidgets('menampilkan field registrasi dan tombol aksi', (tester) async {
    await pumpRegister(tester);

    expect(find.text('Nama Lengkap'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Kata Sandi'), findsOneWidget);
    expect(find.text('Ulangi Kata Sandi'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(4));
    expect(find.text('Daftar'), findsOneWidget);
  });

  testWidgets('menampilkan validasi untuk input kosong dan tidak cocok', (
    tester,
  ) async {
    await pumpRegister(tester);

    await tester.tap(find.text('Daftar'));
    await tester.pumpAndSettle();
    expect(find.text('Nama lengkap wajib diisi'), findsOneWidget);
    expect(find.text('Email wajib diisi'), findsOneWidget);
    expect(find.text('Minimal 8 karakter'), findsNWidgets(2));

    await tester.enterText(find.byType(TextField).at(0), 'QA User');
    await tester.enterText(find.byType(TextField).at(1), 'invalid-email');
    await tester.enterText(find.byType(TextField).at(2), 'short');
    await tester.enterText(find.byType(TextField).at(3), 'different');
    await tester.tap(find.text('Daftar'));
    await tester.pump();
    expect(find.text('Format email tidak valid'), findsOneWidget);
    expect(find.text('Minimal 8 karakter'), findsNWidgets(2));
    expect(find.text('Kata sandi tidak sama'), findsOneWidget);
  });

  testWidgets('tombol Daftar mengirim data lewat HTTP client mock', (
    tester,
  ) async {
    await pumpRegister(tester);
    http.Request? capturedRequest;
    final mockClient = MockClient((request) async {
      capturedRequest = request;
      return http.Response(
        jsonEncode({'success': false, 'message': 'Email sudah terdaftar.'}),
        409,
      );
    });

    await http.runWithClient(() async {
      await tester.enterText(find.byType(TextField).at(0), 'QA User');
      await tester.enterText(find.byType(TextField).at(1), 'qa@example.test');
      await tester.enterText(find.byType(TextField).at(2), 'Password123!');
      await tester.enterText(find.byType(TextField).at(3), 'Password123!');
      await tester.tap(find.text('Daftar'));
      await tester.pumpAndSettle();
    }, () => mockClient);

    expect(capturedRequest?.method, 'POST');
    expect(capturedRequest?.url.path, '/api/auth/register');
    expect(jsonDecode(capturedRequest!.body), {
      'name': 'QA User',
      'email': 'qa@example.test',
      'password': 'Password123!',
    });
    expect(find.text('Email sudah terdaftar'), findsOneWidget);
  });
}
