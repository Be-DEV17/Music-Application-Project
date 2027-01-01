import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;

/// Zero-dependency optional Sentry error reporter using Sentry Envelope HTTP API.
/// Active only when `SENTRY_DSN` is set in `.env`.
class SentryReporter {
  SentryReporter({
    String dsn = '',
    this.environment = 'development',
    http.Client? httpClient,
  })  : _client = httpClient ?? http.Client(),
        _parsed = _parseDsn(dsn);

  final String environment;
  final http.Client _client;
  final ({Uri envelopeUri, String publicKey, String dsn})? _parsed;

  bool get isEnabled => _parsed != null;

  static ({Uri envelopeUri, String publicKey, String dsn})? _parseDsn(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.host.isEmpty || uri.userInfo.isEmpty) return null;
    final projectId = uri.pathSegments.isNotEmpty ? uri.pathSegments.last : '';
    if (projectId.isEmpty) return null;
    final publicKey = uri.userInfo.split(':').first;
    final envelopeUri = uri.replace(
      userInfo: '',
      path: '/api/$projectId/envelope/',
      queryParameters: null,
    );
    return (envelopeUri: envelopeUri, publicKey: publicKey, dsn: trimmed);
  }

  /// Builds a valid Sentry Envelope payload for an unhandled server exception.
  String buildEnvelope({
    required Object error,
    required StackTrace stackTrace,
    required String requestId,
    required String method,
    required String path,
  }) {
    final rng = Random.secure();
    final eventId = List<int>.generate(16, (_) => rng.nextInt(256))
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    final nowIso = DateTime.now().toUtc().toIso8601String();

    final envelopeHeader = jsonEncode({
      'event_id': eventId,
      'sent_at': nowIso,
      if (_parsed != null) 'dsn': _parsed.dsn,
    });
    final itemHeader = jsonEncode({'type': 'event'});
    final eventBody = jsonEncode({
      'event_id': eventId,
      'timestamp': nowIso,
      'level': 'error',
      'platform': 'other',
      'environment': environment,
      'tags': {
        'request_id': requestId,
        'http.method': method,
        'http.path': path,
      },
      'message': {
        'formatted': '${error.runtimeType}: $error',
      },
      'extra': {
        'stacktrace': stackTrace.toString().split('\n').take(12).toList(),
      },
    });
    return '$envelopeHeader\n$itemHeader\n$eventBody\n';
  }

  Future<bool> captureException({
    required Object error,
    required StackTrace stackTrace,
    required String requestId,
    required String method,
    required String path,
  }) async {
    final parsed = _parsed;
    if (parsed == null) return false;
    try {
      final envelope = buildEnvelope(
        error: error,
        stackTrace: stackTrace,
        requestId: requestId,
        method: method,
        path: path,
      );
      final res = await _client
          .post(
            parsed.envelopeUri,
            headers: {
              'content-type': 'application/x-sentry-envelope',
              'x-sentry-auth':
                  'Sentry sentry_version=7, sentry_client=dream-server/1.0, sentry_key=${parsed.publicKey}',
            },
            body: envelope,
          )
          .timeout(const Duration(seconds: 4));
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {
      return false;
    }
  }
}
