import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/core/services/storage_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'helpers/fake_secure_storage.dart';

void main() {
  late FakeSecureStorage secure;
  final storage = StorageService();

  setUp(() {
    secure = FakeSecureStorage.install();
    SharedPreferences.setMockInitialValues({});
  });

  test('token disimpan dan dibaca kembali, pengguna dianggap sudah login', () async {
    await storage.saveToken('token-abc');

    expect(secure.values['auth_token'], 'token-abc');
    expect(await storage.getToken(), 'token-abc');
    expect(await storage.isLoggedIn(), isTrue);
  });

  test('tanpa token atau dengan token kosong, pengguna dianggap belum login', () async {
    expect(await storage.getToken(), isNull);
    expect(await storage.isLoggedIn(), isFalse);

    await storage.saveToken('');
    expect(await storage.isLoggedIn(), isFalse);
  });

  test('clearAll menghapus token dan data pengguna', () async {
    SharedPreferences.setMockInitialValues({'user_data': '{"id":1}'});
    secure.values['auth_token'] = 'token-abc';

    await storage.clearAll();

    final prefs = await SharedPreferences.getInstance();
    expect(secure.values, isEmpty);
    expect(prefs.getString('user_data'), isNull);
    expect(await storage.isLoggedIn(), isFalse);
  });

  test('getUser mengembalikan null jika belum ada data pengguna', () async {
    expect(await storage.getUser(), isNull);
  });
}