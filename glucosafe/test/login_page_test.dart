import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/features/auth/presentation/pages/login_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  Future<void> pumpLogin(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: LoginPage()));
  }

  testWidgets('menampilkan field login dan tombol aksi', (tester) async {
    await pumpLogin(tester);

    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Kata Sandi'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('Masuk'), findsOneWidget);
    expect(find.text('Lupa kata sandi?'), findsOneWidget);
  });

  testWidgets('menampilkan validasi untuk input kosong dan email salah', (
    tester,
  ) async {
    await pumpLogin(tester);

    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    expect(find.text('Periksa kembali email Anda'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, 'bukan-email');
    await tester.pump();
    expect(find.text('Format email tidak valid'), findsOneWidget);
  });

  testWidgets('tombol Masuk mengirim login lewat HTTP client mock', (
    tester,
  ) async {
    await pumpLogin(tester);
    http.Request? capturedRequest;
    final mockClient = MockClient((request) async {
      capturedRequest = request;
      return http.Response(
        jsonEncode({'success': false, 'message': 'Kredensial tidak cocok.'}),
        401,
      );
    });

    await http.runWithClient(() async {
      await tester.enterText(find.byType(TextField).first, 'qa@example.test');
      await tester.enterText(find.byType(TextField).last, 'WrongPassword1!');
      await tester.tap(find.text('Masuk'));
      await tester.pumpAndSettle();
    }, () => mockClient);

    expect(capturedRequest?.method, 'POST');
    expect(capturedRequest?.url.path, '/api/auth/login');
    expect(jsonDecode(capturedRequest!.body), {
      'email': 'qa@example.test',
      'password': 'WrongPassword1!',
    });
    expect(find.text('Kredensial tidak cocok.'), findsOneWidget);
  });
}
