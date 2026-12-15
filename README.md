# payload_drift

Detect changes in JSON API responses before they break your Flutter app. Learn a contract from example responses, compare later responses against it, and see which fields changed. You can start without an OpenAPI file.

Suppose yesterday's account response was `{"balance":42,"active":true}`. Today the server returns `{"balance":"42"}`. A client expecting an integer and a required boolean now has two problems. Payload Drift reports both in one check.

```text
breaking $.balance: int -> string
breaking $.active: Missing field
```

Changing the balance from `42` to `99` would pass. The contract describes the **structure and types** of the response. It does not check business values.

[Quick start](#quick-start) · [Flutter example](#flutter-example) · [Installation](#installation) · [Comparison rules](#comparison-rules) · [Persistence](#persistence) · [Dio](#dio) · [CLI and CI](#cli-and-ci) · [Troubleshooting](#troubleshooting)

## Quick start

Use the Flutter SDK with Dart 3.13.4 or a compatible later 3.x release. Run these commands from the package root. The sample files are included in this repository.

```sh
flutter pub get
dart run payload_drift check example/contract.json example/approved_sample.json
dart run payload_drift check example/contract.json example/breaking_sample.json
```

The first check prints `Compatible` and exits with code 0. The second prints the two changes above and intentionally exits with code 1. Neither check modifies the approved contract.

### Choose a workflow

| Goal | Start with | Where the baseline lives |
| --- | --- | --- |
| Explore changes without a backend | [Flutter example](#flutter-example) | Fixed playground fixtures or local preferences |
| Check a decoded response in Dart | [Contract.learn](#learn-and-check-a-contract) | In memory until you serialize it |
| Compare today's response with yesterday's | [PayloadDrift.observe](#persistence) | Local device or browser storage by default |
| Observe network traffic | [Dio](#dio) | Persistent or in memory, depending on the interceptor |
| Share a reviewed contract across a team | [CLI and CI](#cli-and-ci) | A snapshot file you commit to Git |

## Flutter example

From the repository root, start the bundled web app.

```sh
cd example
flutter pub get
flutter run -d chrome --web-port 8540
```

The **Contract playground** uses fixed data. Switch between **Compatible**, **Added field**, and **Breaking** to see the approved snapshot, sample response, and change report. These controls never update your stored contracts.

### Test a change across app restarts

Open **Live API** in the header. The following exercise works offline after the app loads. It assumes the demo endpoint has no saved history yet.

| Step | Action | Expected result |
| --- | --- | --- |
| 1 | Select **Original sample**. | The first observation creates baseline v1. |
| 2 | Select **Simulate change**. | The balance becomes a string and a required field disappears. The baseline stays at v1. |
| 3 | Refresh the page, reopen **Live API**, then select **Simulate change** again. | The app loads v1 and reports the same differences. |
| 4 | Select **Approve current schema** and **Confirm**. | The changed schema becomes v2. |
| 5 | Select **Original sample**. | The original shape is now checked against v2. |
| 6 | Expand v1 in **Version history**, choose **Restore v1**, and confirm. | The app copies the original schema into v3. The original sample is compatible again. |

If you already used the demo, the version numbers may differ. Select the original sample and approve its schema if needed. The two offline buttons share the key `GET demo:/accounts/{id} 200` and never overwrite a live endpoint.

### Check a real API

1. Open **Live API** and select **Fetch JSON** with the prefilled URL `https://jsonplaceholder.typicode.com/posts/1`.
2. Inspect the formatted JSON, endpoint key, and saved schema under **Version history**.
3. Change the last path segment from `1` to `2` and fetch again. The example groups numeric IDs under `GET https://jsonplaceholder.typicode.com/posts/{id} 200`. Different values with the same shape are compatible.
4. Try `https://jsonplaceholder.typicode.com/users/1`. The different route receives its own baseline. Use **Simulate change** for a repeatable breaking change on the same demo route.

The example sends a GET request only when you submit a URL. It displays the response in memory and lets you copy it. Use a public endpoint that allows requests from your browser. Numeric grouping is an example convention. If numeric segments represent distinct resources or API versions, choose explicit templates in your integration.

## Installation

For a Flutter project next to this checkout, add a path dependency to the app's `pubspec.yaml`. Adjust the path relative to that file. The package import name is `payload_drift` even when the checkout folder is named `payload_drift_package`.

```yaml
dependencies:
  flutter:
    sdk: flutter
  payload_drift:
    path: ../payload_drift_package
```

Run `flutter pub get`. If your application imports Dio directly, also run `flutter pub add dio`. The bundled example already points to its parent directory.

| Import under `package:payload_drift/` | Use |
| --- | --- |
| `payload_drift.dart` | Contract inference, comparison, change reports |
| `payload_drift_storage.dart` | Persistent observations, approval, history, custom storage, persistent Dio integration |
| `payload_drift_dio.dart` | In-memory interceptor and exports from the storage library |
| `payload_drift_test.dart` | The `matchesContract` matcher |

The core inference library uses Dart. This package's dependency manifest also requires Flutter, including for dependency resolution before using the CLI.

## Learn and check a contract

Pass **decoded JSON** to `Contract.learn` and `check`. For a raw response string, call `jsonDecode` first. Passing a JSON document as an undecoded string teaches the contract to expect a single string.

```dart
import 'dart:convert';
import 'package:payload_drift/payload_drift.dart';

void main() {
  final approved = Contract.learn({
    'id': 101,
    'balance': 42,
    'note': 'demo',
  }).include({
    'id': 102,
    'balance': 99,
  });

  final today = jsonDecode('{"id":103,"balance":"42","currency":"INR"}');
  final report = approved.check(today);

  for (final change in report.changes) {
    print(change);
  }
  print('Breaking: ${report.hasBreaking}');
}
```

```text
breaking $.balance: int -> string
info $.currency: Added field
Breaking: true
```

`note` is optional because it appeared in only one training object. `include` returns a new contract. Keep its return value. Train with representative successful samples before review. Including a response that contains a regression can teach the contract to accept that regression.

### Save and load a snapshot

```dart
final snapshot = approved.encode();
final restored = Contract.decode(snapshot);
final report = restored.compare(Contract.learn(today));
```

`encode()` returns a JSON string. It performs no disk writes. Use `check` for decoded response values and `compare` for an already inferred contract. Put the approved contract on the left in both cases.

The bundled [contract.json](example/contract.json) was learned from [approved_sample.json](example/approved_sample.json).

```json
{
  "version": 1,
  "schema": {
    "object": {
      "balance": { "int": true },
      "active": { "bool": true }
    },
    "optional": []
  }
}
```

Here `version` identifies the snapshot format. A stored baseline's revision number is tracked separately. The `true` markers identify allowed types and do not represent response values.

## Comparison rules

| Observed difference | Default result |
| --- | --- |
| Value changes but type stays the same | Compatible |
| Required field disappears or becomes optional | Breaking |
| Optional field disappears | Compatible |
| New field appears | Informational |
| A non-nullable field becomes null | Breaking |
| An object becomes an array, or a number becomes a string | Breaking |
| An integer becomes a double or vice versa | Breaking unless numeric changes are allowed |
| A field observed only as null gains a concrete type | Informational |
| An empty training array gains its first item type | Informational |
| A previously populated array becomes empty | No item change reported |

A field can be **required and nullable**. For example, learning both `{"note":"hello"}` and `{"note":null}` allows either value but still requires the key. Include an object without `note` to make it optional.

Arrays combine the shapes of all items. If one object lacks a field, that field becomes optional in the inferred item shape. A path such as `$.items[*].price` describes the item schema across the collection. The report does not identify individual array indexes.

### Adjust comparison policy

```dart
final report = approved.check(
  today,
  allowNumericChanges: true,
  ignore: {r'$.metadata', r'$.items[*].debug'},
);
```

Both `check` and `compare` accept these options. Ignoring an exact reported path skips the entire subtree. Use Dart raw strings for paths containing `$`. Numeric tolerance applies to integers and doubles only. A string such as `"42"` still differs from a number.

`Observation.report` uses the default rules. To apply a custom policy to a saved observation, call `item.baseline.contract.compare(item.candidate, allowNumericChanges: true)`.

## Persistence

Use one `PayloadDrift` instance per namespace. Initialize Flutter bindings before using preferences if you create the instance before `runApp`. In a running Flutter app, you can initialize it in your service setup.

```dart
import 'package:flutter/widgets.dart';
import 'package:payload_drift/payload_drift_storage.dart';

Future<PayloadDrift> openContracts() async {
  WidgetsFlutterBinding.ensureInitialized();
  return PayloadDrift.initialize(
    namespace: 'staging',
    maxVersions: 20,
  );
}

Future<Observation> checkAccount(PayloadDrift drift, Object? decodedBody) async {
  const key = 'GET /accounts/{id} 200';
  final item = await drift.observe(key, decodedBody);
  print('Baseline v${item.baseline.number}');
  print(item.learned ? 'First schema saved' : item.report.toString());
  return item;
}
```

With the direct API, your code decides which responses are eligible for learning. Check the HTTP status and decode the JSON before calling `observe`. Otherwise an error payload could become the first baseline.

### What happens between yesterday and today?

1. **First call** — The library derives a candidate contract, looks up the namespace and endpoint key, and saves v1 if no history exists. The first response is trusted automatically.
2. **App restarts** — A new instance reads the stored history on demand when you call `observe` or `history`. You do not need yesterday's raw response.
3. **Next call** — The newest retained version is compared with the new candidate. Observing a change leaves the current baseline intact.
4. **Review** — Leave the baseline alone to keep seeing the change. Approve only an intentional schema update. Approval replaces the active shape with the candidate from that observation, so review optional fields and variants first.
5. **Rollback** — Restore a retained version to make its schema current again. Restoration appends a revision. It preserves intervening versions up to the retention limit.

### Approval and rollback

The app owns the confirmation UI. Call these functions only after the reviewer accepts the change.

```dart
Future<Observation> approveReviewed(
  PayloadDrift drift,
  Observation current,
) => drift.approve(current);

Future<Observation> restoreReviewed(
  PayloadDrift drift,
  Observation current,
  int versionNumber,
) => drift.restore(current, versionNumber);
```

Keep the returned `Observation` for the next action. A previous observation can become stale after approval or restoration. If you receive a `StateError`, fetch again and review the latest baseline before retrying. Pass a retained version number to `restore`, not a list index.

```dart
final versions = await drift.history('GET /accounts/{id} 200');
for (final version in versions) {
  print('v${version.number} saved at ${version.createdAt.toLocal()}');
}
```

| Property | Meaning |
| --- | --- |
| `item.key` | Endpoint identifier within the namespace |
| `item.learned` | Whether this observation created the first stored version |
| `item.candidate` | Schema inferred from the current response |
| `item.baseline` | Latest version in the returned history |
| `item.history` | Retained versions ordered oldest to newest |
| `item.report` | Differences between the active baseline and candidate |
| `version.contract` | Contract saved in that version |
| `version.createdAt` | Save time, stored in UTC |

### Storage behavior and limits

- The default backend is `SharedPreferencesStorage`, backed by `SharedPreferencesAsync`. The default namespace is `default`. Use separate namespaces for development and staging.
- The default limit is **20 versions per endpoint**. `maxVersions` must be at least 1. Oldest versions are removed on append when the limit is exceeded. Version numbers keep increasing. A limit of 1 leaves no older version to restore.
- Only the first observation, approval, and restoration write history. A series of checks is not a log of every request.
- Storage is local to the device or browser profile. Clearing app data, removing the app, or clearing browser site data can remove baselines. Use Git snapshots for team review and reproducible builds.
- Operations are serialized within one instance. Separate tabs, processes, or instances do not share a write lock. Avoid concurrent writers to the same namespace.
- Versioned histories contain endpoint identifiers, timestamps, field names and type information. Scalar response values are omitted. Dynamic keys, paths and URLs can still reveal identifiers. Avoid sensitive keys, query parameters and credentials in stored endpoint names.

### Custom storage

Implement `ContractStorage` for a different backend. Return null only when the key does not exist. Throw on read or write failures so the library can distinguish a missing baseline from a storage problem. Treat keys and serialized histories as opaque strings.

```dart
class MemoryStorage implements ContractStorage {
  final _entries = <String, String>{};

  @override
  Future<String?> read(String key) async => _entries[key];

  @override
  Future<void> write(String key, String value) async {
    _entries[key] = value;
  }
}
```

Pass `storage: MemoryStorage()` to `PayloadDrift.initialize` for an isolated test. This adapter loses its contents when the process exits. Use the default backend for local persistence.

## Dio

### Persistent interceptor

Choose this integration when the first successful response should create a local baseline automatically. The following client is dedicated to a single route family.

```dart
import 'package:dio/dio.dart';
import 'package:payload_drift/payload_drift_storage.dart';

Future<void> fetchPost(PayloadDrift drift) async {
  final dio = Dio(baseUrl: 'https://jsonplaceholder.typicode.com');
  dio.interceptors.add(drift.interceptor(
    route: (_) => '/posts/{id}',
    onReport: (item) {
      print('${item.key} · v${item.baseline.number}');
      print(item.report);
      // Keep item in your review UI if you want to approve it later.
    },
    onError: (error) => print('Contract observation failed: $error'),
  ));

  try {
    await dio.get('/posts/1');
    await dio.get('/posts/2');
  } finally {
    dio.close();
  }
}
```

Both calls use `GET https://jsonplaceholder.typicode.com/posts/{id} 200`. For a client serving several endpoints, calculate the template per request. One option is to pass `Options(extra: {'template': '/posts/{id}'})` to Dio and use `route: (r) => r.extra['template'] as String`. Supply that extra on every request using this callback.

When `route` is omitted, the interceptor uses the literal URI path. Query strings are excluded. If a query selects a different response shape, distinguish the variants with stable labels. The persistent interceptor does not automatically replace numeric segments. That convention belongs to the example app.

The persistent interceptor observes a response only when all these conditions hold.

- The HTTP status is 2xx, excluding 204 and 205.
- The request uses `ResponseType.json`.
- The content type is `application/json` or ends in `+json`, ignoring parameters.
- The decoded response body is non-null.

The interceptor awaits observation before forwarding the original response. A breaking report does not reject it. Observation errors go to the required `onError` callback. Keep callbacks non-throwing. Use a test assertion or the CLI to fail a build on drift.

### In-memory interceptor

Choose `PayloadDriftInterceptor` when your tests or application already own the approved snapshots. It can also learn from a set of responses without writing preferences.

```dart
import 'package:dio/dio.dart';
import 'package:payload_drift/payload_drift_dio.dart';

PayloadDriftInterceptor attachValidator(Dio dio, Contract approved) {
  final observer = PayloadDriftInterceptor(
    mode: DriftMode.validate,
    route: (_) => '/posts/{id}',
    baselines: {'GET /posts/{id} 200': approved},
    onReport: (key, report) => print('$key $report'),
  );
  dio.interceptors.add(observer);
  return observer;
}
```

| Behavior | `drift.interceptor()` | `PayloadDriftInterceptor` |
| --- | --- | --- |
| Key | Method, origin, path or template, status | Method, supplied route, status |
| Missing baseline | Saves the first eligible response | Validation reports a breaking change |
| Learning | First observation only | `DriftMode.learn` merges each observed sample |
| Error responses | Skipped | JSON-mode error responses with a Dio response are observed by status |
| Storage | Preferences or injected backend | In-memory map, exposed through `observer.contracts` |

In learning mode, export each map entry with `contract.encode()`. Review snapshots before loading them with `Contract.decode` in validation mode. Learning mode updates the map without calling `onReport`.

## CLI and CI

Run these commands from the package root. Each input file should contain one JSON document.

| Command | Purpose |
| --- | --- |
| `learn OUTPUT SAMPLE [MORE_SAMPLES...]` | Infer one snapshot from one or more response files |
| `check APPROVED SAMPLE [MORE_SAMPLES...]` | Check each raw response independently against a snapshot |
| `compare APPROVED CURRENT` | Compare two encoded snapshots in that order |

```sh
dart run payload_drift learn candidate.json example/approved_sample.json
dart run payload_drift compare example/contract.json candidate.json
dart run payload_drift check example/contract.json example/approved_sample.json
```

`learn` creates a new file and refuses to overwrite an existing one. Use a fresh candidate filename on subsequent runs. The output directory must already exist. Passing several samples to `learn` merges the shapes, whereas passing several samples to `check` tests them separately.

| Exit code | Meaning |
| --- | --- |
| 0 | Success, including compatible changes and informational additions |
| 1 | At least one breaking change |
| 2 | Usage error, invalid JSON or snapshot format, or file operation failure |

### Team review workflow

1. Collect representative, sanitized successful responses for each route and status.
2. Run `learn` to create a candidate. Review optional fields, nullability, arrays and any sensitive field names.
3. Commit the approved snapshot alongside the consumer. Keep raw customer responses out of the repository.
4. In CI, supply fresh fixtures or snapshots from your integration tests and run `check` or `compare`. The CLI reads files and makes no network requests.
5. When a change is intentional, update the consumer and review the replacement snapshot in the same pull request.

The [included workflow](.github/workflows/ci.yml) runs a sample check. Checking a fixed fixture verifies the tool and fixture. Detecting a live backend change requires a current response from that backend.

## Testing

Use the matcher in Flutter tests. Informational additions pass. To reject additions too, assert that `approved.check(response).changes` is empty.

```dart
import 'package:flutter_test/flutter_test.dart';
import 'package:payload_drift/payload_drift.dart';
import 'package:payload_drift/payload_drift_test.dart';

void main() {
  test('the account response remains compatible', () {
    final approved = Contract.learn({'balance': 42, 'active': true});
    final response = {'balance': 99, 'active': false};
    expect(response, matchesContract(approved));
  });
}
```

Run the package suite and bundled example tests separately.

```sh
flutter test
cd example
flutter pub get
flutter test
flutter build web
```

See [storage tests](test/storage_test.dart) for stale approvals, retention, endpoint isolation and Dio filtering. The [example test](example/test/live_test.dart) exercises approval, reopening and rollback with injected storage. Use the browser restart exercise above to verify actual device storage.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| A refresh seems to erase history | Open Live API and fetch the same endpoint again. Use the same namespace, browser profile, protocol, host and port. The playground is independent. |
| Every ID creates a new baseline | Supply a route template. Check method, origin and HTTP status as well. |
| A changed endpoint says it just learned v1 | Inspect the key. A new route, environment or status may have selected a different history. |
| No persistent Dio report appears | Check the status code, content type, response type and decoded body. Check the `onError` callback for storage failures. |
| Browser fetch fails | Verify the endpoint returns JSON and permits requests from the example origin. Check network access and CORS configuration. |
| An expected field is treated as optional | Review the training objects and every array item for an omitted key. |
| An approval fails after another update | Fetch again and review the current revision. Only retained versions can be restored. |
| CLI reports a file error during learning | Choose a new output filename and confirm its parent directory exists and is writable. |

## Limits

Inference covers only the samples supplied. It cannot establish permitted string formats, numeric ranges, business rules, field relationships or array ordering. Integer and double distinctions depend on the decoding runtime. A compatible report means the observed structure satisfies the current rules.

Large responses require traversal of the decoded data. Profile realistic payloads before enabling interception broadly. Test frameworks can print actual values on failure, and the example displays raw response bodies. Use synthetic or sanitized samples when sharing output.

