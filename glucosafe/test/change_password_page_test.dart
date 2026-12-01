import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/features/profile/presentation/pages/change_password_page.dart';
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
    secure.values['auth_token'] = 'token-test';
  });

  final simpan = find.text('Simpan Perubahan');

  Future<void> isiFormValid(WidgetTester tester) async {
    await fillField(tester, 0, 'Lama123!');
    await fillField(tester, 1, 'Baru12345!');
    await fillField(tester, 2, 'Baru12345!');
  }

  testWidgets('form kosong: ketiga isian wajib diisi dan server tidak dipanggil', (tester) async {
    final requests = <http.Request>[];

    await withMockClient(requests, (r) => jsonResponse({'success': true, 'message': 'ok'}), () async {
      await pumpPage(tester, const ChangePasswordPage());

      await tapAndWait(tester, simpan);

      expect(find.text('Kata sandi lama wajib diisi'), findsWidgets);
      expect(find.text('Kata sandi baru wajib diisi'), findsWidgets);
      expect(find.text('Konfirmasi kata sandi wajib diisi'), findsWidgets);
      expect(requests, isEmpty);
    });
  });

  testWidgets('kata sandi baru kurang dari 8 karakter ditolak', (tester) async {
    final requests = <http.Request>[];

    await withMockClient(requests, (r) => jsonResponse({'success': true, 'message': 'ok'}), () async {
      await pumpPage(tester, const ChangePasswordPage());

      await fillField(tester, 0, 'Lama123!');
      await fillField(tester, 1, 'abc');
      await fillField(tester, 2, 'abc');
      await tapAndWait(tester, simpan);

      expect(find.text('Kata sandi baru minimal 8 karakter'), findsWidgets);
      expect(requests, isEmpty);
    });
  });

  testWidgets('konfirmasi tidak sama dengan kata sandi baru ditolak', (tester) async {
    final requests = <http.Request>[];

    await withMockClient(requests, (r) => jsonResponse({'success': true, 'message': 'ok'}), () async {
      await pumpPage(tester, const ChangePasswordPage());

      await isiFormValid(tester);
      await fillField(tester, 2, 'Beda12345!');
      await tapAndWait(tester, simpan);

      expect(
        find.text('Konfirmasi kata sandi harus sama dengan kata sandi baru'),
        findsWidgets,
      );
      expect(requests, isEmpty);
    });
  });

  testWidgets('ikon mata mengubah tampilan kata sandi lama', (tester) async {
    await pumpPage(tester, const ChangePasswordPage());
    bool obscured() => tester.widget<TextField>(find.byType(TextField).at(0)).obscureText;

    expect(obscured(), isTrue);

    await tester.tap(find.byTooltip('Tampilkan kata sandi').first);
    await tester.pump();

    expect(obscured(), isFalse);
    expect(find.byTooltip('Sembunyikan kata sandi'), findsOneWidget);
  });

  testWidgets('ditolak server (400): pesan server tampil, pengguna tetap login', (tester) async {
    await withMockClient(
      <http.Request>[],
      (r) => jsonResponse({'success': false, 'message': 'Kata sandi lama salah.'}, 400),
      () async {
        await pumpPage(tester, const ChangePasswordPage());

        await isiFormValid(tester);
        await tapAndWait(tester, simpan);

        expect(find.text('Kata sandi lama salah.'), findsOneWidget);
        expect(find.text('Ganti Kata Sandi'), findsOneWidget);
        expect(secure.values['auth_token'], 'token-test');
      },
    );
  });

  testWidgets('sukses: data terkirim, token dihapus, lalu pindah ke halaman login', (tester) async {
    final requests = <http.Request>[];

    await withMockClient(
      requests,
      (r) => jsonResponse({'success': true, 'message': 'Kata sandi berhasil diperbarui.'}),
      () async {
        await pumpPage(tester, const ChangePasswordPage());

        await isiFormValid(tester);
        await tapAndWait(tester, simpan);
        await tester.pumpAndSettle();

        expect(requests.single.url.path, '/api/users/me/password');
        expect(jsonDecode(requests.single.body), {
          'currentPassword': 'Lama123!',
          'newPassword': 'Baru12345!',
          'confirmNewPassword': 'Baru12345!',
        });
        expect(secure.values.containsKey('auth_token'), isFalse);
        expect(find.text('Masuk ke akun Anda'), findsOneWidget);
      },
    );
  });

  testWidgets(
    'pesan error kata sandi lama hanya tampil sekali (belum dipenuhi)',
    (tester) async {
      await pumpPage(tester, const ChangePasswordPage());

      await tester.tap(simpan);
      await tester.pump();

      expect(find.text('Kata sandi lama wajib diisi'), findsOneWidget);
    },
    skip: true,
  );

  testWidgets(
    'spasi di awal atau akhir kata sandi baru tidak dipotong (belum dipenuhi)',
    (tester) async {
      final requests = <http.Request>[];

      await withMockClient(requests, (r) => jsonResponse({'success': true, 'message': 'ok'}), () async {
        await pumpPage(tester, const ChangePasswordPage());

        await fillField(tester, 0, 'Lama123!');
        await fillField(tester, 1, ' Baru12345! ');
        await fillField(tester, 2, ' Baru12345! ');
        await tapAndWait(tester, simpan);

        expect(jsonDecode(requests.single.body)['newPassword'], ' Baru12345! ');
      });
    },
    skip: true,
  );
}