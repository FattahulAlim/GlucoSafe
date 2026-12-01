import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/features/auth/presentation/pages/register_page.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_secure_storage.dart';
import 'helpers/http_mock.dart';
import 'helpers/widget_host.dart';

void main() {
  setUp(() {
    FakeSecureStorage.install();
    SharedPreferences.setMockInitialValues({});
  });

  final daftar = find.widgetWithText(ElevatedButton, 'Daftar');

  // Urutan kolom: 0 nama, 1 email, 2 kata sandi, 3 ulangi kata sandi.
  Future<void> isiFormValid(WidgetTester tester) async {
    await fillField(tester, 0, 'Siti');
    await fillField(tester, 1, 'siti@gmail.com');
    await fillField(tester, 2, 'rahasia123');
    await fillField(tester, 3, 'rahasia123');
  }

  testWidgets('form kosong: nama dan email wajib diisi, server tidak dipanggil', (tester) async {
    final requests = <http.Request>[];

    await withMockClient(requests, (r) => jsonResponse({'success': true, 'message': 'ok'}), () async {
      await pumpPage(tester, const RegisterPage());

      await tapAndWait(tester, daftar);

      expect(find.text('Nama lengkap wajib diisi'), findsOneWidget);
      expect(find.text('Email wajib diisi'), findsOneWidget);
      expect(requests, isEmpty);
    });
  });

  testWidgets('email bukan @gmail.com ditolak', (tester) async {
    final requests = <http.Request>[];

    await withMockClient(requests, (r) => jsonResponse({'success': true, 'message': 'ok'}), () async {
      await pumpPage(tester, const RegisterPage());

      await isiFormValid(tester);
      await fillField(tester, 1, 'siti@yahoo.com');
      await tapAndWait(tester, daftar);

      expect(find.text('Email harus berakhiran @gmail.com'), findsOneWidget);
      expect(requests, isEmpty);
    });
  });

  testWidgets('kata sandi kurang dari 8 karakter ditolak', (tester) async {
    final requests = <http.Request>[];

    await withMockClient(requests, (r) => jsonResponse({'success': true, 'message': 'ok'}), () async {
      await pumpPage(tester, const RegisterPage());

      await isiFormValid(tester);
      await fillField(tester, 2, 'abc');
      await fillField(tester, 3, 'abc');
      await tapAndWait(tester, daftar);

      final passwordField = tester.widget<TextField>(find.byType(TextField).at(2));
      expect(passwordField.decoration!.errorText, 'Minimal 8 karakter');
      expect(requests, isEmpty);
    });
  });

  testWidgets('ulangi kata sandi berbeda ditolak', (tester) async {
    final requests = <http.Request>[];

    await withMockClient(requests, (r) => jsonResponse({'success': true, 'message': 'ok'}), () async {
      await pumpPage(tester, const RegisterPage());

      await isiFormValid(tester);
      await fillField(tester, 3, 'beda12345');
      await tapAndWait(tester, daftar);

      expect(find.text('Kata sandi tidak sama'), findsOneWidget);
      expect(requests, isEmpty);
    });
  });

  testWidgets('sukses: data terkirim, pemberitahuan tampil, kembali ke halaman sebelumnya', (tester) async {
    final requests = <http.Request>[];

    await withMockClient(
      requests,
      (r) => jsonResponse({'success': true, 'message': 'Registrasi berhasil.'}, 201),
      () async {
        await pumpOnTopOfHome(tester, const RegisterPage());

        await isiFormValid(tester);
        await tapAndWait(tester, daftar);
        await tester.pumpAndSettle();

        expect(requests.single.url.path, '/api/auth/register');
        expect(jsonDecode(requests.single.body), {
          'name': 'Siti',
          'email': 'siti@gmail.com',
          'password': 'rahasia123',
        });
        expect(find.text('Pendaftaran berhasil! Silakan login.'), findsOneWidget);
        expect(find.text('Ulangi Kata Sandi'), findsNothing);
        expect(find.text('Beranda'), findsOneWidget);
      },
    );
  });

  testWidgets('email sudah terdaftar (409): pesan muncul di kolom email', (tester) async {
    await withMockClient(
      <http.Request>[],
      (r) => jsonResponse({'success': false, 'message': 'Email sudah terdaftar.'}, 409),
      () async {
        await pumpPage(tester, const RegisterPage());

        await isiFormValid(tester);
        await tapAndWait(tester, daftar);

        expect(find.text('Email sudah terdaftar'), findsOneWidget);
        expect(find.text('Ulangi Kata Sandi'), findsOneWidget);
      },
    );
  });

  testWidgets('galat server lain: pesan server tampil sebagai snackbar', (tester) async {
    await withMockClient(
      <http.Request>[],
      (r) => jsonResponse({'success': false, 'message': 'Terjadi kesalahan pada server.'}, 500),
      () async {
        await pumpPage(tester, const RegisterPage());

        await isiFormValid(tester);
        await tapAndWait(tester, daftar);

        expect(find.text('Terjadi kesalahan pada server.'), findsOneWidget);
      },
    );
  });

  testWidgets('tautan "Masuk" kembali ke halaman sebelumnya', (tester) async {
    await pumpOnTopOfHome(tester, const RegisterPage());

    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();

    expect(find.text('Beranda'), findsOneWidget);
  });
}