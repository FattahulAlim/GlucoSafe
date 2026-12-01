import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:glucosafe/core/models/api_response.dart';
import 'package:glucosafe/core/models/user.dart';
import 'package:glucosafe/features/profile/domain/user_profile.dart';
import 'package:glucosafe/features/profile/presentation/pages/profile_page.dart';
import 'package:glucosafe/features/screening/domain/screening_result.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets(
    'Menampilkan komponen dan informasi profil pengguna dengan lengkap',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: ProfilePage(profile: UserProfile.defaultUser)),
      );

      // Verifikasi header
      expect(find.text('Profil'), findsOneWidget);

      // Verifikasi data pengguna
      expect(find.text('Rahmawati'), findsOneWidget);
      expect(find.text('rahmawati.santoso@email.com'), findsOneWidget);
      expect(find.text('RW'), findsOneWidget);

      // Verifikasi ringkasan pemeriksaan
      expect(find.text('Jumlah pemeriksaan'), findsOneWidget);
      expect(find.text('5 kali'), findsOneWidget);
      expect(find.text('Pemeriksaan terakhir'), findsOneWidget);
      expect(find.text('14 Okt 2023'), findsOneWidget);
      expect(find.text('Tidak Berisiko'), findsOneWidget);

      // Verifikasi tombol aksi
      expect(find.text('Edit Profil'), findsOneWidget);
      expect(find.text('Keluar dari Akun'), findsOneWidget);
    },
  );

  testWidgets(
    'Mengarahkan ke halaman Edit Profil saat tombol Edit Profil ditekan',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: ProfilePage(profile: UserProfile.defaultUser)),
      );

      // Tekan tombol Edit Profil
      await tester.tap(find.text('Edit Profil'));
      await tester.pumpAndSettle();

      // Pastikan halaman Edit Profil terbuka
      expect(find.text('Nama Lengkap'), findsOneWidget);
      expect(find.text('Email'), findsOneWidget);
      expect(find.text('Ketuk kamera untuk mengubah foto'), findsOneWidget);
      expect(find.text('Simpan Perubahan'), findsOneWidget);
      expect(find.text('Batal'), findsOneWidget);
    },
  );

  testWidgets(
    'Menampilkan pop up konfirmasi keluar di tengah dengan efek blur saat tombol Keluar dari Akun ditekan',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: ProfilePage(profile: UserProfile.defaultUser)),
      );

      // Tekan tombol Keluar dari Akun
      final logoutButton = find.text('Keluar dari Akun');
      await tester.ensureVisible(logoutButton);
      await tester.tap(logoutButton);
      await tester.pumpAndSettle();

      // Pastikan efek BackdropFilter untuk blur ada
      expect(find.byType(BackdropFilter), findsOneWidget);

      // Pastikan dialog konfirmasi keluar sesuai desain muncul
      expect(find.text('Keluar dari akun?'), findsOneWidget);
      expect(
        find.text(
          'Anda perlu masuk lagi untuk melihat hasil pemeriksaan Anda.',
        ),
        findsOneWidget,
      );
      expect(find.text('Keluar'), findsOneWidget);
      expect(find.text('Batal'), findsOneWidget);
    },
  );

  testWidgets('Menampilkan 0 kali dan Belum ada jika belum ada riwayat', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ProfilePage(
          loadUser: () async => const ApiResponse<User>(
            success: true,
            message: 'ok',
            data: User(id: 1, name: 'Budi Santoso', email: 'budi@example.com'),
          ),
          loadHistory: () async => const ApiResponse<List<ScreeningResult>>(
            success: true,
            message: 'ok',
            data: [],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Budi Santoso'), findsOneWidget);
    expect(find.text('budi@example.com'), findsOneWidget);
    expect(find.text('0 kali'), findsOneWidget);
    expect(find.text('Belum ada'), findsOneWidget);
    expect(find.text('Rahmawati'), findsNothing);
  });

  testWidgets('Menampilkan ringkasan pemeriksaan nyata dari riwayat', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ProfilePage(
          loadUser: () async => const ApiResponse<User>(
            success: true,
            message: 'ok',
            data: User(id: 2, name: 'Siti Aminah', email: 'siti@example.com'),
          ),
          loadHistory: () async => ApiResponse<List<ScreeningResult>>(
            success: true,
            message: 'ok',
            data: [
              ScreeningResult(
                id: 1,
                createdAt: DateTime(2026, 11, 2),
                riskPercent: 15,
                riskLabel: 'Rendah',
              ),
              ScreeningResult(
                id: 2,
                createdAt: DateTime(2026, 11, 18),
                riskPercent: 52,
                riskLabel: 'Tinggi',
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('2 kali'), findsOneWidget);
    expect(find.text('18 Nov 2026'), findsOneWidget);
    expect(find.text('Risiko Tinggi'), findsOneWidget);
  });
}
