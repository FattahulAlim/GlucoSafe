import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/features/profile/presentation/pages/change_password_page.dart';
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

  Future<void> pumpChangePassword(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: ChangePasswordPage()));
  }

  testWidgets('menampilkan field ganti kata sandi dan tombol simpan', (
    tester,
  ) async {
    await pumpChangePassword(tester);

    expect(find.text('Ganti Kata Sandi'), findsOneWidget);
    expect(find.text('Kata Sandi Lama'), findsOneWidget);
    expect(find.text('Kata Sandi Baru'), findsOneWidget);
    expect(find.text('Konfirmasi Kata Sandi Baru'), findsOneWidget);
    expect(find.byType(TextField), findsNWidgets(3));
    expect(find.text('Simpan Perubahan'), findsOneWidget);
  });

  testWidgets('memvalidasi input kosong, password pendek, dan konfirmasi', (
    tester,
  ) async {
    await pumpChangePassword(tester);

    await tester.tap(find.text('Simpan Perubahan'));
    await tester.pumpAndSettle();
    expect(find.text('Kata sandi lama wajib diisi'), findsOneWidget);
    expect(find.text('Kata sandi baru wajib diisi'), findsOneWidget);
    expect(find.text('Konfirmasi kata sandi wajib diisi'), findsOneWidget);

    await tester.enterText(find.byType(TextField).at(0), 'OldPassword!');
    await tester.enterText(find.byType(TextField).at(1), 'short');
    await tester.enterText(find.byType(TextField).at(2), 'different');
    await tester.tap(find.text('Simpan Perubahan'));
    await tester.pump();
    expect(find.text('Kata sandi baru minimal 8 karakter'), findsOneWidget);
    expect(
      find.text('Konfirmasi kata sandi harus sama dengan kata sandi baru'),
      findsOneWidget,
    );
  });

  testWidgets('tombol simpan mengirim perubahan lewat HTTP client mock', (
    tester,
  ) async {
    await pumpChangePassword(tester);
    http.Request? capturedRequest;
    final mockClient = MockClient((request) async {
      capturedRequest = request;
      return http.Response(
        jsonEncode({'success': false, 'message': 'Kata sandi lama salah.'}),
        401,
      );
    });

    await http.runWithClient(() async {
      await tester.enterText(find.byType(TextField).at(0), 'OldPassword123!');
      await tester.enterText(find.byType(TextField).at(1), 'NewPassword123!');
      await tester.enterText(find.byType(TextField).at(2), 'NewPassword123!');
      await tester.tap(find.text('Simpan Perubahan'));
      await tester.pumpAndSettle();
    }, () => mockClient);

    expect(capturedRequest?.method, 'PATCH');
    expect(capturedRequest?.url.path, '/api/users/me/password');
    expect(jsonDecode(capturedRequest!.body), {
      'currentPassword': 'OldPassword123!',
      'newPassword': 'NewPassword123!',
      'confirmNewPassword': 'NewPassword123!',
    });
    expect(find.text('Kata sandi lama salah.'), findsOneWidget);
  });
}
