import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/features/auth/presentation/pages/login_page.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_secure_storage.dart';
import 'helpers/http_mock.dart';
import 'helpers/widget_host.dart';

void main() {
  late FakeSecureStorage secure;

  setUp(() {
    secure = FakeSecureStorage.install();
    SharedPreferences.setMockInitialValues({});
  });

  final masuk = find.widgetWithText(ElevatedButton, 'Masuk');

  testWidgets('menampilkan judul, kolom email, kata sandi, dan tombol Masuk', (tester) async {
    await pumpPage(tester, const LoginPage());

    expect(find.text('Masuk ke akun Anda'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
    expect(masuk, findsOneWidget);
  });

  testWidgets('ikon mata menampilkan dan menyembunyikan kata sandi', (tester) async {
    await pumpPage(tester, const LoginPage());
    bool obscured() => tester.widget<TextField>(find.byType(TextField).at(1)).obscureText;

    expect(obscured(), isTrue);

    await tester.tap(find.byTooltip('Tampilkan kata sandi'));
    await tester.pump();
    expect(obscured(), isFalse);

    await tester.tap(find.byTooltip('Tampilkan kata sandi'));
    await tester.pump();
    expect(obscured(), isTrue);
  });

  testWidgets('"Lupa kata sandi?" menampilkan pemberitahuan fitur belum dibuat', (tester) async {
    await pumpPage(tester, const LoginPage());

    await tester.tap(find.text('Lupa kata sandi?'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Halaman lupa kata sandi belum dibuat'), findsOneWidget);
  });

  testWidgets('email bukan @gmail.com: muncul pesan error dan login diblokir', (tester) async {
    final requests = <http.Request>[];

    await withMockClient(requests, (r) => jsonResponse({'success': true, 'message': 'ok'}), () async {
      await pumpPage(tester, const LoginPage());

      await fillField(tester, 0, 'siti@yahoo.com');
      await fillField(tester, 1, 'rahasia123');
      expect(find.text('Email harus berakhiran @gmail.com'), findsOneWidget);

      await tapAndWait(tester, masuk);

      expect(find.text('Periksa kembali email Anda'), findsOneWidget);
      expect(requests, isEmpty);
    });
  });

  testWidgets('kata sandi kosong: login diblokir tanpa memanggil server', (tester) async {
    final requests = <http.Request>[];

    await withMockClient(requests, (r) => jsonResponse({'success': true, 'message': 'ok'}), () async {
      await pumpPage(tester, const LoginPage());

      await fillField(tester, 0, 'siti@gmail.com');
      await tapAndWait(tester, masuk);

      expect(find.text('Kata sandi wajib diisi'), findsOneWidget);
      expect(requests, isEmpty);
    });
  });

  testWidgets('login gagal (401): pesan server tampil dan tetap di halaman login', (tester) async {
    final requests = <http.Request>[];

    await withMockClient(
      requests,
      (r) => jsonResponse({'success': false, 'message': 'Email atau kata sandi salah.'}, 401),
      () async {
        await pumpPage(tester, const LoginPage());

        await fillField(tester, 0, 'siti@gmail.com');
        await fillField(tester, 1, 'rahasia123');
        await tapAndWait(tester, masuk);

        expect(requests.single.url.path, '/api/auth/login');
        expect(find.text('Email atau kata sandi salah.'), findsOneWidget);
        expect(find.text('Masuk ke akun Anda'), findsOneWidget);
        expect(secure.values, isEmpty);
      },
    );
  });

  testWidgets('tautan "Daftar" membuka halaman pendaftaran', (tester) async {
    await pumpPage(tester, const LoginPage());

    await tester.tap(find.text('Daftar'));
    await tester.pumpAndSettle();

    expect(find.text('Ulangi Kata Sandi'), findsOneWidget);
  });

  testWidgets(
    'login sukses membuka halaman beranda (belum dipenuhi: NotificationService butuh Firebase)',
    (tester) async {},
    skip: true,
  );
}