import 'package:dio/dio.dart';

import 'payload_drift.dart';
export 'payload_drift_storage.dart';

/// Observes decoded responses. Provide a stable route template without IDs.
class PayloadDriftInterceptor extends Interceptor {
  final DriftMode mode;
  final String Function(RequestOptions) route;
  final void Function(String, DriftReport) onReport;
  final Map<String, Contract> _contracts;
  Map<String, Contract> get contracts => Map.unmodifiable(_contracts);
  PayloadDriftInterceptor({
    required this.mode,
    required this.route,
    required this.onReport,
    Map<String, Contract> baselines = const {},
  }) : _contracts = Map.of(baselines);
  void _observe(Response response) {
    final request = response.requestOptions;
    if (request.responseType != ResponseType.json) return;
    final key = '${request.method} ${route(request)} ${response.statusCode}';
    final previous = _contracts[key];
    if (mode == DriftMode.learn) {
      _contracts[key] =
          previous?.include(response.data) ?? Contract.learn(response.data);
    } else {
      onReport(
        key,
        previous?.check(response.data) ??
            DriftReport([const Change(r'$', 'No approved contract')]),
      );
    }
  }

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) {
    try {
      _observe(response);
    } finally {
      handler.next(response);
    }
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    try {
      if (err.response != null) _observe(err.response!);
    } finally {
      handler.next(err);
    }
  }
}
