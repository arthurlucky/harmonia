import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:harmonia/main.dart';

void main() {
  testWidgets('splash page renders the Harmonia wordmark', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const HarmoniaApp());

    expect(find.text('HARMONIA'), findsOneWidget);
    expect(find.text('music, uninterrupted'), findsOneWidget);
    expect(find.byType(Scaffold), findsOneWidget);
  });
}
