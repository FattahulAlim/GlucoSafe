import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:glucosafe/features/screening/presentation/pages/screening_detail_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _secureStorageChannel = MethodChannel(
  'plugins.it_nomads.com/flutter_secure_storage',
);

void main() {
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

  testWidgets('ScreeningDetailPage: loading state saat init', (tester) async {
    final mockClient = MockClient((_) async => http.Response(
          jsonEncode({
            'success': false,
            'message': 'Detail skrining tidak ditemukan.',
          }),
          404,
        ));

    await http.runWithClient(
      () => tester.pumpWidget(
        MaterialApp(
          home: const ScreeningDetailPage(screeningId: 999),
        ),
      ),
      () => mockClient,
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('ScreeningDetailPage: error saat detail tidak ditemukan', (
    tester,
  ) async {
    final mockClient = MockClient((_) async => http.Response(
          jsonEncode({
            'success': false,
            'message': 'Detail skrining tidak ditemukan.',
          }),
          404,
        ));

    await http.runWithClient(
      () => tester.pumpWidget(
        MaterialApp(
          home: const ScreeningDetailPage(screeningId: 999),
        ),
      ),
      () => mockClient,
    );

    await tester.pumpAndSettle();
    expect(find.text('Detail skrining tidak ditemukan.'), findsOneWidget);
    expect(find.text('Coba Lagi'), findsOneWidget);
  });

  testWidgets('ScreeningDetailPage: success state dengan data lengkap', (
    tester,
  ) async {
    final mockClient = MockClient((request) async {
      if (request.url.path.contains('recommendations')) {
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
          headers: {'content-type': 'application/json'},
        );
      }
      final body = {
        'success': true,
        'data': {
          'id': 1,
          'risk_percent': 42.5,
          'risk_label': 'Sedang',
          'bmi': 24.8,
          'height_cm': 170,
          'weight_kg': 70,
          'created_at': '2024-03-15T10:30:00',
          'additional_fields': {'age': 35, 'smoking_history': 'never'},
        },
        'message': 'Detail berhasil diambil.',
      };
      return http.Response(jsonEncode(body), 200);
    });

    await http.runWithClient(
      () => tester.pumpWidget(
        MaterialApp(
          home: const ScreeningDetailPage(screeningId: 1),
        ),
      ),
      () => mockClient,
    );

    await tester.pumpAndSettle();
    expect(find.text('Detail Skrining'), findsOneWidget);
    expect(find.text('42.5%'), findsOneWidget);
    expect(find.text('Risiko Sedang'), findsOneWidget);
  });
}
