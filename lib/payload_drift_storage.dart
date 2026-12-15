import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'payload_drift.dart';
export 'payload_drift.dart';

/// Store one version history per endpoint. Implementations must throw on failure.
abstract interface class ContractStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
}

class SharedPreferencesStorage implements ContractStorage {
  final _preferences = SharedPreferencesAsync();
  @override
  Future<String?> read(String key) => _preferences.getString(key);
  @override
  Future<void> write(String key, String value) =>
      _preferences.setString(key, value);
}

class ContractVersion {
  final int number;
  final DateTime createdAt;
  final Contract contract;
  ContractVersion._(this.number, this.createdAt, this.contract);
  Map<String, Object> _encode() => {
    'version': number,
    'at': createdAt.toIso8601String(),
    'contract': jsonDecode(contract.encode()),
  };
}

class Observation {
  final String key;
  final Contract candidate;
  final List<ContractVersion> history;
  final bool learned;
  ContractVersion get baseline => history.last;
  DriftReport get report => baseline.contract.compare(candidate);
  Observation._(this.key, this.candidate, this.history, this.learned);
}

/// Use a single instance per namespace. Reads the saved history on demand.
class PayloadDrift {
  final ContractStorage storage;
  final String namespace;
  final int maxVersions;
  PayloadDrift._(this.storage, this.namespace, this.maxVersions);
  static Future<PayloadDrift> initialize({
    ContractStorage? storage,
    String namespace = 'default',
    int maxVersions = 20,
  }) async {
    if (maxVersions < 1) throw ArgumentError.value(maxVersions, 'maxVersions');
    return PayloadDrift._(
      storage ?? SharedPreferencesStorage(),
      namespace,
      maxVersions,
    );
  }

  Future<void> _tail = Future.value();
  Future<T> _serial<T>(Future<T> Function() task) {
    final result = _tail.then((_) => task());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }

  String _id(String key) => 'payload_drift.v1.${jsonEncode([namespace, key])}';
  Future<List<ContractVersion>> _read(String key) async {
    final raw = await storage.read(_id(key));
    if (raw == null) return const [];
    final list = jsonDecode(raw) as List;
    if (list.isEmpty) throw const FormatException('Empty history');
    final versions = <ContractVersion>[];
    for (final entry in list) {
      final n = entry['version'] as int;
      if (n < 1 || versions.isNotEmpty && n != versions.last.number + 1) {
        throw const FormatException('Invalid version sequence');
      }
      versions.add(
        ContractVersion._(
          n,
          DateTime.parse(entry['at']),
          Contract.decode(jsonEncode(entry['contract'])),
        ),
      );
    }
    return List.unmodifiable(versions);
  }

  Future<List<ContractVersion>> history(String key) =>
      _serial(() => _read(key));
  Future<List<ContractVersion>> _append(
    String key,
    List<ContractVersion> previous,
    Contract contract,
  ) async {
    final next = [
      ...previous,
      ContractVersion._(
        previous.isEmpty ? 1 : previous.last.number + 1,
        DateTime.now().toUtc(),
        contract,
      ),
    ];
    if (next.length > maxVersions) {
      next.removeRange(0, next.length - maxVersions);
    }
    await storage.write(
      _id(key),
      jsonEncode(next.map((v) => v._encode()).toList()),
    );
    return List.unmodifiable(next);
  }

  /// Pass only successful decoded JSON responses and a stable endpoint key.
  Future<Observation> observe(String key, Object? data) {
    final candidate = Contract.learn(data);
    return _serial(() async {
      final versions = await _read(key);
      return Observation._(
        key,
        candidate,
        versions.isEmpty ? await _append(key, versions, candidate) : versions,
        versions.isEmpty,
      );
    });
  }

  Future<Observation> approve(Observation observation) =>
      _commit(observation, observation.candidate);

  /// Restore by appending a new version, retaining the intervening history.
  Future<Observation> restore(Observation observation, int number) => _commit(
    observation,
    observation.history.firstWhere((v) => v.number == number).contract,
  );
  Future<Observation> _commit(Observation item, Contract contract) =>
      _serial(() async {
        final versions = await _read(item.key);
        if (versions.isEmpty ||
            versions.last.number != item.baseline.number ||
            versions.last.createdAt != item.baseline.createdAt) {
          throw StateError('Baseline changed. Fetch again before approving.');
        }
        return Observation._(
          item.key,
          item.candidate,
          await _append(item.key, versions, contract),
          false,
        );
      });

  /// Only observes 2xx JSON bodies. Supply a route template to group dynamic IDs.
  Interceptor interceptor({
    String Function(RequestOptions)? route,
    void Function(Observation)? onReport,
    required void Function(Object) onError,
  }) => InterceptorsWrapper(
    onResponse: (response, handler) async {
      try {
        final r = response.requestOptions;
        final status = response.statusCode ?? 0;
        final mime =
            response.headers
                .value('content-type')
                ?.split(';')
                .first
                .trim()
                .toLowerCase() ??
            '';
        if (status >= 200 &&
            status < 300 &&
            status != 204 &&
            status != 205 &&
            r.responseType == ResponseType.json &&
            (mime == 'application/json' || mime.endsWith('+json')) &&
            response.data != null) {
          final path = route?.call(r) ?? r.uri.path;
          final key = '${r.method} ${r.uri.origin}$path $status';
          final result = await observe(key, response.data);
          onReport?.call(result);
        }
      } catch (e) {
        onError(e);
      } finally {
        handler.next(response);
      }
    },
  );
}
