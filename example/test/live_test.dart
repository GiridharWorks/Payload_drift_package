import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:payload_drift/payload_drift_storage.dart';
import 'package:payload_drift_example/live.dart';

class Store implements ContractStorage {
  final entries = <String, String>{};
  @override
  Future<String?> read(String key) async => entries[key];
  @override
  Future<void> write(String key, String value) async {
    entries[key] = value;
  }
}

void main() {
  testWidgets('approve, reopen, restore previous schema', (t) async {
    final storage = Store();
    Future<void> open() async {
      final d = await PayloadDrift.initialize(storage: storage);
      await t.pumpWidget(
        MaterialApp(
          home: LivePage(key: UniqueKey(), store: d),
        ),
      );
      await t.pumpAndSettle();
    }

    Future<void> tap(Finder f) async {
      await t.ensureVisible(f);
      await t.pumpAndSettle();
      await t.tap(f);
      await t.pumpAndSettle();
    }

    await open();
    await tap(find.text('Original sample'));
    await tap(find.text('Simulate change'));
    expect(find.text('Breaking changes'), findsOneWidget);
    await tap(find.text('Approve current schema'));
    await tap(find.text('Confirm'));
    await open();
    await tap(find.text('Original sample'));
    expect(find.text('Baseline v2 · Loaded'), findsOneWidget);
    await tap(find.textContaining('v1 · '));
    await tap(find.text('Restore v1'));
    await tap(find.text('Confirm'));
    expect(find.text('Baseline v3 · Loaded'), findsOneWidget);
    expect(find.text('Compatible'), findsOneWidget);
  });
}
