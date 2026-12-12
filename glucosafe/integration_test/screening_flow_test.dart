import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'support/fake_backend.dart';
import 'support/test_app.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  group('Screening & History E2E UI Flow', () {
    testWidgets(
      'E2E-UI-05: Skrining 4 langkah (Risiko Rendah) mengirim 16 field dan menampilkan hasil',
      (tester) async {
        final backend = FakeBackend();
        final userId = backend.seedUser(
          name: 'Dina',
          email: 'dina@glucosafe.test',
          password: 'Password123!',
        );

        await runE2EApp(
          tester,
          backend,
          () async {
            await scrollAndTap(tester, find.text('Mulai Skrining Baru'));
            await completeScreeningSteps(
              tester,
              heightCm: '170',
              weightKg: '65',
              highRisk: false,
            );

            // Halaman hasil skrining tampil.
            expect(find.text('Hasil Skrining'), findsOneWidget);
            expect(find.text('Risiko Rendah'), findsOneWidget);
            expect(find.text('Rekomendasi Langkah Nyata'), findsOneWidget);
            expect(find.text('Cek Gula Darah Berkala'), findsOneWidget);

            // Verifikasi payload 16 field terkirim ke /api/screenings/predict.
            final predictReq = backend.requests.lastWhere(
              (r) => r.method == 'POST' && r.path == '/api/screenings/predict',
            );
            expect(predictReq.body, isNotNull);
            expect(predictReq.body!.keys.toSet(), {
              'sex',
              'age',
              'height_cm',
              'weight_kg',
              'high_bp',
              'high_chol',
              'stroke',
              'heart_disease',
              'diff_walk',
              'smoker',
              'phys_activity',
              'fruits',
              'veggies',
              'gen_hlth',
              'ment_hlth',
              'phys_hlth',
            });
            expect(predictReq.body!['height_cm'], 170.0);
            expect(predictReq.body!['weight_kg'], 65.0);
          },
          initialToken: backend.issueToken(userId),
          initialUser: {
            'id': userId,
            'name': 'Dina',
            'email': 'dina@glucosafe.test',
          },
        );
      },
    );

    testWidgets(
      'E2E-UI-06: Skrining Risiko Tinggi menampilkan kategori Tinggi dan anjuran konsultasi',
      (tester) async {
        final backend = FakeBackend();
        final userId = backend.seedUser(
          name: 'Rudi',
          email: 'rudi@glucosafe.test',
          password: 'Password123!',
        );

        await runE2EApp(
          tester,
          backend,
          () async {
            await scrollAndTap(tester, find.text('Mulai Skrining Baru'));
            await completeScreeningSteps(
              tester,
              heightCm: '165',
              weightKg: '95',
              highRisk: true,
            );

            expect(find.text('Hasil Skrining'), findsOneWidget);
            expect(find.text('Risiko Tinggi'), findsOneWidget);
            expect(find.text('Segera Konsultasi ke Dokter'), findsOneWidget);
          },
          initialToken: backend.issueToken(userId),
          initialUser: {
            'id': userId,
            'name': 'Rudi',
            'email': 'rudi@glucosafe.test',
          },
        );
      },
    );

    testWidgets(
      'E2E-UI-07: Simpan ke Riwayat lalu buka halaman Detail Skrining',
      (tester) async {
        final backend = FakeBackend();
        final userId = backend.seedUser(
          name: 'Lina',
          email: 'lina@glucosafe.test',
          password: 'Password123!',
        );

        await runE2EApp(
          tester,
          backend,
          () async {
            await scrollAndTap(tester, find.text('Mulai Skrining Baru'));
            await completeScreeningSteps(tester, highRisk: false);

            // Simpan hasil ke riwayat -> otomatis pindah ke HistoryPage.
            await scrollAndTap(tester, find.text('Simpan ke Riwayat'));
            expect(find.text('Total 1 Pemeriksaan'), findsOneWidget);
            expect(find.text('Terbaru'), findsOneWidget);

            // Buka kartu riwayat -> ScreeningDetailPage.
            await scrollAndTap(tester, find.text('Terbaru'));
            expect(find.text('Detail Skrining'), findsOneWidget);
            expect(find.text('Jawaban skrining'), findsOneWidget);
            expect(find.text('Rekomendasi'), findsOneWidget);
          },
          initialToken: backend.issueToken(userId),
          initialUser: {
            'id': userId,
            'name': 'Lina',
            'email': 'lina@glucosafe.test',
          },
        );
      },
    );

    testWidgets(
      'E2E-UI-08: Server error saat prediksi menampilkan pesan error tanpa crash',
      (tester) async {
        final backend = FakeBackend();
        final userId = backend.seedUser(
          name: 'Eko',
          email: 'eko@glucosafe.test',
          password: 'Password123!',
        );
        backend.failNext(
          '/api/screenings/predict',
          status: 502,
          message: 'Layanan prediksi tidak tersedia saat ini.',
        );

        await runE2EApp(
          tester,
          backend,
          () async {
            await scrollAndTap(tester, find.text('Mulai Skrining Baru'));
            await completeScreeningSteps(tester, highRisk: false);

            // Tetap di Langkah 4 dan tampilkan pesan error di SnackBar.
            expect(
              find.text('Layanan prediksi tidak tersedia saat ini.'),
              findsOneWidget,
            );
            expect(find.text('LANGKAH 4 DARI 4'), findsOneWidget);
          },
          initialToken: backend.issueToken(userId),
          initialUser: {
            'id': userId,
            'name': 'Eko',
            'email': 'eko@glucosafe.test',
          },
        );
      },
    );
  });
}
