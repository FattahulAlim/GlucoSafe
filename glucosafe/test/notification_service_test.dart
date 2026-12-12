import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/core/services/notification_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _secureStorageChannel = MethodChannel(
  'plugins.it_nomads.com/flutter_secure_storage',
);

void main() {
  final service = NotificationService();

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorageChannel, (call) async {
          if (call.method == 'read') return 'test-jwt-token-123';
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_secureStorageChannel, null);
  });

  test(
    'notification_service: syncTokenWithBackend skip saat tidak login',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_secureStorageChannel, (call) async {
            if (call.method == 'read') return null;
            return null;
          });

      final mockClient = MockClient((request) async {
        throw Exception('Tidak boleh dikirim saat belum login.');
      });

      await http.runWithClient(
        () => service.syncTokenWithBackend(fcmToken: 'fcm-token-123'),
        () => mockClient,
      );

      // Tidak diproses karena token storage null.
    },
  );

  test(
    'notification_service: syncTokenWithBackend mengirim fcm token ke backend',
    () async {
      final capturedRequests = <http.Request>[];
      final mockClient = MockClient((request) async {
        capturedRequests.add(request);
        return http.Response(
          '{"success": true, "message": "Token FCM berhasil disimpan."}',
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      await http.runWithClient(
        () => service.syncTokenWithBackend(fcmToken: 'fcm-token-abc'),
        () => mockClient,
      );

      expect(capturedRequests, hasLength(1));
      expect(capturedRequests.first.url.path, '/api/users/fcm-token');
      expect(capturedRequests.first.method, 'POST');
      expect(capturedRequests.first.headers['Authorization'], isNotNull);
      final body = jsonDecode(capturedRequests.first.body);
      expect(body['fcm_token'], 'fcm-token-abc');
    },
  );

  test(
    'notification_service: getToken mengembalikan null saat error',
    () async {
      final token = await service.getToken();
      expect(token, isNull);
    },
  );
}
