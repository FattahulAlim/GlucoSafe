import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/core/models/auth_models.dart';
import 'package:glucosafe/core/services/storage_service.dart';
import 'package:glucosafe/core/services/user_service.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_secure_storage.dart';
import 'helpers/http_mock.dart';

final tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR4nGP4z8DwHwAFAAH/q842iQAAAABJRU5ErkJggg==',
);

Map<String, dynamic> userJson({String name = 'Siti', String? photoUrl}) => {
      'id': 7,
      'name': name,
      'email': 'siti@example.com',
      'photo_url': photoUrl,
    };

void main() {
  late FakeSecureStorage secure;
  final service = UserService();
  final storage = StorageService();

  setUp(() {
    secure = FakeSecureStorage.install();
    SharedPreferences.setMockInitialValues({});
  });

  void login() => secure.values['auth_token'] = 'token-test';

  group('getProfile', () {
    test('belum login: gagal tanpa memanggil server', () async {
      final requests = <http.Request>[];

      final res = await withMockClient(
        requests,
        (r) => jsonResponse({'success': true, 'message': 'ok'}),
        () => service.getProfile(),
      );

      expect(res.success, isFalse);
      expect(res.message, 'Pengguna belum login.');
      expect(requests, isEmpty);
    });

    test('sukses: GET /me dengan token, lalu pengguna disimpan di perangkat', () async {
      login();
      final requests = <http.Request>[];

      final res = await withMockClient(
        requests,
        (r) => jsonResponse({'success': true, 'message': 'ok', 'data': userJson()}),
        () => service.getProfile(),
      );

      expect(res.success, isTrue);
      expect(res.data!.name, 'Siti');
      expect(requests.single.method, 'GET');
      expect(requests.single.url.path, '/api/users/me');
      expect(requests.single.headers['Authorization'], 'Bearer token-test');
      expect((await storage.getUser())!.name, 'Siti');
    });

    test('gagal (401): pesan server diteruskan dan tidak ada data yang disimpan', () async {
      login();

      final res = await withMockClient(
        <http.Request>[],
        (r) => jsonResponse({
          'success': false,
          'message': 'Token tidak valid atau sudah kedaluwarsa.',
        }, 401),
        () => service.getProfile(),
      );

      expect(res.success, isFalse);
      expect(res.message, 'Token tidak valid atau sudah kedaluwarsa.');
      expect(await storage.getUser(), isNull);
    });

    test(
      'token kosong dianggap belum login (belum dipenuhi)',
      () async {
        secure.values['auth_token'] = '';
        final requests = <http.Request>[];

        await withMockClient(
          requests,
          (r) => jsonResponse({'success': true, 'message': 'ok', 'data': userJson()}),
          () => service.getProfile(),
        );

        expect(requests, isEmpty);
      },
      skip: 'UserService hanya memeriksa token == null; token kosong tetap dikirim sebagai "Bearer "',
    );
  });

  group('updateProfile', () {
    test('belum login: gagal tanpa memanggil server', () async {
      final requests = <http.Request>[];

      final res = await withMockClient(
        requests,
        (r) => jsonResponse({'success': true, 'message': 'ok'}),
        () => service.updateProfile(name: 'Siti', email: 'siti@example.com'),
      );

      expect(res.success, isFalse);
      expect(requests, isEmpty);
    });

    test('sukses: PUT /me dengan nama dan email, lalu pengguna baru disimpan', () async {
      login();
      final requests = <http.Request>[];

      final res = await withMockClient(
        requests,
        (r) => jsonResponse({
          'success': true,
          'message': 'ok',
          'data': userJson(name: 'Siti Baru'),
        }),
        () => service.updateProfile(name: 'Siti Baru', email: 'baru@example.com'),
      );

      expect(res.success, isTrue);
      expect(requests.single.method, 'PUT');
      expect(requests.single.url.path, '/api/users/me');
      expect(jsonDecode(requests.single.body), {'name': 'Siti Baru', 'email': 'baru@example.com'});
      expect((await storage.getUser())!.name, 'Siti Baru');
    });

    test('email dipakai pengguna lain (409): pesan server diteruskan', () async {
      login();

      final res = await withMockClient(
        <http.Request>[],
        (r) => jsonResponse({
          'success': false,
          'message': 'Email sudah terdaftar oleh pengguna lain.',
        }, 409),
        () => service.updateProfile(name: 'Siti', email: 'terpakai@example.com'),
      );

      expect(res.success, isFalse);
      expect(res.message, 'Email sudah terdaftar oleh pengguna lain.');
      expect(await storage.getUser(), isNull);
    });
  });

  group('changePassword', () {
    const request = ChangePasswordRequest(
      currentPassword: 'Lama123!',
      newPassword: 'Baru12345!',
      confirmNewPassword: 'Baru12345!',
    );

    test('belum login: gagal tanpa memanggil server', () async {
      final requests = <http.Request>[];

      final res = await withMockClient(
        requests,
        (r) => jsonResponse({'success': true, 'message': 'ok'}),
        () => service.changePassword(request),
      );

      expect(res.success, isFalse);
      expect(requests, isEmpty);
    });

    test('mengirim tiga isian kata sandi ke /api/users/me/password dengan token', () async {
      login();
      final requests = <http.Request>[];

      final res = await withMockClient(
        requests,
        (r) => jsonResponse({'success': true, 'message': 'Kata sandi berhasil diperbarui.'}),
        () => service.changePassword(request),
      );

      expect(res.success, isTrue);
      expect(requests.single.url.path, '/api/users/me/password');
      expect(requests.single.headers['Authorization'], 'Bearer token-test');
      expect(jsonDecode(requests.single.body), request.toJson());
    });

    test(
      'memakai metode PATCH sesuai backend (belum dipenuhi)',
      () async {
        login();
        final requests = <http.Request>[];

        await withMockClient(
          requests,
          (r) => jsonResponse({'success': true, 'message': 'ok'}),
          () => service.changePassword(request),
        );

        expect(requests.single.method, 'PATCH');
      },
      skip: 'UserService memakai POST, sedangkan backend hanya menyediakan PATCH /api/users/me/password; ApiClient belum punya patch()',
    );
  });

  group('deletePhoto', () {
    test('belum login: gagal tanpa memanggil server', () async {
      final requests = <http.Request>[];

      final res = await withMockClient(
        requests,
        (r) => jsonResponse({'success': true, 'message': 'ok'}),
        () => service.deletePhoto(),
      );

      expect(res.success, isFalse);
      expect(requests, isEmpty);
    });

    test('sukses: DELETE foto lalu profil diambil ulang', () async {
      login();
      final requests = <http.Request>[];

      final res = await withMockClient(
        requests,
        (r) => r.method == 'DELETE'
            ? jsonResponse({'success': true, 'message': 'Foto profil berhasil dihapus.'})
            : jsonResponse({'success': true, 'message': 'ok', 'data': userJson()}),
        () => service.deletePhoto(),
      );

      expect(res.success, isTrue);
      expect(requests.map((r) => r.method).toList(), ['DELETE', 'GET']);
      expect(requests.map((r) => r.url.path).toList(), ['/api/users/me/photo', '/api/users/me']);
    });

    test('gagal (404): tidak ada pengambilan ulang profil', () async {
      login();
      final requests = <http.Request>[];

      final res = await withMockClient(
        requests,
        (r) => jsonResponse({'success': false, 'message': 'Tidak ditemukan.'}, 404),
        () => service.deletePhoto(),
      );

      expect(res.success, isFalse);
      expect(requests, hasLength(1));
    });
  });

  group('uploadPhoto', () {
    late Directory tempDir;
    late File photo;

    setUp(() {
      tempDir = Directory.systemTemp.createTempSync('glucosafe_test');
      photo = File('${tempDir.path}${Platform.pathSeparator}foto.png')
        ..writeAsBytesSync(tinyPng);
    });

    tearDown(() => tempDir.deleteSync(recursive: true));

    test('belum login: gagal tanpa memanggil server', () async {
      final requests = <http.Request>[];

      final res = await withMockClient(
        requests,
        (r) => jsonResponse({'success': true, 'message': 'ok'}),
        () => service.uploadPhoto(photo),
      );

      expect(res.success, isFalse);
      expect(requests, isEmpty);
    });

    test('sukses: PUT multipart dengan field photo, lalu profil terbaru diambil', () async {
      login();
      final requests = <http.Request>[];

      final res = await withMockClient(
        requests,
        (r) => r.method == 'PUT'
            ? jsonResponse({'success': true, 'message': 'Foto profil berhasil diperbarui.'})
            : jsonResponse({
                'success': true,
                'message': 'ok',
                'data': userJson(photoUrl: '/uploads/avatars/baru.png'),
              }),
        () => service.uploadPhoto(photo),
      );

      expect(res.success, isTrue);
      expect(res.data!.photoUrl, '/uploads/avatars/baru.png');

      final upload = requests.first;
      expect(upload.method, 'PUT');
      expect(upload.url.path, '/api/users/me/photo');
      expect(upload.headers['Authorization'], 'Bearer token-test');
      expect(upload.headers['content-type'], startsWith('multipart/form-data'));
      final bodyText = latin1.decode(upload.bodyBytes);
      expect(bodyText, contains('name="photo"'));
      expect(bodyText, contains('filename="foto.png"'));
      expect(requests[1].method, 'GET');
    });

    test('ditolak server (400): pesan server diteruskan dan tidak ada pengambilan ulang', () async {
      login();
      final requests = <http.Request>[];

      final res = await withMockClient(
        requests,
        (r) => jsonResponse({'success': false, 'message': 'Tidak ada file yang diunggah.'}, 400),
        () => service.uploadPhoto(photo),
      );

      expect(res.success, isFalse);
      expect(res.message, 'Tidak ada file yang diunggah.');
      expect(requests, hasLength(1));
    });

    test('respons error bukan JSON (500 HTML) dianggap gagal', () async {
      login();

      final res = await withMockClient(
        <http.Request>[],
        (r) => http.Response('<html>Internal Server Error</html>', 500),
        () => service.uploadPhoto(photo),
      );

      expect(res.success, isFalse);
      expect(res.message, startsWith('Error upload:'));
    });

    test(
      'respons error bukan JSON: pesan tidak boleh teknis (belum dipenuhi)',
      () async {
        login();

        final res = await withMockClient(
          <http.Request>[],
          (r) => http.Response('<html>Internal Server Error</html>', 500),
          () => service.uploadPhoto(photo),
        );

        expect(res.message, isNot(contains('FormatException')));
      },
      skip: 'uploadPhoto meneruskan teks FormatException ke pengguna',
    );
  });
}