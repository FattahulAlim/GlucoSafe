import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/core/models/api_response.dart';
import 'package:glucosafe/core/services/screening_service.dart';
import 'package:glucosafe/features/screening/domain/screening_form.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'helpers/fake_secure_storage.dart';

const completeForm = ScreeningForm(
  sex: 1,
  age: 6,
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
  mentHlth: 3,
  physHlth: 2,
);

http.Response jsonResponse(Object body, [int status = 200]) => http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );

void main() {
  late FakeSecureStorage secure;
  final service = ScreeningService();

  setUp(() {
    secure = FakeSecureStorage.install();
  });

  void login() => secure.values['auth_token'] = 'token-test';

  /// Menjalankan [body] dengan klien HTTP tiruan; semua permintaan dicatat di [requests].
  Future<T> withClient<T>(
    List<http.Request> requests,
    http.Response Function(http.Request request) respond,
    Future<T> Function() body,
  ) {
    return http.runWithClient(
      body,
      () => MockClient((request) async {
        requests.add(request);
        return respond(request);
      }),
    );
  }

  test('semua metode menolak pengguna yang belum login tanpa memanggil server', () async {
    final requests = <http.Request>[];

    final results = await withClient(
      requests,
      (r) => jsonResponse({'success': true, 'message': 'ok'}),
      () async => <ApiResponse<Object?>>[
        await service.predictScreening(completeForm),
        await service.saveScreening(form: completeForm),
        await service.submitScreening(completeForm),
        await service.getHistory(),
        await service.getDetail(1),
        await service.getRecommendations(1),
      ],
    );

    for (final res in results) {
      expect(res.success, isFalse);
      expect(res.message, startsWith('Pengguna belum login'));
    }
    expect(requests, isEmpty);
  });

  test('predictScreening: isian belum lengkap gagal tanpa memanggil server', () async {
    login();
    final requests = <http.Request>[];

    final res = await withClient(
      requests,
      (r) => jsonResponse({'success': true, 'message': 'ok'}),
      () => service.predictScreening(const ScreeningForm()),
    );

    expect(res.success, isFalse);
    expect(res.message, startsWith('Gagal memproses prediksi:'));
    expect(requests, isEmpty);
  });

  test('predictScreening: mengirim isian ke /predict dengan token lalu mengurai hasil', () async {
    login();
    final requests = <http.Request>[];

    final res = await withClient(
      requests,
      (r) => jsonResponse({
        'success': true,
        'message': 'ok',
        'data': {
          'risk_percent': 34.0,
          'risk_label': 'Sedang',
          'bmi': 24.8,
          'recommendations': [],
        },
      }),
      () => service.predictScreening(completeForm),
    );

    expect(res.success, isTrue);
    expect(res.data!.riskPercent, 34.0);
    expect(res.data!.riskLabel, 'Sedang');

    final request = requests.single;
    expect(request.method, 'POST');
    expect(request.url.path, '/api/screenings/predict');
    expect(request.headers['Authorization'], 'Bearer token-test');
    expect(jsonDecode(request.body), completeForm.toBackendJson());
  });

  test('predictScreening: kegagalan layanan prediksi (502) diteruskan apa adanya', () async {
    login();
    const message = 'Layanan prediksi tidak tersedia saat ini. Coba beberapa saat lagi.';

    final res = await withClient(
      <http.Request>[],
      (r) => jsonResponse({'success': false, 'message': message}, 502),
      () => service.predictScreening(completeForm),
    );

    expect(res.success, isFalse);
    expect(res.message, message);
  });

  test('predictScreening: jaringan putus memberi pesan ramah', () async {
    login();

    final res = await withClient(
      <http.Request>[],
      (r) => throw const SocketException('putus'),
      () => service.predictScreening(completeForm),
    );

    expect(res.success, isFalse);
    expect(res.message, startsWith('Tidak dapat terhubung ke server'));
  });

  test('saveScreening: menyertakan risk_percent dan risk_label bila diberikan', () async {
    login();
    final requests = <http.Request>[];

    final res = await withClient(
      requests,
      (r) => jsonResponse({
        'success': true,
        'message': 'tersimpan',
        'data': {'id': 9, 'risk_percent': 34.0, 'risk_label': 'Sedang'},
      }, 201),
      () => service.saveScreening(
        form: completeForm,
        riskPercent: 34.0,
        riskLabel: 'Sedang',
      ),
    );

    expect(res.success, isTrue);
    expect(res.data!.id, 9);

    final request = requests.single;
    expect(request.method, 'POST');
    expect(request.url.path, '/api/screenings');
    final body = jsonDecode(request.body) as Map<String, dynamic>;
    expect(body['risk_percent'], 34.0);
    expect(body['risk_label'], 'Sedang');
    expect(body['height_cm'], 168.0);
  });

  test('saveScreening dan submitScreening: tanpa nilai risiko, kuncinya tidak dikirim', () async {
    login();
    final requests = <http.Request>[];

    await withClient(
      requests,
      (r) => jsonResponse({'success': true, 'message': 'ok', 'data': {'id': 1}}, 201),
      () async {
        await service.saveScreening(form: completeForm);
        await service.submitScreening(completeForm);
      },
    );

    expect(requests, hasLength(2));
    for (final request in requests) {
      expect(request.url.path, '/api/screenings');
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body.containsKey('risk_percent'), isFalse);
      expect(body.containsKey('risk_label'), isFalse);
    }
  });

  test('getHistory: mengurai daftar riwayat', () async {
    login();
    final requests = <http.Request>[];

    final res = await withClient(
      requests,
      (r) => jsonResponse({
        'success': true,
        'message': 'ok',
        'data': [
          {'id': 2, 'risk_percent': 28.0, 'risk_label': 'Rendah'},
          {'id': 1, 'risk_percent': 36.0, 'risk_label': 'Sedang'},
        ],
      }),
      () => service.getHistory(),
    );

    expect(res.success, isTrue);
    expect(res.data, hasLength(2));
    expect(res.data!.first.id, 2);
    expect(requests.single.method, 'GET');
    expect(requests.single.url.path, '/api/screenings');
  });

  test('getHistory: data yang bukan daftar menghasilkan daftar kosong', () async {
    login();

    final res = await withClient(
      <http.Request>[],
      (r) => jsonResponse({
        'success': true,
        'message': 'ok',
        'data': {'tidak': 'daftar'},
      }),
      () => service.getHistory(),
    );

    expect(res.success, isTrue);
    expect(res.data, isEmpty);
  });

  test('getDetail: memanggil alamat dengan id skrining', () async {
    login();
    final requests = <http.Request>[];

    final res = await withClient(
      requests,
      (r) => jsonResponse({
        'success': true,
        'message': 'ok',
        'data': {'id': 7, 'risk_percent': 41.0, 'risk_label': 'Sedang'},
      }),
      () => service.getDetail(7),
    );

    expect(res.data!.id, 7);
    expect(requests.single.url.path, '/api/screenings/7');
  });

  test('getRecommendations: memanggil alamat rekomendasi dan menerima daftar kosong', () async {
    login();
    final requests = <http.Request>[];

    final res = await withClient(
      requests,
      (r) => jsonResponse({'success': true, 'message': 'ok', 'data': []}),
      () => service.getRecommendations(7),
    );

    expect(res.success, isTrue);
    expect(res.data, isEmpty);
    expect(requests.single.url.path, '/api/screenings/7/recommendations');
  });

  test('getRecommendations: data yang bukan daftar dianggap gagal', () async {
    login();

    final res = await withClient(
      <http.Request>[],
      (r) => jsonResponse({
        'success': true,
        'message': 'ok',
        'data': {'tidak': 'daftar'},
      }),
      () => service.getRecommendations(7),
    );

    expect(res.success, isFalse);
  });
}