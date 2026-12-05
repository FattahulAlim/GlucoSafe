import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/core/models/auth_models.dart';
import 'package:glucosafe/core/services/auth_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final service = AuthService();

  test(
    'register memetakan respons sukses dan mengirim data registrasi',
    () async {
      http.Request? capturedRequest;
      final mockClient = MockClient((request) async {
        capturedRequest = request;
        return http.Response(
          jsonEncode({
            'success': true,
            'message': 'Registrasi berhasil.',
            'data': {'id': 42, 'name': 'QA User', 'email': 'qa@example.test'},
          }),
          201,
          headers: {'content-type': 'application/json'},
        );
      });

      final result = await http.runWithClient(
        () => service.register(
          const RegisterRequest(
            name: 'QA User',
            email: 'qa@example.test',
            password: 'Password123!',
          ),
        ),
        () => mockClient,
      );

      expect(result.success, isTrue);
      expect(result.message, 'Registrasi berhasil.');
      expect(jsonDecode(capturedRequest!.body), {
        'name': 'QA User',
        'email': 'qa@example.test',
        'password': 'Password123!',
      });
      expect(capturedRequest!.url.path, '/api/auth/register');
    },
  );

  test('login meneruskan error 401 dari server', () async {
    final mockClient = MockClient(
      (_) async => http.Response(
        jsonEncode({'success': false, 'message': 'Email atau password salah.'}),
        401,
      ),
    );

    final result = await http.runWithClient(
      () => service.login(
        const LoginRequest(email: 'qa@example.test', password: 'wrong'),
      ),
      () => mockClient,
    );

    expect(result.success, isFalse);
    expect(result.message, 'Email atau password salah.');
    expect(result.data, isNull);
  });

  test('mengubah kegagalan jaringan menjadi ApiResponse gagal', () async {
    final mockClient = MockClient(
      (_) async => throw const SocketException('offline'),
    );

    final result = await http.runWithClient(
      () => service.forgotPassword('qa@example.test'),
      () => mockClient,
    );

    expect(result.success, isFalse);
    expect(result.message, contains('Tidak dapat terhubung ke server'));
  });
}
