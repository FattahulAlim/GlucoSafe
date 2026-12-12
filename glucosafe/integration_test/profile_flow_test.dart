import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/fake_backend.dart';
import 'support/test_app.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('Profile E2E UI Flow', () {
    testWidgets(
      'E2E-UI-09: Edit nama di Profil memperbarui tampilan Profil dan Home',
      (tester) async {
        final backend = FakeBackend();
        final userId = backend.seedUser(
          name: 'Citra Lama',
          email: 'citra@glucosafe.test',
          password: 'Password123!',
        );

        await runE2EApp(
          tester,
          backend,
          () async {
            expect(find.text('Halo, Citra Lama'), findsOneWidget);

            // Buka Profil -> Edit Profil.
            await tester.tap(find.bySemanticsLabel('Buka profil pengguna'));
            await tester.pumpAndSettle();
            await scrollAndTap(tester, find.text('Edit Profil'));

            // Ubah nama lalu simpan.
            await tester.enterText(
              find.byKey(const Key('edit_profile_name_field')),
              'Citra Baru',
            );
            await scrollAndTap(
              tester,
              find.byKey(const Key('edit_profile_save_button')),
            );

            // Nama baru tampil di halaman Profil.
            expect(find.text('Citra Baru'), findsOneWidget);

            // Kembali ke HomePage dan pastikan nama ikut terbarui.
            await tester.tap(find.byTooltip('Kembali'));
            await tester.pumpAndSettle();
            expect(find.text('Halo, Citra Baru'), findsOneWidget);
          },
          initialToken: backend.issueToken(userId),
          initialUser: {
            'id': userId,
            'name': 'Citra Lama',
            'email': 'citra@glucosafe.test',
          },
        );
      },
    );

    testWidgets(
      'E2E-UI-10: Ganti kata sandi mengarahkan ke Login dan berhasil login dengan sandi baru',
      (tester) async {
        final backend = FakeBackend();
        const email = 'fajar@glucosafe.test';
        const oldPassword = 'PasswordLama1!';
        const newPassword = 'PasswordBaru2!';
        final userId = backend.seedUser(
          name: 'Fajar',
          email: email,
          password: oldPassword,
        );

        await runE2EApp(
          tester,
          backend,
          () async {
            await tester.tap(find.bySemanticsLabel('Buka profil pengguna'));
            await tester.pumpAndSettle();
            await scrollAndTap(tester, find.text('Ganti Kata Sandi'));

            await tester.enterText(
              find.byKey(const Key('change_password_current_field')),
              oldPassword,
            );
            await tester.enterText(
              find.byKey(const Key('change_password_new_field')),
              newPassword,
            );
            await tester.enterText(
              find.byKey(const Key('change_password_confirm_field')),
              newPassword,
            );
            await scrollAndTap(
              tester,
              find.byKey(const Key('change_password_save_button')),
            );

            // Otomatis keluar dan masuk ke halaman Login.
            expect(find.text('Masuk ke akun Anda'), findsOneWidget);

            // Login dengan kata sandi baru berhasil masuk Home.
            await submitLogin(tester, email: email, password: newPassword);
            expect(find.text('Halo, Fajar'), findsOneWidget);
          },
          initialToken: backend.issueToken(userId),
          initialUser: {'id': userId, 'name': 'Fajar', 'email': email},
        );
      },
    );
  });
}
