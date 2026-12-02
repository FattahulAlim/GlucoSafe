import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/core/models/user.dart';
import 'package:glucosafe/core/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _makeJwt(Map<String, dynamic> payload) {
  final header = base64Url.encode(
    utf8.encode(jsonEncode({'alg': 'HS256', 'typ': 'JWT'})),
  );
  final body = base64Url.encode(utf8.encode(jsonEncode(payload)));
  return '$header.$body.signature';
}

void main() {
  test('isTokenExpired mengembalikan false untuk JWT yang masih berlaku', () {
    final now = DateTime.utc(2026, 12, 2, 0, 0, 0);
    final futureExp =
        now.add(const Duration(days: 7)).millisecondsSinceEpoch ~/ 1000;
    final token = _makeJwt({'userId': 1, 'exp': futureExp});

    expect(StorageService.isTokenExpired(token, now: now), isFalse);
  });

  test(
    'isTokenExpired mengembalikan true untuk JWT yang sudah kedaluwarsa',
    () {
      final now = DateTime.utc(2026, 12, 2, 0, 0, 0);
      final pastExp =
          now.subtract(const Duration(seconds: 1)).millisecondsSinceEpoch ~/
          1000;
      final equalExp = now.millisecondsSinceEpoch ~/ 1000;

      expect(
        StorageService.isTokenExpired(
          _makeJwt({'userId': 1, 'exp': pastExp}),
          now: now,
        ),
        isTrue,
      );
      expect(
        StorageService.isTokenExpired(
          _makeJwt({'userId': 1, 'exp': equalExp}),
          now: now,
        ),
        isTrue,
      );
    },
  );

  test('isTokenExpired mengembalikan false untuk token non-JWT atau rusak', () {
    expect(StorageService.isTokenExpired('not-a-jwt'), isFalse);
    expect(StorageService.isTokenExpired('a.!!!.c'), isFalse);
    expect(StorageService.isTokenExpired(_makeJwt({'userId': 1})), isFalse);
  });

  test('userNotifier sinkron saat saveUser, getUser, dan clearAll', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = StorageService();
    storage.userNotifier.value = null;

    const user = User(
      id: 7,
      name: 'Fattah',
      email: 'fattah@example.com',
      photoUrl: '/uploads/avatars/7.png',
    );
    await storage.saveUser(user);
    expect(storage.userNotifier.value?.photoUrl, '/uploads/avatars/7.png');

    storage.userNotifier.value = null;
    final loaded = await storage.getUser();
    expect(loaded?.id, 7);
    expect(storage.userNotifier.value?.photoUrl, '/uploads/avatars/7.png');

    await storage.clearAll();
    expect(storage.userNotifier.value, isNull);
    expect(await storage.getUser(), isNull);
  });
}
