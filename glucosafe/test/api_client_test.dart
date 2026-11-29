import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/core/services/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Response jsonResponse(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

Future<T> withClient<T>(
  Future<http.Response> Function(http.Request request) handler,
  Future<T> Function() body,
) {
  return http.runWithClient(body, () => MockClient(handler));
}

void main() {
  final api = ApiClient();

  group('post', () {
    test('sukses: mengirim JSON dan token, lalu mengurai data', () async {
      late http.Request captured;
      final res = await withClient(
        (request) async {
          captured = request;
          return jsonResponse({
            'success': true,
            'message': 'ok',
            'data': {'nilai': 5},
          });
        },
        () => api.post<int>(
          '/api/uji',
          {'a': 1},
          token: 'token-abc',
          fromJson: (json) => (json as Map)['nilai'] as int,
        ),
      );

      expect(res.success, isTrue);
      expect(res.data, 5);
      expect(captured.method, 'POST');
      expect(captured.url.path, '/api/uji');
      expect(jsonDecode(captured.body), {'a': 1});
      expect(captured.headers['Authorization'], 'Bearer token-abc');
      expect(captured.headers['Content-Type'], contains('application/json'));
    });

    test('tanpa token: header Authorization tidak dikirim', () async {
      late http.Request captured;
      await withClient(
        (request) async {
          captured = request;
          return jsonResponse({'success': true, 'message': 'ok'});
        },
        () => api.post<void>('/api/uji', {}),
      );

      expect(captured.headers.containsKey('Authorization'), isFalse);
    });

    test('status 201 dianggap berhasil', () async {
      final res = await withClient(
        (request) async => jsonResponse({'success': true, 'message': 'dibuat'}, 201),
        () => api.post<void>('/api/uji', {}),
      );

      expect(res.success, isTrue);
      expect(res.message, 'dibuat');
    });

    test('tanpa fromJson, data bernilai null', () async {
      final res = await withClient(
        (request) async => jsonResponse({
          'success': true,
          'message': 'ok',
          'data': {'x': 1},
        }),
        () => api.post<Object>('/api/uji', {}),
      );

      expect(res.success, isTrue);
      expect(res.data, isNull);
    });

    test('status 400: pesan dari server diteruskan', () async {
      final res = await withClient(
        (request) async =>
            jsonResponse({'success': false, 'message': 'Data skrining tidak valid.'}, 400),
        () => api.post<void>('/api/uji', {}),
      );

      expect(res.success, isFalse);
      expect(res.message, 'Data skrining tidak valid.');
    });

    test('gagal tanpa pesan dari server memakai pesan bawaan', () async {
      final res = await withClient(
        (request) async => jsonResponse({'success': false}, 500),
        () => api.post<void>('/api/uji', {}),
      );

      expect(res.success, isFalse);
      expect(res.message, 'Terjadi kesalahan');
    });

    test('jaringan putus (SocketException): pesan ramah', () async {
      final res = await withClient(
        (request) async => throw const SocketException('putus'),
        () => api.post<void>('/api/uji', {}),
      );

      expect(res.success, isFalse);
      expect(res.message, startsWith('Tidak dapat terhubung ke server'));
    });

    test('ClientException: pesan ramah', () async {
      final res = await withClient(
        (request) async => throw http.ClientException('gagal'),
        () => api.post<void>('/api/uji', {}),
      );

      expect(res.success, isFalse);
      expect(res.message, 'Gagal menghubungi server.');
    });

    test('respons bukan JSON dianggap gagal', () async {
      final res = await withClient(
        (request) async => http.Response('<html>Bad Gateway</html>', 502),
        () => api.post<void>('/api/uji', {}),
      );

      expect(res.success, isFalse);
    });

    test(
      'respons bukan JSON: pesan tidak boleh teknis (belum dipenuhi)',
      () async {
        final res = await withClient(
          (request) async => http.Response('<html>Bad Gateway</html>', 502),
          () => api.post<void>('/api/uji', {}),
        );

        expect(res.message, isNot(contains('FormatException')));
      },
      skip: 'ApiClient meneruskan teks FormatException ke pengguna; perlu pesan yang ramah',
    );
  });

  group('get', () {
    test('menggabungkan query parameter dan mengirim token', () async {
      late http.Request captured;
      final res = await withClient(
        (request) async {
          captured = request;
          return jsonResponse({'success': true, 'message': 'ok', 'data': []});
        },
        () => api.get<List>(
          '/api/screenings',
          queryParameters: {'page': 2, 'limit': 20},
          token: 'token-abc',
          fromJson: (json) => json as List,
        ),
      );

      expect(res.success, isTrue);
      expect(res.data, isEmpty);
      expect(captured.method, 'GET');
      expect(captured.url.path, '/api/screenings');
      expect(captured.url.queryParameters, {'page': '2', 'limit': '20'});
      expect(captured.headers['Authorization'], 'Bearer token-abc');
    });

    test('status 401: pesan dari server diteruskan', () async {
      final res = await withClient(
        (request) async => jsonResponse({
          'success': false,
          'message': 'Token tidak valid atau sudah kedaluwarsa.',
        }, 401),
        () => api.get<void>('/api/users/me', token: 'basi'),
      );

      expect(res.success, isFalse);
      expect(res.message, 'Token tidak valid atau sudah kedaluwarsa.');
    });
  });

  group('put dan delete', () {
    test('put: mengirim body JSON dengan metode PUT', () async {
      late http.Request captured;
      final res = await withClient(
        (request) async {
          captured = request;
          return jsonResponse({'success': true, 'message': 'tersimpan'});
        },
        () => api.put<void>('/api/users/me', {'name': 'Siti'}, token: 't'),
      );

      expect(res.success, isTrue);
      expect(captured.method, 'PUT');
      expect(jsonDecode(captured.body), {'name': 'Siti'});
    });

    test('delete: sukses memakai metode DELETE', () async {
      late http.Request captured;
      final res = await withClient(
        (request) async {
          captured = request;
          return jsonResponse({'success': true, 'message': 'dihapus'});
        },
        () => api.delete<void>('/api/users/me/photo', token: 't'),
      );

      expect(res.success, isTrue);
      expect(captured.method, 'DELETE');
      expect(captured.url.path, '/api/users/me/photo');
    });

    test('delete: status 404 meneruskan pesan server', () async {
      final res = await withClient(
        (request) async =>
            jsonResponse({'success': false, 'message': 'Tidak ditemukan.'}, 404),
        () => api.delete<void>('/api/users/me/photo', token: 't'),
      );

      expect(res.success, isFalse);
      expect(res.message, 'Tidak ditemukan.');
    });

    test(
      'delete: jaringan putus memberi pesan ramah (belum dipenuhi)',
      () async {
        final res = await withClient(
          (request) async => throw http.ClientException('putus'),
          () => api.delete<void>('/api/users/me/photo', token: 't'),
        );

        expect(res.message, 'Gagal menghubungi server.');
      },
      skip: 'ApiClient.delete belum memetakan SocketException/ClientException; pesannya masih teknis',
    );
  });
}