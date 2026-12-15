import 'dart:convert';
import 'live.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:payload_drift/payload_drift.dart';

const ink = Color(0xff191d34);
const muted = Color(0xff626a81);
const purple = Color(0xff6346dd);
const border = Color(0xffe1e3ef);
const green = Color(0xff00795d);
const red = Color(0xffc33851);
const mono = TextStyle(fontFamily: 'monospace', fontSize: 14);
const bold = TextStyle(fontWeight: FontWeight.w600);
const approved = {'id': 1042, 'balance': 4200, 'active': true};
const samples = [
  {'id': 1042, 'balance': 5000, 'active': false},
  {'id': 1042, 'balance': 5000, 'active': true, 'currency': 'INR'},
  {'id': 1042, 'balance': '5000'},
];

void main() => runApp(
  MaterialApp(
    title: 'Payload Drift',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: purple,
        surface: Colors.white,
        onSurface: ink,
      ),
      scaffoldBackgroundColor: const Color(0xfff6f7fc),
    ),
    home: const Demo(),
  ),
);

class Demo extends StatefulWidget {
  const Demo({super.key});
  @override
  State<Demo> createState() => _DemoState();
}

class _DemoState extends State<Demo> {
  final baseline = Contract.learn(approved);
  int scenario = 2;

  Widget frame(Widget child) => Center(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 1096),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: child,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final current = samples[scenario];
    final report = baseline.check(current);
    final status = report.hasBreaking
        ? red
        : report.changes.isEmpty
        ? green
        : purple;
    final left = CodePanel(
      title: 'Approved snapshot',
      data: approved,
      changes: report.changes,
      original: true,
    );
    final right = CodePanel(
      title: 'Sample response',
      data: current,
      changes: report.changes,
    );
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          child: Column(
            children: [
              Container(
                color: Colors.white,
                child: frame(
                  SizedBox(
                    height: 72,
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: purple,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.layers_rounded,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 12),
                        const Expanded(
                          child: Text(
                            'Payload Drift',
                            style: TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -.7,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: () => Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const LivePage()),
                          ),
                          child: const Text('Live API'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const Divider(height: 1, color: border),
              frame(
                LayoutBuilder(
                  builder: (context, size) {
                    final narrow = size.maxWidth < 700;
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(height: narrow ? 24 : 38),
                        Text(
                          'Contract playground',
                          style: TextStyle(
                            fontSize: narrow ? 27 : 34,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'Choose a scenario to see how the API response compares with the approved snapshot.',
                          style: TextStyle(
                            color: muted,
                            fontSize: 16,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 26),
                        Wrap(
                          spacing: 20,
                          runSpacing: 16,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          alignment: WrapAlignment.spaceBetween,
                          children: [
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xffd8f6eb),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    'GET',
                                    style: TextStyle(
                                      color: green,
                                      fontWeight: FontWeight.w800,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Text(
                                  '/accounts/{id}',
                                  style: mono.copyWith(
                                    fontWeight: FontWeight.bold,
                                    fontSize: narrow ? 14 : 16,
                                  ),
                                ),
                              ],
                            ),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                for (int i = 0; i < 3; i++)
                                  ChoiceChip(
                                    showCheckmark: false,
                                    selected: i == scenario,
                                    selectedColor: purple,
                                    backgroundColor: Colors.white,
                                    side: BorderSide(
                                      color: i == scenario ? purple : border,
                                    ),
                                    labelStyle: TextStyle(
                                      color: i == scenario ? Colors.white : ink,
                                      fontWeight: FontWeight.w600,
                                    ),
                                    label: Text(
                                      [
                                        'Compatible',
                                        'Added field',
                                        'Breaking',
                                      ][i],
                                    ),
                                    onSelected: (_) =>
                                        setState(() => scenario = i),
                                  ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        if (narrow) ...[
                          left,
                          const SizedBox(height: 14),
                          right,
                        ] else
                          Row(
                            children: [
                              Expanded(child: left),
                              const SizedBox(width: 18),
                              Expanded(child: right),
                            ],
                          ),
                        const SizedBox(height: 22),
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: border),
                          ),
                          child: Column(
                            children: [
                              Padding(
                                padding: const EdgeInsets.all(20),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.all(9),
                                      decoration: BoxDecoration(
                                        color: status.withAlpha(22),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        report.hasBreaking
                                            ? Icons.warning_amber_rounded
                                            : Icons
                                                  .check_circle_outline_rounded,
                                        color: status,
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Text(
                                        report.hasBreaking
                                            ? '${report.changes.length} breaking changes'
                                            : report.changes.isEmpty
                                            ? 'Compatible response'
                                            : 'Compatible · 1 field added',
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          fontSize: 18,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              for (final change in report.changes) ...[
                                const Divider(height: 1, color: border),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 22,
                                    vertical: 16,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        change.message == 'Missing field'
                                            ? Icons.remove_circle_outline
                                            : change.severity == Severity.info
                                            ? Icons.add_circle_outline
                                            : Icons.swap_horiz_rounded,
                                        color: status,
                                        size: 20,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Text(
                                          change.path,
                                          style: mono.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      Flexible(
                                        child: Text(
                                          change.message.replaceAll('->', '→'),
                                          style: TextStyle(
                                            color: status,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 20),
                        const Text(
                          'Local demo  ·  Sample data only',
                          style: TextStyle(color: muted, fontSize: 13),
                        ),
                        const SizedBox(height: 36),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class CodePanel extends StatelessWidget {
  final String title;
  final Map<String, Object> data;
  final List<Change> changes;
  final bool original;
  const CodePanel({
    super.key,
    required this.title,
    required this.data,
    required this.changes,
    this.original = false,
  });

  @override
  Widget build(BuildContext context) {
    final json = const JsonEncoder.withIndent('  ').convert(data);
    final lines = json.split('\n');
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xff191d32),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Container(
            color: const Color(0xff262b44),
            padding: const EdgeInsets.only(left: 18, right: 6),
            height: 54,
            child: Row(
              children: [
                Icon(
                  original
                      ? Icons.bookmark_border_rounded
                      : Icons.data_object_rounded,
                  color: const Color(0xffb4a6ff),
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: bold.copyWith(color: Colors.white, fontSize: 15),
                  ),
                ),
                IconButton(
                  tooltip: 'Copy $title',
                  icon: const Icon(
                    Icons.copy_rounded,
                    size: 18,
                    color: Color(0xffc5cbe1),
                  ),
                  onPressed: () async {
                    await Clipboard.setData(ClipboardData(text: json));
                    if (context.mounted)
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(
                          SnackBar(
                            content: Text('$title copied'),
                            duration: const Duration(seconds: 1),
                          ),
                        );
                  },
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: SelectionArea(
              child: Column(
                children: [for (int i = 0; i < 6; i++) line(i, lines)],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget line(int i, List<String> lines) {
    final field = i > 0 && i <= data.length ? data.keys.elementAt(i - 1) : null;
    final value = data[field];
    final marked = field != null && changes.any((c) => c.path == '\$.$field');
    final added = marked && !original && !approved.containsKey(field);
    final accent = added ? const Color(0xff65e4b9) : const Color(0xffff899f);
    return Container(
      constraints: const BoxConstraints(minHeight: 29),
      decoration: BoxDecoration(
        color: marked ? accent.withAlpha(28) : null,
        border: Border(
          left: BorderSide(
            width: 3,
            color: marked ? accent : Colors.transparent,
          ),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 40,
            child: Center(
              child: Text(
                i < lines.length ? '${i + 1}' : '',
                style: mono.copyWith(
                  color: const Color(0xff8d96b5),
                  fontSize: 12,
                ),
              ),
            ),
          ),
          Expanded(
            child: Text.rich(
              TextSpan(
                style: mono.copyWith(color: Colors.white, height: 1.5),
                children: [
                  if (field == null)
                    TextSpan(text: i < lines.length ? lines[i] : '')
                  else ...[
                    TextSpan(
                      text: '  "$field"',
                      style: const TextStyle(color: Color(0xffb3c3ff)),
                    ),
                    const TextSpan(text: ': '),
                    TextSpan(
                      text: jsonEncode(value),
                      style: TextStyle(
                        color: value is String
                            ? const Color(0xff75e5be)
                            : value is bool
                            ? const Color(0xffd3a7ff)
                            : const Color(0xffffcd89),
                      ),
                    ),
                    if (i < data.length) const TextSpan(text: ','),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
