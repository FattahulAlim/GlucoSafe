import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/core/services/api_client.dart';
import 'package:glucosafe/core/services/storage_service.dart';
import 'package:glucosafe/features/screening/domain/screening_state.dart';
import 'package:glucosafe/main.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_backend.dart';

/// Set `--dart-define=E2E_REAL_BACKEND=true` untuk menembak backend asli.
const bool useRealBackend = bool.fromEnvironment(
  'E2E_REAL_BACKEND',
  defaultValue: false,
);

/// Menjalankan [GlucoSafeApp] penuh dengan penyimpanan & HTTP terisolasi.
Future<void> runE2EApp(
  WidgetTester tester,
  FakeBackend backend,
  Future<void> Function() body, {
  String? initialToken,
  Map<String, dynamic>? initialUser,
  bool? forceIsLoggedIn,
}) async {
  // Ukuran layar ponsel standar agar layout tidak berbeda antar platform.
  tester.view.physicalSize = const Size(412, 915);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });

  resetScreeningForm();
  StorageService().userNotifier.value = null;

  SharedPreferences.setMockInitialValues({
    if (initialUser != null) 'user_data': jsonEncode(initialUser),
  });
  FlutterSecureStorage.setMockInitialValues({'auth_token': ?initialToken});

  Future<void> launch() async {
    final isLoggedIn = forceIsLoggedIn ?? await StorageService().isLoggedIn();
    // appLinks = null melewati inisialisasi Firebase & deep link di test.
    await tester.pumpWidget(GlucoSafeApp(isLoggedIn: isLoggedIn));
    await tester.pumpAndSettle();
    await body();
  }

  if (useRealBackend) {
    ApiClient.clientOverride = null;
    await launch();
  } else {
    ApiClient.clientOverride = backend.client;
    addTearDown(() => ApiClient.clientOverride = null);
    try {
      await http.runWithClient(launch, () => backend.client);
    } finally {
      ApiClient.clientOverride = null;
    }
  }
}

/// Scroll sampai [finder] terlihat lalu ketuk.
Future<void> scrollAndTap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Mengisi dan mengirim form login dari halaman Login.
Future<void> submitLogin(
  WidgetTester tester, {
  required String email,
  required String password,
}) async {
  await tester.enterText(find.byKey(const Key('login_email_field')), email);
  await tester.enterText(
    find.byKey(const Key('login_password_field')),
    password,
  );
  await scrollAndTap(tester, find.byKey(const Key('login_submit_button')));
}

/// Mengisi 4 langkah skrining dari Step 1 hingga tombol "Cek Risiko Saya".
Future<void> completeScreeningSteps(
  WidgetTester tester, {
  String sexLabel = 'Laki-laki',
  String ageLabel = '35–39 tahun',
  String heightCm = '170',
  String weightKg = '68',
  bool highRisk = false,
}) async {
  // Langkah 1: Data Diri
  await scrollAndTap(tester, find.byType(DropdownButtonFormField<int>).at(0));
  await tester.tap(find.text(sexLabel).last);
  await tester.pumpAndSettle();

  await scrollAndTap(tester, find.byType(DropdownButtonFormField<int>).at(1));
  await tester.tap(find.text(ageLabel).last);
  await tester.pumpAndSettle();

  await tester.enterText(find.byType(TextField).at(0), heightCm);
  await tester.enterText(find.byType(TextField).at(1), weightKg);
  await tester.pumpAndSettle();

  await scrollAndTap(tester, find.text('Lanjut'));

  // Langkah 2: Riwayat Diagnosis (5 pertanyaan)
  final step2Questions = [
    'Dokter pernah menyatakan tekanan darah tinggi',
    'Dokter pernah menyatakan kolesterol tinggi',
    'Pernah terkena stroke',
    'Penyakit jantung atau pernah serangan jantung',
    'Sangat kesulitan berjalan atau naik tangga',
  ];
  for (final q in step2Questions) {
    final answer = highRisk ? 'Ya' : 'Tidak';
    final target = find.bySemanticsLabel('$q: $answer');
    await scrollAndTap(tester, target);
  }
  await scrollAndTap(tester, find.text('Lanjut'));

  // Langkah 3: Pola Gaya Hidup (4 pertanyaan)
  // Urutan kartu: merokok, olahraga, buah, sayur.
  final yaButtons = find.text('Ya');
  final tidakButtons = find.text('Tidak');
  if (highRisk) {
    await scrollAndTap(tester, yaButtons.at(0)); // merokok = Ya
    await scrollAndTap(tester, tidakButtons.at(1)); // olahraga = Tidak
    await scrollAndTap(tester, tidakButtons.at(2)); // buah = Tidak
    await scrollAndTap(tester, tidakButtons.at(3)); // sayur = Tidak
  } else {
    await scrollAndTap(tester, tidakButtons.at(0)); // merokok = Tidak
    await scrollAndTap(tester, yaButtons.at(1)); // olahraga = Ya
    await scrollAndTap(tester, yaButtons.at(2)); // buah = Ya
    await scrollAndTap(tester, yaButtons.at(3)); // sayur = Ya
  }
  await scrollAndTap(tester, find.text('Lanjut'));

  // Langkah 4: Kondisi Umum
  await scrollAndTap(tester, find.text(highRisk ? 'Buruk' : 'Baik'));
  await scrollAndTap(tester, find.text('Cek Risiko Saya'));
}
