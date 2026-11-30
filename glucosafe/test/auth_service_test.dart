import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/core/models/auth_models.dart';
import 'package:glucosafe/core/services/auth_service.dart';
import 'package:glucosafe/core/services/storage_service.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_secure_storage.dart';
import 'helpers/http_mock.dart';

void main() {
  late FakeSecureStorage secure;
  final service = AuthService();
  final storage = StorageService();

  setUp(() {
    secure = FakeSecureStorage.install();
    SharedPreferences.setMockInitialValues({});
  });

  group('login', () {
    const request = LoginRequest(email: 'siti@gmail.com', password: 'rahasia123');

    test('gagal (401): pesan server diteruskan dan tidak ada yang disimpan', () async {
      final res = await withMockClient(
        <http.Request>[],
        (r) => jsonResponse({'success': false, 'message': 'Email atau kata sandi salah.'}, 401),
        () => service.login(request),
      );

      expect(res.success, isFalse);
      expect(res.message, 'Email atau kata sandi salah.');
      expect(secure.values, isEmpty);
      expect(await storage.getUser(), isNull);
    });

    test('mengirim email dan kata sandi ke /api/auth/login tanpa header token', () async {
      final requests = <http.Request>[];

      await withMockClient(
        requests,
        (r) => jsonResponse({'success': false, 'message': 'salah'}, 401),
        () => service.login(request),
      );

      expect(requests.single.method, 'POST');
      expect(requests.single.url.path, '/api/auth/login');
      expect(jsonDecode(requests.single.body), request.toJson());
      expect(requests.single.headers.containsKey('Authorization'), isFalse);
    });
  });

  group('register', () {
    const request = RegisterRequest(name: 'Siti', email: 'siti@gmail.com', password: 'rahasia123');

    test('sukses (201): mengirim data ke /api/auth/register dan tidak menyimpan token', () async {
      final requests = <http.Request>[];

      final res = await withMockClient(
        requests,
        (r) => jsonResponse({'success': true, 'message': 'Registrasi berhasil.'}, 201),
        () => service.register(request),
      );

      expect(res.success, isTrue);
      expect(requests.single.url.path, '/api/auth/register');
      expect(jsonDecode(requests.single.body), request.toJson());
      expect(secure.values, isEmpty);
    });

    test('email sudah terdaftar (409): pesan server diteruskan', () async {
      final res = await withMockClient(
        <http.Request>[],
        (r) => jsonResponse({'success': false, 'message': 'Email sudah terdaftar.'}, 409),
        () => service.register(request),
      );

      expect(res.success, isFalse);
      expect(res.message, 'Email sudah terdaftar.');
    });
  });

  test('logout menghapus token dan data pengguna', () async {
    SharedPreferences.setMockInitialValues({
      'user_data': jsonEncode({'id': 1, 'name': 'Siti', 'email': 'siti@gmail.com'}),
    });
    secure.values['auth_token'] = 'token-abc';

    await service.logout();

    final prefs = await SharedPreferences.getInstance();
    expect(secure.values, isEmpty);
    expect(prefs.getString('user_data'), isNull);
    expect(await service.isLoggedIn(), isFalse);
  });

  test('isLoggedIn mengikuti ada atau tidaknya token', () async {
    expect(await service.isLoggedIn(), isFalse);

    secure.values['auth_token'] = 'token-abc';
    expect(await service.isLoggedIn(), isTrue);
  });
}