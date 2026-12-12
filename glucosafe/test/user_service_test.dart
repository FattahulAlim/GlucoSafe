import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/core/models/auth_models.dart';
import 'package:glucosafe/core/services/user_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _secureStorageChannel = MethodChannel(
  'plugins.it_nomads.com/flutter_secure_storage',
);

void main() {
  final service = UserService();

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

  test('getProfile memetakan respons sukses dan menyimpan profil', () async {
    final mockClient = MockClient((request) async {
      expect(request.method, 'GET');
      expect(request.url.path, '/api/users/me');
      expect(
        request.headers.keys.any((key) => key.toLowerCase() == 'authorization'),
        isTrue,
      );
      return http.Response(
        jsonEncode({
          'success': true,
          'message': 'Profil berhasil diambil.',
          'data': {
            'id': 42,
            'name': 'QA User',
            'email': 'qa@example.test',
            'photo_url': null,
          },
        }),
        200,
      );
    });

    final result = await http.runWithClient(
      service.getProfile,
      () => mockClient,
    );

    expect(result.success, isTrue, reason: result.message);
    expect(result.data?.name, 'QA User');
    expect(result.data?.email, 'qa@example.test');
    final prefs = await SharedPreferences.getInstance();
    expect(jsonDecode(prefs.getString('user_data')!), {
      'id': 42,
      'name': 'QA User',
      'email': 'qa@example.test',
      'photo_url': null,
    });
  });

  test('updateProfile meneruskan error 401 dari server', () async {
    final mockClient = MockClient(
      (_) async => http.Response(
        jsonEncode({'success': false, 'message': 'Token tidak valid.'}),
        401,
      ),
    );

    final result = await http.runWithClient(
      () => service.updateProfile(name: 'QA User', email: 'qa@example.test'),
      () => mockClient,
    );

    expect(result.success, isFalse);
    expect(result.message, 'Token tidak valid.');
  });

  test(
    'changePassword mengubah kegagalan jaringan menjadi ApiResponse gagal',
    () async {
      final mockClient = MockClient(
        (_) async => throw const SocketException('offline'),
      );

      final result = await http.runWithClient(
        () => service.changePassword(
          const ChangePasswordRequest(
            currentPassword: 'OldPassword123!',
            newPassword: 'NewPassword123!',
            confirmNewPassword: 'NewPassword123!',
          ),
        ),
        () => mockClient,
      );

      expect(result.success, isFalse);
      expect(result.message, contains('Tidak dapat terhubung ke server'));
    },
  );
}
