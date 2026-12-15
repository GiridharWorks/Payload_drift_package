import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:payload_drift/payload_drift_storage.dart';

class LivePage extends StatefulWidget {
  const LivePage({super.key, this.store});
  final PayloadDrift? store;
  @override
  State<LivePage> createState() => _LivePageState();
}

class _LivePageState extends State<LivePage> {
  final url = TextEditingController(
    text: 'https://jsonplaceholder.typicode.com/posts/1',
  );
  final client = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );
  late final store = widget.store == null
      ? PayloadDrift.initialize(namespace: 'example')
      : Future.value(widget.store!);
  Observation? item;
  bool busy = false;
  String error = '', json = '', label = '';
  @override
  void dispose() {
    client.close(force: true);
    url.dispose();
    super.dispose();
  }

  Future<void> run(
    Future<Observation> Function(PayloadDrift) action, {
    bool reset = false,
  }) async {
    if (busy) return;
    setState(() {
      busy = true;
      error = '';
      if (reset) {
        item = null;
        json = '';
      }
    });
    try {
      final next = await action(await store);
      if (mounted) {
        item = next;
      }
    } catch (e) {
      error = e is DioException
          ? 'Request failed. Check the URL, connection and browser CORS settings.'
          : e is FormatException
          ? 'Expected a valid JSON response and saved schema.'
          : 'Could not update the baseline. Check storage and fetch again.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> load([bool? changed]) => run((drift) async {
    final Object? data;
    final String key;
    if (changed != null) {
      data = changed
          ? {'id': 7, 'balance': '5000'}
          : {'id': 7, 'balance': 5000, 'active': true};
      key = 'GET demo:/accounts/{id} 200';
      label = changed ? 'Simulated change' : 'Original sample';
    } else {
      final uri = Uri.parse(url.text.trim());
      if (!['http', 'https'].contains(uri.scheme) ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty) {
        throw const FormatException();
      }
      final response = await client.getUri<String>(
        uri,
        options: Options(responseType: ResponseType.plain),
      );
      data = jsonDecode(response.data ?? '');
      final path = uri.path.replaceAll(RegExp(r'/[0-9]+(?=/|$)'), '/{id}');
      key = 'GET ${uri.origin}$path ${response.statusCode}';
      label = 'Live response';
    }
    json = const JsonEncoder.withIndent('  ').convert(data);
    return drift.observe(key, data);
  }, reset: true);

  Future<void> confirm(Observation current, [int? version]) async {
    final title = version == null
        ? 'Approve current schema'
        : 'Restore v$version';
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('$title?'),
        content: Text(
          'Save a new baseline for ${current.key}. Prior versions remain in history up to the retention limit.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (ok == true && mounted && current == item) {
      await run(
        (d) =>
            version == null ? d.approve(current) : d.restore(current, version),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = item;
    final report = current?.report;
    return Scaffold(
      appBar: AppBar(title: const Text('Live API & history')),
      body: SafeArea(
        child: SingleChildScrollView(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 940),
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'The first response saves a schema on this device. Fetch the same endpoint again to compare it across sessions.',
                      style: TextStyle(fontSize: 16, height: 1.5),
                    ),
                    const SizedBox(height: 18),
                    TextField(
                      controller: url,
                      enabled: !busy,
                      keyboardType: TextInputType.url,
                      onSubmitted: (_) => load(),
                      decoration: const InputDecoration(
                        labelText: 'GET endpoint',
                        border: OutlineInputBorder(),
                        filled: true,
                        fillColor: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        FilledButton.icon(
                          onPressed: busy ? null : () => load(),
                          icon: const Icon(Icons.send_rounded),
                          label: const Text('Fetch JSON'),
                        ),
                        OutlinedButton(
                          onPressed: busy ? null : () => load(false),
                          child: const Text('Original sample'),
                        ),
                        OutlinedButton(
                          onPressed: busy ? null : () => load(true),
                          child: const Text('Simulate change'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Offline test: select Original sample first, then Simulate change. These share a separate demo baseline.',
                    ),
                    if (busy) const LinearProgressIndicator(),
                    if (error.isNotEmpty)
                      Text(error, style: const TextStyle(color: Colors.red)),
                    if (current != null && report != null) ...[
                      const SizedBox(height: 16),
                      Card(
                        color: Colors.white,
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SelectableText(
                                current.key,
                                style: const TextStyle(fontFamily: 'monospace'),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Baseline v${current.baseline.number} · ${current.learned ? "Saved" : "Loaded"}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Text(
                                report.hasBreaking
                                    ? 'Breaking changes'
                                    : report.changes.isEmpty
                                    ? 'Compatible'
                                    : 'Compatible with additions',
                                style: TextStyle(
                                  fontSize: 21,
                                  fontWeight: FontWeight.bold,
                                  color: report.hasBreaking
                                      ? Colors.red.shade800
                                      : Colors.teal.shade800,
                                ),
                              ),
                              for (final change in report.changes)
                                Text(
                                  change.toString(),
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                  ),
                                ),
                              if (report.changes.isNotEmpty ||
                                  current.candidate.encode() !=
                                      current.baseline.contract.encode())
                                FilledButton(
                                  onPressed: busy
                                      ? null
                                      : () => confirm(current),
                                  child: const Text('Approve current schema'),
                                ),
                              const Divider(height: 30),
                              const Text(
                                'Version history',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                              for (final v in current.history.reversed)
                                ExpansionTile(
                                  tilePadding: EdgeInsets.zero,
                                  title: Text(
                                    'v${v.number} · ${v.createdAt.toLocal().toString().split(".").first}',
                                  ),
                                  children: [
                                    SelectableText(
                                      v.contract.encode(),
                                      style: const TextStyle(
                                        fontFamily: 'monospace',
                                      ),
                                    ),
                                    if (v != current.baseline)
                                      TextButton(
                                        onPressed: busy
                                            ? null
                                            : () => confirm(current, v.number),
                                        child: Text('Restore v${v.number}'),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                    if (json.isNotEmpty)
                      Container(
                        margin: const EdgeInsets.only(top: 16),
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: const Color(0xff191d32),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    label,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  onPressed: () => Clipboard.setData(
                                    ClipboardData(text: json),
                                  ),
                                  tooltip: 'Copy JSON',
                                  icon: const Icon(
                                    Icons.copy,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                            SelectableText(
                              json,
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                color: Color(0xffbbd6ff),
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
