import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/core/config/api_config.dart';

void main() {
  test('alamat server memakai HTTPS dan bukan alamat lokal', () {
    expect(ApiConfig.baseUrl, startsWith('https://'));

    for (final bad in ['localhost', '127.0.0.1', '10.0.2.2', '192.168.']) {
      expect(ApiConfig.baseUrl, isNot(contains(bad)), reason: 'jangan commit alamat lokal: $bad');
    }
  });

  test('path API sesuai kontrak backend', () {
    expect(ApiConfig.authPath, '/api/auth');
    expect(ApiConfig.usersPath, '/api/users');
    expect(ApiConfig.screeningsPath, '/api/screenings');
  });

  test('header meminta dan mengirim JSON, batas waktu 30 detik', () {
    expect(ApiConfig.headers['Content-Type'], 'application/json');
    expect(ApiConfig.headers['Accept'], 'application/json');
    expect(ApiConfig.timeout, const Duration(seconds: 30));
  });

  test('headersWithAuth menambah token Bearer tanpa menghapus header lain', () {
    final headers = ApiConfig.headersWithAuth('token-abc');

    expect(headers['Authorization'], 'Bearer token-abc');
    expect(headers['Content-Type'], 'application/json');
  });
}