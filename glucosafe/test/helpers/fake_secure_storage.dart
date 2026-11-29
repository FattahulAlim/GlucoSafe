import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

// Penyimpanan aman tiruan: menggantikan plugin flutter_secure_storage saat test.
class FakeSecureStorage {
  FakeSecureStorage._();

  static const MethodChannel _channel =
      MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

  final Map<String, String> values = {};

  static FakeSecureStorage install() {
    TestWidgetsFlutterBinding.ensureInitialized();
    final fake = FakeSecureStorage._();
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    messenger.setMockMethodCallHandler(_channel, (MethodCall call) async {
      final args = (call.arguments as Map?) ?? const {};
      final key = args['key'] as String?;
      switch (call.method) {
        case 'write':
          fake.values[key!] = args['value'] as String;
          return null;
        case 'read':
          return fake.values[key];
        case 'delete':
          fake.values.remove(key);
          return null;
        case 'deleteAll':
          fake.values.clear();
          return null;
        case 'containsKey':
          return fake.values.containsKey(key);
        case 'readAll':
          return Map<String, String>.from(fake.values);
        default:
          return null;
      }
    });

    addTearDown(() => messenger.setMockMethodCallHandler(_channel, null));
    return fake;
  }
}