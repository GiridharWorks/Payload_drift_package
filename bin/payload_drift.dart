import 'dart:io';
import 'dart:convert';
import 'package:payload_drift/payload_drift.dart';

void main(List<String> args) {
  try {
    if (args.length < 3 ||
        !['learn', 'check', 'compare'].contains(args.first) ||
        args.first == 'compare' && args.length != 3) {
      throw FormatException(
        'Usage: payload_drift learn|check snapshot.json sample.json [more.json ...] or compare approved.json current.json',
      );
    }
    final file = File(args[1]);
    final inputs = args.skip(2);
    String read(String name) => File(name).readAsStringSync();
    if (args.first == 'learn') {
      Contract? c;
      for (final name in inputs) {
        final sample = jsonDecode(read(name));
        c = c?.include(sample) ?? Contract.learn(sample);
      }
      file.createSync(exclusive: true);
      file.writeAsStringSync('${c!.encode()}\n');
      return;
    }
    final baseline = Contract.decode(file.readAsStringSync());
    for (final name in inputs) {
      final report = args.first == 'compare'
          ? baseline.compare(Contract.decode(read(name)))
          : baseline.check(jsonDecode(read(name)));
      stdout.writeln(report);
      if (report.hasBreaking) exitCode = 1;
    }
  } on FormatException catch (e) {
    stderr.writeln('Invalid input: ${e.message}');
    exitCode = 2;
  } on FileSystemException catch (e) {
    stderr.writeln('File error: ${e.message}');
    exitCode = 2;
  }
}
