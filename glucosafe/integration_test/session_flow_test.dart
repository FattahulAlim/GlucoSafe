import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/core/services/storage_service.dart';
import 'package:integration_test/integration_test.dart';

import 'support/fake_backend.dart';
import 'support/test_app.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('Session E2E UI Flow', () {
    testWidgets(
      'E2E-UI-11: Token kedaluwarsa saat start mengarahkan ke Welcome dan menghapus sesi',
      (tester) async {
        final backend = FakeBackend();
        final userId = backend.seedUser(
          name: 'Sesi Lama',
          email: 'expired@glucosafe.test',
          password: 'Password123!',
        );
        final expiredToken = backend.issueToken(
          userId,
          expiresIn: const Duration(minutes: -5),
        );

        await runE2EApp(
          tester,
          backend,
          () async {
            expect(find.text('Selamat Datang di'), findsOneWidget);
            expect(await StorageService().getToken(), isNull);
          },
          initialToken: expiredToken,
          initialUser: {
            'id': userId,
            'name': 'Sesi Lama',
            'email': 'expired@glucosafe.test',
          },
        );
      },
    );

    testWidgets('E2E-UI-12: Token valid saat start langsung membuka HomePage', (
      tester,
    ) async {
      final backend = FakeBackend();
      final userId = backend.seedUser(
        name: 'Sesi Aktif',
        email: 'active@glucosafe.test',
        password: 'Password123!',
      );
      final validToken = backend.issueToken(userId);

      await runE2EApp(
        tester,
        backend,
        () async {
          expect(find.text('Halo, Sesi Aktif'), findsOneWidget);
          expect(find.text('Mulai Skrining Baru'), findsOneWidget);
        },
        initialToken: validToken,
        initialUser: {
          'id': userId,
          'name': 'Sesi Aktif',
          'email': 'active@glucosafe.test',
        },
      );
    });
  });
}
