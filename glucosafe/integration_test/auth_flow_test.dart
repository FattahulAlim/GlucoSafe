import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/core/services/storage_service.dart';
import 'package:integration_test/integration_test.dart';

import 'support/fake_backend.dart';
import 'support/test_app.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('Auth E2E UI Flow', () {
    testWidgets('E2E-UI-01: Register akun baru lalu Login hingga masuk Home', (
      tester,
    ) async {
      final backend = FakeBackend();
      const name = 'Budi Santoso';
      const email = 'budi.ui@glucosafe.test';
      const password = 'Password123!';

      await runE2EApp(tester, backend, () async {
        // Dari WelcomePage, buka halaman Daftar.
        expect(find.text('Selamat Datang di'), findsOneWidget);
        await scrollAndTap(tester, find.text('Daftar'));

        // Isi form pendaftaran.
        await tester.enterText(
          find.byKey(const Key('register_name_field')),
          name,
        );
        await tester.enterText(
          find.byKey(const Key('register_email_field')),
          email,
        );
        await tester.enterText(
          find.byKey(const Key('register_password_field')),
          password,
        );
        await tester.enterText(
          find.byKey(const Key('register_confirm_password_field')),
          password,
        );
        await scrollAndTap(
          tester,
          find.byKey(const Key('register_submit_button')),
        );

        // Register sukses kembali ke WelcomePage, lanjut klik Masuk.
        expect(find.text('Selamat Datang di'), findsOneWidget);
        await scrollAndTap(tester, find.text('Masuk'));

        // Login dengan akun yang baru didaftarkan.
        await submitLogin(tester, email: email, password: password);

        // Masuk ke HomePage dan menampilkan sapaan nama pengguna.
        expect(find.text('Halo, $name'), findsOneWidget);
        expect(find.text('Mulai Skrining Baru'), findsOneWidget);
      });
    });

    testWidgets(
      'E2E-UI-02: Login dengan password salah menampilkan pesan error dan tetap di Login',
      (tester) async {
        final backend = FakeBackend();
        backend.seedUser(
          name: 'Sari',
          email: 'sari@glucosafe.test',
          password: 'Password123!',
        );

        await runE2EApp(tester, backend, () async {
          await scrollAndTap(tester, find.text('Masuk'));
          await submitLogin(
            tester,
            email: 'sari@glucosafe.test',
            password: 'PasswordSalah!',
          );

          expect(find.text('Email atau password salah.'), findsOneWidget);
          expect(find.text('Masuk ke akun Anda'), findsOneWidget);
        });
      },
    );

    testWidgets(
      'E2E-UI-03: Validasi form kosong di Login dan Register mencegah submit',
      (tester) async {
        final backend = FakeBackend();

        await runE2EApp(tester, backend, () async {
          await scrollAndTap(tester, find.text('Masuk'));
          await scrollAndTap(
            tester,
            find.byKey(const Key('login_submit_button')),
          );
          expect(find.text('Periksa kembali email Anda'), findsOneWidget);
          expect(backend.requests, isEmpty);

          await scrollAndTap(tester, find.text('Daftar'));
          await scrollAndTap(
            tester,
            find.byKey(const Key('register_submit_button')),
          );
          expect(find.text('Nama lengkap wajib diisi'), findsOneWidget);
          expect(find.text('Email wajib diisi'), findsOneWidget);
          // Muncul di hintText dan errorText kolom kata sandi.
          expect(find.text('Minimal 8 karakter'), findsNWidgets(2));
          expect(backend.requests, isEmpty);
        });
      },
    );

    testWidgets('E2E-UI-04: Logout menghapus token dan kembali ke Login', (
      tester,
    ) async {
      final backend = FakeBackend();
      final userId = backend.seedUser(
        name: 'Andi',
        email: 'andi@glucosafe.test',
        password: 'Password123!',
      );
      final token = backend.issueToken(userId);

      await runE2EApp(
        tester,
        backend,
        () async {
          expect(find.text('Halo, Andi'), findsOneWidget);

          // Buka Profil dari HeadBar.
          await tester.tap(find.bySemanticsLabel('Buka profil pengguna'));
          await tester.pumpAndSettle();
          expect(find.text('Keluar dari Akun'), findsOneWidget);

          // Tekan Keluar dari Akun lalu konfirmasi di dialog.
          await scrollAndTap(tester, find.text('Keluar dari Akun'));
          expect(find.text('Keluar dari akun?'), findsOneWidget);
          await tester.tap(find.text('Keluar'));
          await tester.pumpAndSettle();

          expect(find.text('Masuk ke akun Anda'), findsOneWidget);
          expect(await StorageService().getToken(), isNull);
        },
        initialToken: token,
        initialUser: {
          'id': userId,
          'name': 'Andi',
          'email': 'andi@glucosafe.test',
        },
      );
    });
  });
}
