import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> useTallScreen(WidgetTester tester, {double width = 400}) async {
  await tester.binding.setSurfaceSize(Size(width, 1000));
  addTearDown(() => tester.binding.setSurfaceSize(null));
}

Future<void> pumpPage(WidgetTester tester, Widget page, {double width = 400}) async {
  await useTallScreen(tester, width: width);
  await tester.pumpWidget(MaterialApp(home: page));
  await tester.pump();
}

Future<void> pumpOnTopOfHome(WidgetTester tester, Widget page, {double width = 400}) async {
  await useTallScreen(tester, width: width);
  await tester.pumpWidget(
    const MaterialApp(home: Scaffold(body: Center(child: Text('Beranda')))),
  );
  Navigator.of(tester.element(find.text('Beranda')))
      .push(MaterialPageRoute<void>(builder: (_) => page));
  await tester.pumpAndSettle();
}

Future<void> fillField(WidgetTester tester, int index, String text) async {
  await tester.enterText(find.byType(TextField).at(index), text);
  await tester.pump();
}

Future<void> tapAndWait(WidgetTester tester, Finder finder) async {
  await tester.tap(finder);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
}