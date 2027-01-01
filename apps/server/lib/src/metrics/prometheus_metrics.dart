import 'dart:io';

/// Zero-dependency Prometheus Text Exposition Format 0.0.4 metrics registry
/// tracking HTTP traffic, latency histograms, rate-limit blocks, WebSockets & transcode jobs.
class PrometheusMetrics {
  PrometheusMetrics({
    this.activeWsConnectionsProvider,
    DateTime? startedAt,
  }) : _startedAt = (startedAt ?? DateTime.now()).toUtc();

  final int Function()? activeWsConnectionsProvider;
  final DateTime _startedAt;

  static const List<double> latencyBucketsMs = [5, 15, 50, 100, 250, 500, 1000];

  final Map<String, int> _httpRequests = <String, int>{};
  final List<int> _latencyBucketCounts =
      List<int>.filled(latencyBucketsMs.length + 1, 0);
  double _latencySumMs = 0;
  int _latencyTotalCount = 0;
  int _rateLimitBlockedTotal = 0;
  final Map<String, int> _transcodeJobs = <String, int>{};

  static final RegExp _idSegmentPattern = RegExp(
    r'/(usr|trk|pl|room|ord|wp|ses|sh|art|alb)_[a-zA-Z0-9_-]+',
  );

  /// Normalizes high-cardinality resource IDs to `:id` to keep Prometheus series bounded.
  static String normalizeRoute(String rawPath) {
    final cleaned = rawPath.startsWith('/') ? rawPath : '/$rawPath';
    return cleaned.replaceAllMapped(_idSegmentPattern, (m) => '/:${m.group(1)}_id');
  }

  void recordHttpRequest({
    required String method,
    required String path,
    required int statusCode,
    required double durationMs,
  }) {
    final route = normalizeRoute(path);
    final key = '${method.toUpperCase()}|$route|$statusCode';
    _httpRequests[key] = (_httpRequests[key] ?? 0) + 1;

    _latencySumMs += durationMs;
    _latencyTotalCount++;
    for (var i = 0; i < latencyBucketsMs.length; i++) {
      if (durationMs <= latencyBucketsMs[i]) {
        _latencyBucketCounts[i]++;
      }
    }
    _latencyBucketCounts[latencyBucketsMs.length]++;

    if (statusCode == 429) {
      _rateLimitBlockedTotal++;
    }
  }

  void recordTranscodeJob(String status) {
    final safe = status.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_');
    _transcodeJobs[safe] = (_transcodeJobs[safe] ?? 0) + 1;
  }

  /// Renders all metrics in Prometheus 0.0.4 text format.
  String renderPrometheusText() {
    final buf = StringBuffer();
    final uptimeSec = DateTime.now().toUtc().difference(_startedAt).inSeconds;
    final wsActive = activeWsConnectionsProvider?.call() ?? 0;
    final rssBytes = ProcessInfo.currentRss;

    buf.writeln('# HELP dream_process_uptime_seconds Server process uptime in seconds.');
    buf.writeln('# TYPE dream_process_uptime_seconds gauge');
    buf.writeln('dream_process_uptime_seconds $uptimeSec');

    buf.writeln('# HELP dream_process_rss_bytes Resident Set Size memory usage in bytes.');
    buf.writeln('# TYPE dream_process_rss_bytes gauge');
    buf.writeln('dream_process_rss_bytes $rssBytes');

    buf.writeln('# HELP dream_ws_active_connections Active real-time Listen Together WebSocket connections.');
    buf.writeln('# TYPE dream_ws_active_connections gauge');
    buf.writeln('dream_ws_active_connections $wsActive');

    buf.writeln('# HELP dream_rate_limit_blocked_total Total HTTP requests rejected with 429.');
    buf.writeln('# TYPE dream_rate_limit_blocked_total counter');
    buf.writeln('dream_rate_limit_blocked_total $_rateLimitBlockedTotal');

    buf.writeln('# HELP dream_http_requests_total Total HTTP requests processed by method, route, and status.');
    buf.writeln('# TYPE dream_http_requests_total counter');
    final sortedKeys = _httpRequests.keys.toList()..sort();
    for (final k in sortedKeys) {
      final parts = k.split('|');
      buf.writeln(
        'dream_http_requests_total{method="${parts[0]}",route="${parts[1]}",status="${parts[2]}"} ${_httpRequests[k]}',
      );
    }

    buf.writeln('# HELP dream_http_request_duration_ms HTTP request latency histogram in milliseconds.');
    buf.writeln('# TYPE dream_http_request_duration_ms histogram');
    for (var i = 0; i < latencyBucketsMs.length; i++) {
      buf.writeln(
        'dream_http_request_duration_ms_bucket{le="${latencyBucketsMs[i].toInt()}"} ${_latencyBucketCounts[i]}',
      );
    }
    buf.writeln(
      'dream_http_request_duration_ms_bucket{le="+Inf"} ${_latencyBucketCounts[latencyBucketsMs.length]}',
    );
    buf.writeln('dream_http_request_duration_ms_sum ${_latencySumMs.toStringAsFixed(2)}');
    buf.writeln('dream_http_request_duration_ms_count $_latencyTotalCount');

    if (_transcodeJobs.isNotEmpty) {
      buf.writeln('# HELP dream_transcode_jobs_total Background FFmpeg transcode jobs by outcome.');
      buf.writeln('# TYPE dream_transcode_jobs_total counter');
      for (final entry in _transcodeJobs.entries) {
        buf.writeln('dream_transcode_jobs_total{status="${entry.key}"} ${entry.value}');
      }
    }

    return buf.toString();
  }
}
