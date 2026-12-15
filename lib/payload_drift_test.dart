import 'package:matcher/matcher.dart';
import 'payload_drift.dart';

Matcher matchesContract(Contract contract) => _Compatible(contract);

class _Compatible extends Matcher {
  final Contract contract;
  _Compatible(this.contract);
  @override
  bool matches(Object? item, Map matchState) {
    final report = contract.check(item);
    matchState['report'] = report;
    return !report.hasBreaking;
  }

  @override
  Description describe(Description description) =>
      description.add('matches approved JSON contract');
  @override
  Description describeMismatch(
    Object? item,
    Description mismatchDescription,
    Map matchState,
    bool verbose,
  ) => mismatchDescription.add(matchState['report'].toString());
}
