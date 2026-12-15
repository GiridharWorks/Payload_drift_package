import 'package:dio/dio.dart';
import 'package:payload_drift/payload_drift_dio.dart';
import 'package:payload_drift/payload_drift_test.dart';
import 'package:test/test.dart';

void main() {
  final values = <Object?>[
    null,
    true,
    2,
    2.5,
    'private',
    {'k': 1},
    [1],
  ];
  for (var depth = 0; depth < 4; depth++) {
    Object? wrap(Object? x) => switch (depth) {
      0 => x,
      1 => {'a': x},
      2 => [x],
      _ => {
        'list': [
          {'a': x},
        ],
      },
    };
    for (var i = 0; i < values.length; i++) {
      final c = Contract.decode(Contract.learn(wrap(values[i])).encode());
      for (var j = 0; j < values.length; j++) {
        test('shape $depth type $i to $j', () {
          final report = c.check(wrap(values[j]));
          expect(report.hasBreaking, i != 0 && i != j);
          expect(report.changes.isEmpty, i == j);
        });
      }
    }
  }
  test('multiple observations', () {
    final c = Contract.learn({'a': 1, 'b': true}).include({'a': null});
    expect({'a': null}, matchesContract(c));
    expect({'a': 1}, matchesContract(c));
    expect(c.check({}).hasBreaking, isTrue);
    expect(c.check({'a': 'bad'}).hasBreaking, isTrue);
  });
  test('mixed list detects omissions', () {
    final c = Contract.learn([
      {'a': 1},
    ]);
    expect(
      c.check([
        {'a': 2},
        <String, dynamic>{},
      ]).hasBreaking,
      isTrue,
    );
    expect([], matchesContract(c));
    expect([1], matchesContract(Contract.learn([])));
  });
  test('policy', () {
    final c = Contract.learn({'a': 1, 'b': 'private'});
    expect(c.encode(), isNot(contains('private')));
    expect(
      c
          .check({'a': 1.5}, allowNumericChanges: true, ignore: {r'$.b'})
          .hasBreaking,
      isFalse,
    );
    expect(
      c.check({'a': 2, 'b': 'ok', 'c': 1}).changes.single.severity,
      Severity.info,
    );
    expect(() => Contract.decode('{}'), throwsFormatException);
  });
  test('Dio groups by template and status and preserves response', () async {
    final dio = Dio();
    final body = {'value': 1};
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) => h.resolve(
          Response(requestOptions: o, data: body, statusCode: 200),
          true,
        ),
      ),
    );
    final learn = PayloadDriftInterceptor(
      mode: DriftMode.learn,
      route: (_) => '/users/{id}',
      onReport: (_, _) => fail('unexpected'),
    );
    dio.interceptors.add(learn);
    expect((await dio.get('/users/1')).data, same(body));
    expect(learn.contracts.keys.single, 'GET /users/{id} 200');
    dio.interceptors.remove(learn);
    DriftReport? seen;
    dio.interceptors.add(
      PayloadDriftInterceptor(
        mode: DriftMode.validate,
        route: (_) => '/users/{id}',
        baselines: learn.contracts,
        onReport: (_, r) => seen = r,
      ),
    );
    body.clear();
    await dio.get('/users/2');
    expect(seen!.hasBreaking, isTrue);
    dio.close();
  });
}
