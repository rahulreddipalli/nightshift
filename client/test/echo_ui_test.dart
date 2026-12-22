// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';
import 'package:nightshift/main.dart';

void main() {
  testWidgets('Echo supports offline testing without Origin', (tester) async {
    // Simulate fresh secure storage for native widget tests.
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.it_nomads.flutter_secure_storage'),
      (call) async => null,
    );
    await tester.pumpWidget(const EchoApp());
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('DEMO'), findsOneWidget);
    expect(find.text('Afterlight'), findsWidgets);
    await tester.enterText(find.byType(TextField).first, 'Glass');
    await tester.pump();
    expect(find.text('Glass Sea'), findsOneWidget);
    expect(find.text('Afterlight'), findsNothing);
  });
}
