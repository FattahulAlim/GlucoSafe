import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/features/profile/domain/user_profile.dart';
import 'package:glucosafe/features/profile/presentation/pages/edit_profile_page.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _secureStorageChannel = MethodChannel(
  'plugins.it_nomads.com/flutter_secure_storage',
);

void main() {
  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorageChannel, (call) async {
          if (call.method == 'read') return 'test-jwt';
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorageChannel, null);
  });

  Future<void> pumpEditProfile(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        home: EditProfilePage(profile: UserProfile.defaultUser),
      ),
    );
  }

  testWidgets('menampilkan field profil dan tombol simpan/batal', (
    tester,
  ) async {
    await pumpEditProfile(tester);

    expect(find.text('Edit Profil'), findsOneWidget);
    expect(find.text('Nama Lengkap'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Ketuk kamera untuk mengubah foto'), findsOneWidget);
    expect(find.text('Simpan Perubahan'), findsOneWidget);
    expect(find.text('Batal'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(2));
  });

  testWidgets('menolak nama kosong dan email yang tidak valid', (tester) async {
    await pumpEditProfile(tester);

    await tester.enterText(find.byType(TextField).at(0), '');
    await tester.enterText(find.byType(TextField).at(1), '');
    await tester.tap(find.text('Simpan Perubahan'));
    await tester.pumpAndSettle();
    expect(find.text('Nama lengkap tidak boleh kosong'), findsOneWidget);
    tester
        .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger))
        .hideCurrentSnackBar();
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).at(0), 'QA User');
    await tester.enterText(find.byType(TextField).at(1), 'bukan-email');
    await tester.tap(find.text('Simpan Perubahan'));
    await tester.pumpAndSettle();
    expect(find.text('Masukkan alamat email yang valid'), findsOneWidget);
  });

  testWidgets('tombol simpan mengirim perubahan lewat HTTP client mock', (
    tester,
  ) async {
    await pumpEditProfile(tester);
    http.Request? capturedRequest;
    final mockClient = MockClient((request) async {
      capturedRequest = request;
      return http.Response(
        jsonEncode({'success': false, 'message': 'Email sudah digunakan.'}),
        409,
      );
    });

    await http.runWithClient(() async {
      await tester.enterText(find.byType(TextField).at(0), 'QA User');
      await tester.enterText(find.byType(TextField).at(1), 'qa@example.test');
      await tester.tap(find.text('Simpan Perubahan'));
      await tester.pumpAndSettle();
    }, () => mockClient);

    expect(capturedRequest?.method, 'PUT');
    expect(capturedRequest?.url.path, '/api/users/me');
    expect(jsonDecode(capturedRequest!.body), {
      'name': 'QA User',
      'email': 'qa@example.test',
    });
    expect(find.text('Email sudah digunakan.'), findsOneWidget);
  });
}
