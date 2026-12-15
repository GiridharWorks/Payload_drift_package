import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:payload_drift_example/main.dart';

void main() {
  for (final width in [320.0, 390.0, 820.0, 1440.0]) {
    testWidgets('compare all scenarios at $width', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 850);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(const MaterialApp(home: Demo()));
      expect(find.text('2 breaking changes'), findsOneWidget);
      final a = tester.getTopLeft(find.text('Approved snapshot'));
      final b = tester.getTopLeft(find.text('Sample response'));
      expect(width < 740 ? b.dy > a.dy : b.dx > a.dx, isTrue);
      for (final pair in [
        ('Compatible', 'Compatible response'),
        ('Added field', 'Compatible · 1 field added'),
        ('Breaking', '2 breaking changes'),
      ]) {
        await tester.tap(find.text(pair.$1));
        await tester.pumpAndSettle();
        expect(find.text(pair.$2), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    });
  }
}
