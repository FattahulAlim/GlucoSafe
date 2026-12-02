import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glucosafe/features/screening/domain/screening_form.dart';
import 'package:http/http.dart' as http;

import 'http_mock.dart';

const completeForm = ScreeningForm(
  sex: 0,
  age: 2,
  heightCm: 168,
  weightKg: 70,
  highBp: 1,
  highChol: 0,
  stroke: 1,
  heartDiseaseOrAttack: 0,
  diffWalk: 1,
  smoker: 0,
  physActivity: 1,
  fruits: 1,
  veggies: 0,
);

final fullForm = completeForm.copyWith(genHlth: 2, mentHlth: 3, physHlth: 2);

Map<String, dynamic> expectedBackendBody() => {
      'sex': 0,
      'age': 2,
      'height_cm': 168,
      'weight_kg': 70,
      'high_bp': 1,
      'high_chol': 0,
      'stroke': 1,
      'heart_disease': 0,
      'diff_walk': 1,
      'smoker': 0,
      'phys_activity': 1,
      'fruits': 1,
      'veggies': 0,
      'gen_hlth': 2,
      'ment_hlth': 3,
      'phys_hlth': 2,
    };

Map<String, dynamic> predictJson({double risk = 72.4, String label = 'Tinggi'}) => {
      'risk_percent': risk,
      'risk_label': label,
      'bmi': 24.8,
      'recommendations': [
        {'category': 'Nutrisi', 'title': 'Kurangi gula', 'description': 'Batasi minuman manis.'},
        {'category': 'Pemeriksaan', 'title': 'Cek gula darah', 'description': 'Periksa secara berkala.'},
      ],
    };

http.Response okPredict(http.Request request) =>
    jsonResponse({'success': true, 'message': 'ok', 'data': predictJson()});

Future<void> tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pump();
}

Future<void> answerAll(WidgetTester tester, List<String> answers) async {
  for (var i = 0; i < answers.length; i++) {
    await tapVisible(tester, find.text(answers[i]).at(i));
  }
}

Future<void> pickOption(WidgetTester tester, String hint, String option) async {
  final dropdown = find.ancestor(
    of: find.text(hint),
    matching: find.byType(DropdownButtonFormField<int>),
  );
  await tester.ensureVisible(dropdown);
  await tester.pump();
  await tester.tap(dropdown);
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

Future<void> fillBody(
  WidgetTester tester, {
  String height = '168',
  String weight = '70',
}) async {
  await tester.enterText(find.byType(TextField).at(0), height);
  await tester.pump();
  await tester.enterText(find.byType(TextField).at(1), weight);
  await tester.pump();
}