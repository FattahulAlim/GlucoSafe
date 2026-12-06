import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/core/services/screening_service.dart';
import 'package:glucosafe/core/services/storage_service.dart';
import 'package:glucosafe/features/screening/domain/screening_form.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _secureStorageChannel = MethodChannel(
  'plugins.it_nomads.com/flutter_secure_storage',
);

void main() {
  final service = ScreeningService();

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

  const completeForm = ScreeningForm(
    sex: 1,
    age: 5,
    heightCm: 168,
    weightKg: 70,
    highBp: 0,
    highChol: 0,
    stroke: 0,
    heartDiseaseOrAttack: 0,
    diffWalk: 0,
    smoker: 0,
    physActivity: 1,
    fruits: 1,
    veggies: 1,
    genHlth: 2,
    mentHlth: 0,
    physHlth: 0,
  );

  test(
    'screening_service.predictScreening mengirim POST dan memetakan hasil sukses',
    () async {
      String? capturedPath;
      String? capturedToken;

      final mockClient = MockClient((request) async {
        capturedPath = request.url.path;
        capturedToken = request.headers['Authorization'];
        return http.Response(
          jsonEncode({
            'success': true,
            'message': 'Prediksi berhasil.',
            'data': {
              'id': 1,
              'risk_percent': 42.5,
              'risk_label': 'Sedang',
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });

      final result = await http.runWithClient(
        () => service.predictScreening(completeForm),
        () => mockClient,
      );

      expect(result.success, isTrue);
      expect(result.message, 'Prediksi berhasil.');
      expect(result.data!.riskLabel, 'Sedang');
      expect(result.data!.riskPercent, 42.5);
      expect(capturedPath, '/api/screenings/predict');
      expect(capturedToken, 'Bearer test-jwt-token-123');
    },
  );

  test(
    'screening_service.predictScreening gagal saat tidak ada token',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_secureStorageChannel, (call) async {
        if (call.method == 'read') return null;
        return null;
      });

      final result = await service.predictScreening(completeForm);

      expect(result.success, isFalse);
      expect(result.message, contains('belum login'));
    },
  );

  test(
    'screening_service.saveScreening mengirim body lengkap termasuk risk_percent dan risk_label',
    () async {
      String? capturedBody;
      final mockClient = MockClient((request) async {
        capturedBody = request.body;
        return http.Response(
          jsonEncode({
            'success': true,
            'message': 'Skrining berhasil disimpan.',
            'data': {'id': 7},
          }),
          201,
        );
      });

      final result = await http.runWithClient(
        () => service.saveScreening(
          form: completeForm,
          riskPercent: 42.5,
          riskLabel: 'Sedang',
        ),
        () => mockClient,
      );

      expect(result.success, isTrue);
      final parsed = jsonDecode(capturedBody!);
      expect(parsed['risk_percent'], 42.5);
      expect(parsed['risk_label'], 'Sedang');
    },
  );

  test(
    'screening_service.getDetail mengirim GET dengan Authorization header',
    () async {
      String? capturedToken;
      final mockClient = MockClient((request) async {
        capturedToken = request.headers['Authorization'];
        return http.Response(
          jsonEncode({
            'success': true,
            'data': {'id': 1},
          }),
          200,
        );
      });

      final result = await http.runWithClient(
        () => service.getDetail(1),
        () => mockClient,
      );

      expect(result.success, isTrue);
      expect(capturedToken, 'Bearer test-jwt-token-123');
    },
  );

  test(
    'screening_service.getRecommendations mengirim GET dan memetakan daftar rekomendasi',
    () async {
      final mockClient = MockClient((request) async {
        expect(request.url.path, '/api/screenings/1/recommendations');
        return http.Response(
          jsonEncode({
            'success': true,
            'data': [
              {
                'category': 'Pemeriksaan',
                'title': 'Segera Konsultasi ke Dokter',
                'description': 'Pemeriksaan lebih lanjut.',
              },
            ],
          }),
          200,
        );
      });

      final result = await http.runWithClient(
        () => service.getRecommendations(1),
        () => mockClient,
      );

      expect(result.success, isTrue);
      expect(result.data, hasLength(1));
      expect(result.data!.single.title, 'Segera Konsultasi ke Dokter');
    },
  );

  test(
    'screening_service.handle error jaringan menjadi ApiResponse gagal',
    () async {
      final mockClient = MockClient(
        (_) async => throw const SocketException('offline'),
      );

      final result = await http.runWithClient(
        () => service.predictScreening(completeForm),
        () => mockClient,
      );

      expect(result.success, isFalse);
      expect(result.message, contains('Tidak dapat terhubung'));
    },
  );
}
