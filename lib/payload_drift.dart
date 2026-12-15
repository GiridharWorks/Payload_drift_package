/// JSON shape inference and compatibility checks.
library;

import 'dart:convert';

typedef _Map = Map<String, dynamic>;

enum Severity { breaking, info }

enum DriftMode { learn, validate }

/// A structural change. No response values are included.
class Change {
  final String path, message;
  final Severity severity;
  const Change(this.path, this.message, [this.severity = Severity.breaking]);
  @override
  String toString() => '${severity.name} $path: $message';
}

class DriftReport {
  final List<Change> changes;
  DriftReport(Iterable<Change> changes) : changes = List.unmodifiable(changes);
  bool get hasBreaking => changes.any((c) => c.severity == Severity.breaking);
  @override
  String toString() => changes.isEmpty ? 'Compatible' : changes.join('\n');
}

String _path(String parent, String key) =>
    RegExp(r'^[a-zA-Z_]\w*$').hasMatch(key)
    ? '$parent.$key'
    : '$parent[${jsonEncode(key)}]';

/// Each node contains the union of observed types. Empty nodes are unknown.
_Map _infer(Object? value) {
  if (value is List) {
    final items = value.map(_infer);
    return {'array': items.fold<_Map>({}, _merge)};
  }
  if (value is Map && value.keys.every((k) => k is String))
    return {
      'object': <String, dynamic>{
        for (final k in value.keys) (k as String): _infer(value[k]),
      },
      'optional': <String>[],
    };
  final type = switch (value) {
    null => 'null',
    bool _ => 'bool',
    int _ => 'int',
    double _ => 'double',
    String _ => 'string',
    _ => throw ArgumentError('Expected decoded JSON'),
  };
  return {type: true};
}

_Map _merge(_Map a, _Map b) {
  final out = {...a, ...b};
  if (a.containsKey('array') && b.containsKey('array'))
    out['array'] = _merge(a['array'], b['array']);
  if (a.containsKey('object') && b.containsKey('object')) {
    final _Map x = a['object'], y = b['object'];
    final keys = {...x.keys, ...y.keys};
    out['object'] = {
      for (final k in keys)
        k: _merge(x[k] ?? <String, dynamic>{}, y[k] ?? <String, dynamic>{}),
    };
    out['optional'] = <String>{
      ...List<String>.from(a['optional']),
      ...List<String>.from(b['optional']),
      ...keys.where((k) => !x.containsKey(k) || !y.containsKey(k)),
    }.toList()..sort();
  }
  return out;
}

void _verify(dynamic node) {
  if (node is! _Map) throw FormatException('Invalid node');
  for (final k in node.keys) {
    final v = node[k];
    switch (k) {
      case 'array':
        _verify(v);
      case 'object':
        if (v is! _Map ||
            node['optional'] is! List ||
            !(node['optional'] as List).every(
              (e) => e is String && v.containsKey(e),
            ))
          throw FormatException('Invalid object');
        v.values.forEach(_verify);
      case 'optional':
        if (!node.containsKey('object'))
          throw FormatException('Missing object');
      default:
        if (!const {'string', 'int', 'double', 'bool', 'null'}.contains(k) ||
            v != true)
          throw FormatException('Invalid type');
    }
  }
}

/// An immutable baseline inferred from one or more decoded JSON responses.
class Contract {
  final _Map _root;
  Contract._(this._root);
  factory Contract.learn(Object? sample) => Contract._(_infer(sample));
  Contract include(Object? sample) => Contract._(_merge(_root, _infer(sample)));
  String encode() => const JsonEncoder.withIndent(
    '  ',
  ).convert({'version': 1, 'schema': _root});
  factory Contract.decode(String source) {
    final data = jsonDecode(source);
    if (data is! _Map || data['version'] != 1)
      throw FormatException('Unsupported snapshot');
    _verify(data['schema']);
    if ((data['schema'] as Map).isEmpty) throw FormatException('Empty root');
    return Contract._(data['schema']);
  }
  DriftReport check(
    Object? value, {
    bool allowNumericChanges = false,
    Set<String> ignore = const {},
  }) => compare(
    Contract.learn(value),
    allowNumericChanges: allowNumericChanges,
    ignore: ignore,
  );
  DriftReport compare(
    Contract current, {
    bool allowNumericChanges = false,
    Set<String> ignore = const {},
  }) {
    final changes = <Change>[];
    void visit(_Map a, _Map b, String p) {
      if (ignore.contains(p) || b.isEmpty) return;
      final expected = a.keys.where((k) => k != 'optional').toSet();
      for (final type in b.keys.where((k) => k != 'optional')) {
        if (!expected.contains(type)) {
          const numbers = {'int', 'double'};
          if (allowNumericChanges &&
              numbers.contains(type) &&
              expected.any(numbers.contains))
            continue;
          final unknown =
              expected.isEmpty ||
              expected.length == 1 && expected.contains('null');
          changes.add(
            Change(
              p,
              '${expected.isEmpty ? "unknown" : expected.join("|")} -> $type',
              unknown ? Severity.info : Severity.breaking,
            ),
          );
        } else if (type == 'array') {
          visit(a[type], b[type], '$p[*]');
        } else if (type == 'object') {
          final _Map x = a[type], y = b[type];
          for (final key in {...x.keys, ...y.keys}) {
            final path = _path(p, key);
            if (ignore.contains(path)) continue;
            if (!x.containsKey(key)) {
              changes.add(Change(path, 'Added field', Severity.info));
            } else {
              if (!a['optional'].contains(key)) {
                if (!y.containsKey(key)) {
                  changes.add(Change(path, 'Missing field'));
                } else if (b['optional'].contains(key)) {
                  changes.add(Change(path, 'Field became optional'));
                }
              }
              if (y.containsKey(key)) visit(x[key], y[key], path);
            }
          }
        }
      }
    }

    visit(_root, current._root, r'$');
    return DriftReport(changes);
  }
}
