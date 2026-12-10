import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/core/services/api_client.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  final client = ApiClient();

  group('ApiClient HTTP methods', () {
    test('get mengirim queryParameters dan header Authorization lalu memetakan JSON', () async {
      Uri? capturedUri;
      Map<String, String>? capturedHeaders;

      final mockHttp = MockClient((request) async {
        capturedUri = request.url;
        capturedHeaders = request.headers;
        return http.Response(
          jsonEncode({
            'success': true,
            'message': 'Berhasil',
            'data': {'total': 3},
            'pagination': {'page': 1, 'limit': 10},
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final result = await http.runWithClient(
        () => client.get<int>(
          '/api/screenings/history',
          queryParameters: {'page': 1, 'limit': 10},
          token: 'jwt-token-123',
          fromJson: (data) => (data as Map<String, dynamic>)['total'] as int,
        ),
        () => mockHttp,
      );

      expect(result.success, isTrue);
      expect(result.message, 'Berhasil');
      expect(result.data, 3);
      expect(result.pagination, {'page': 1, 'limit': 10});
      expect(capturedUri?.queryParameters, {'page': '1', 'limit': '10'});
      expect(capturedHeaders?['Authorization'], 'Bearer jwt-token-123');
    });

    test('post menerima status 201 dan mengirim body JSON', () async {
      String? capturedMethod;
      String? capturedBody;

      final mockHttp = MockClient((request) async {
        capturedMethod = request.method;
        capturedBody = request.body;
        return http.Response(
          jsonEncode({
            'success': true,
            'message': 'Created',
            'data': {'id': 42},
          }),
          201,
        );
      });

      final result = await http.runWithClient(
        () => client.post<int>(
          '/api/screenings',
          {'bmi': 24.5},
          token: 'jwt-token-123',
          fromJson: (data) => (data as Map<String, dynamic>)['id'] as int,
        ),
        () => mockHttp,
      );

      expect(capturedMethod, 'POST');
      expect(jsonDecode(capturedBody!), {'bmi': 24.5});
      expect(result.success, isTrue);
      expect(result.data, 42);
    });

    test('put, patch, dan delete menangani respons 200 dengan benar', () async {
      final methods = <String>[];
      final mockHttp = MockClient((request) async {
        methods.add(request.method);
        return http.Response(
          jsonEncode({'success': true, 'message': 'OK', 'data': null}),
          200,
        );
      });

      await http.runWithClient(() async {
        final putRes = await client.put<void>('/api/users/me', {'name': 'A'});
        final patchRes = await client.patch<void>('/api/users/me/password', {
          'old': '1',
          'new': '2',
        });
        final delRes = await client.delete<void>('/api/users/me/photo');

        expect(putRes.success, isTrue);
        expect(patchRes.success, isTrue);
        expect(delRes.success, isTrue);
      }, () => mockHttp);

      expect(methods, ['PUT', 'PATCH', 'DELETE']);
    });
  });

  group('ApiClient error handling', () {
    test(
      'mengembalikan message dari server saat status non-2xx berformat JSON',
      () async {
        final mockHttp = MockClient((_) async {
          return http.Response(
            jsonEncode({'success': false, 'message': 'Token tidak valid.'}),
            401,
          );
        });

        final result = await http.runWithClient(
          () => client.get<void>('/api/users/me'),
          () => mockHttp,
        );

        expect(result.success, isFalse);
        expect(result.message, 'Token tidak valid.');
      },
    );

    test(
      'mengembalikan pesan gangguan saat body respons bukan JSON valid',
      () async {
        final mockHttp = MockClient(
          (_) async => http.Response('<html>502 Bad Gateway</html>', 502),
        );

        final result = await http.runWithClient(
          () => client.get<void>('/api/health'),
          () => mockHttp,
        );

        expect(result.success, isFalse);
        expect(result.message, contains('502'));
      },
    );

    test(
      'menangani TimeoutException, SocketException, dan ClientException',
      () async {
        final timeoutRes = await http.runWithClient(
          () => client.get<void>('/api/health'),
          () => MockClient((_) => throw TimeoutException('timeout')),
        );
        expect(timeoutRes.success, isFalse);
        expect(timeoutRes.message, contains('Waktu koneksi habis'));

        final socketRes = await http.runWithClient(
          () => client.get<void>('/api/health'),
          () => MockClient((_) => throw const SocketException('offline')),
        );
        expect(socketRes.success, isFalse);
        expect(socketRes.message, contains('Tidak dapat terhubung'));

        final clientRes = await http.runWithClient(
          () => client.get<void>('/api/health'),
          () => MockClient((_) => throw http.ClientException('reset')),
        );
        expect(clientRes.success, isFalse);
        expect(clientRes.message, 'Gagal menghubungi server.');
      },
    );
  });
}
