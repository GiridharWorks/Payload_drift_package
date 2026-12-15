import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:payload_drift/payload_drift_storage.dart';

class Memory implements ContractStorage {
  final entries = <String, String>{};
  @override
  Future<String?> read(String key) async => entries[key];
  @override
  Future<void> write(String key, String value) async {
    entries[key] = value;
  }
}

void main() {
  test('restart, isolation, approval, stale writes and rollback', () async {
    final storage = Memory();
    final first = await PayloadDrift.initialize(storage: storage);
    const key = 'GET /posts 200';
    final a = await first.observe(key, {'name': 'private-value'});
    expect(a.learned, isTrue);
    expect(storage.entries.values.single, isNot(contains('private-value')));
    final next = await PayloadDrift.initialize(
      storage: storage,
      maxVersions: 2,
    );
    final b = await next.observe(key, {'name': 1});
    expect(b.report.hasBreaking, isTrue);
    expect((await next.observe('GET /other 200', {})).learned, isTrue);
    expect((await next.history(key)).length, 1);
    final c = await next.approve(b);
    expect(c.report.hasBreaking, isFalse);
    await expectLater(first.approve(a), throwsStateError);
    final d = await next.restore(c, 1);
    expect(d.history.map((v) => v.number), [2, 3]);
    expect(d.report.hasBreaking, isTrue);
    expect((await first.history(key)).last.number, 3);
  });
  test('concurrent first observations learn once', () async {
    final drift = await PayloadDrift.initialize(storage: Memory());
    final items = await Future.wait([
      drift.observe('a', 1),
      drift.observe('a', 'x'),
    ]);
    expect(items.last.report.hasBreaking, isTrue);
    expect(items.where((x) => x.learned).length, 1);
  });
  test('Dio preserves responses, groups routes and excludes errors', () async {
    final drift = await PayloadDrift.initialize(storage: Memory());
    final dio = Dio();
    final seen = <Observation>[];
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (r, h) => h.resolve(
          Response(
            requestOptions: r,
            statusCode: r.path.endsWith('3') ? 404 : 200,
            headers: Headers.fromMap({
              'content-type': ['application/json'],
            }),
            data: {'id': r.path.endsWith('1') ? 1 : 'x'},
          ),
          true,
        ),
      ),
    );
    dio.interceptors.add(
      drift.interceptor(
        route: (_) => '/posts/{id}',
        onReport: seen.add,
        onError: (e) => fail('$e'),
      ),
    );
    for (var i = 1; i <= 3; i++) {
      await dio.get('https://example.org/posts/$i');
    }
    expect(seen.length, 2);
    expect(seen.last.report.hasBreaking, isTrue);
    dio.close();
  });
}
