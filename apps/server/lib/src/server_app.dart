import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:shelf/shelf.dart';
import 'package:shelf_cors_headers/shelf_cors_headers.dart';
import 'auth/jwt_service.dart';
import 'billing/momo_payment_service.dart';
import 'metrics/prometheus_metrics.dart';
import 'middleware/rate_limit_middleware.dart';
import 'realtime/room_realtime_hub.dart';
import 'repositories/music_repository.dart';
import 'routes/api_router.dart';
import 'services/audio_transcoder_service.dart';
import 'services/audius_catalog_service.dart';
import 'services/deezer_itunes_catalog_service.dart';
import 'services/email_service.dart';
import 'services/google_auth_service.dart';
import 'services/jamendo_catalog_service.dart';
import 'services/lrclib_lyrics_service.dart';
import 'services/sentry_reporter.dart';
import 'services/spotify_catalog_service.dart';
import 'storage/audio_file_storage.dart';

/// Creates the Shelf HTTP pipeline with CORS, Rate Limiting, Prometheus Metrics,
/// Structured Logging, Sentry Reporting, Security Headers, and API routes.
Handler createDreamServerHandler({
  required MusicRepository repository,
  required JwtService jwtService,
  AudioFileStorage? audioStorage,
  JamendoCatalogService? jamendoService,
  SpotifyCatalogService? spotifyService,
  AudiusCatalogService? audiusService,
  DeezerItunesCatalogService? chartService,
  LrclibLyricsService? lyricsService,
  EmailService? emailService,
  GoogleAuthService? googleAuthService,
  MomoPaymentService? momoService,
  RoomRealtimeHub? roomHub,
  AudioTranscoderService? transcoder,
  PrometheusMetrics? metrics,
  SentryReporter? sentryReporter,
  DreamRateLimiter? rateLimiter,
  bool enableRateLimit = false,
  bool enableStructuredLogs = false,
  bool billingEnabled = true,
  bool adminDashboardEnabled = true,
  String appEnv = 'development',
  bool? enableMockPayment,
  Set<String> adminEmails = const {},
  String? publicBaseUrl,
  String corsAllowedOrigins = '*',
  String? releasesDir,
}) {
  final isProduction = appEnv.trim().toLowerCase() == 'production';
  final storage = audioStorage ??
      LocalAudioFileStorage(
        baseDir: '${Directory.systemTemp.path}${Platform.pathSeparator}dream_audio_default',
      );
  final jamendo = jamendoService ?? JamendoCatalogService();
  final spotify = spotifyService ?? SpotifyCatalogService();
  final audius = audiusService ?? AudiusCatalogService();
  final charts = chartService ?? DeezerItunesCatalogService();
  final lyrics = lyricsService ?? LrclibLyricsService();
  final email = emailService ?? EmailService(isProduction: isProduction);
  final googleAuth = googleAuthService ?? GoogleAuthService();
  final momo = momoService ?? MomoPaymentService();
  final hub = roomHub ?? RoomRealtimeHub();
  final metricsRegistry = metrics ??
      PrometheusMetrics(activeWsConnectionsProvider: () => hub.activeConnectionCount);
  final effectiveTranscoder = transcoder ??
      AudioTranscoderService(
        storage: storage,
        enabled: false,
        onJobStatus: metricsRegistry.recordTranscodeJob,
      );
  final sentry = sentryReporter ?? SentryReporter(environment: appEnv);

  final apiRouter = ApiRouter(
    repository: repository,
    jwtService: jwtService,
    audioStorage: storage,
    jamendoService: jamendo,
    spotifyService: spotify,
    audiusService: audius,
    chartService: charts,
    lyricsService: lyrics,
    emailService: email,
    googleAuthService: googleAuth,
    momoService: momo,
    roomHub: hub,
    transcoder: effectiveTranscoder,
    metrics: metricsRegistry,
    billingEnabled: billingEnabled,
    adminDashboardEnabled: adminDashboardEnabled,
    appEnv: appEnv,
    enableMockPayment: enableMockPayment,
    adminEmails: adminEmails,
    publicBaseUrl: publicBaseUrl,
    releasesDir: releasesDir,
  );

  final allowedSet = corsAllowedOrigins
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toSet();
  final useWildcardCors = allowedSet.isEmpty || allowedSet.contains('*');

  final corsMiddleware = useWildcardCors
      ? corsHeaders()
      : corsHeaders(
          originChecker: (origin) => allowedSet.contains(origin),
        );

  final rng = Random.secure();
  String nextRequestId() {
    final ts = DateTime.now().toUtc().millisecondsSinceEpoch.toRadixString(36);
    final rand = rng.nextInt(0xFFFFFF).toRadixString(36).padLeft(5, '0');
    return 'req_${ts}_$rand';
  }

  Handler requestContextAndLoggingMiddleware(Handler innerHandler) {
    return (Request req) async {
      final isWsUpgrade =
          (req.headers['upgrade'] ?? '').toLowerCase() == 'websocket';
      if (isWsUpgrade) {
        return innerHandler(req);
      }
      final requestId = (req.headers['x-request-id'] ?? '').trim().isNotEmpty
          ? req.headers['x-request-id']!.trim()
          : nextRequestId();
      final sw = Stopwatch()..start();
      try {
        final res = await innerHandler(
          req.change(context: {'requestId': requestId}),
        );
        sw.stop();
        if (req.url.path != 'metrics') {
          metricsRegistry.recordHttpRequest(
            method: req.method,
            path: req.url.path,
            statusCode: res.statusCode,
            durationMs: sw.elapsedMicroseconds / 1000.0,
          );
        }
        if (enableStructuredLogs && req.url.path != 'health' && req.url.path != 'metrics') {
          print(
            jsonEncode({
              'ts': DateTime.now().toUtc().toIso8601String(),
              'level': res.statusCode >= 500 ? 'error' : 'info',
              'requestId': requestId,
              'method': req.method,
              'path': '/${req.url.path}',
              'status': res.statusCode,
              'latencyMs': sw.elapsedMilliseconds,
            }),
          );
        }
        return res.change(headers: {'x-request-id': requestId});
      } catch (error, stackTrace) {
        sw.stop();
        metricsRegistry.recordHttpRequest(
          method: req.method,
          path: req.url.path,
          statusCode: 500,
          durationMs: sw.elapsedMicroseconds / 1000.0,
        );
        if (sentry.isEnabled) {
          unawaited(
            sentry.captureException(
              error: error,
              stackTrace: stackTrace,
              requestId: requestId,
              method: req.method,
              path: '/${req.url.path}',
            ),
          );
        }
        if (enableStructuredLogs || isProduction) {
          stderr.writeln(
            jsonEncode({
              'ts': DateTime.now().toUtc().toIso8601String(),
              'level': 'error',
              'requestId': requestId,
              'method': req.method,
              'path': '/${req.url.path}',
              'latencyMs': sw.elapsedMilliseconds,
              'error': error.toString(),
              'stack': stackTrace.toString().split('\n').take(6).join(' | '),
            }),
          );
        }
        return Response.internalServerError(
          body: jsonEncode({
            'success': false,
            'data': null,
            'error': {
              'code': 'INTERNAL_ERROR',
              'message': isProduction
                  ? 'Lỗi hệ thống nội bộ. Vui lòng thử lại sau.'
                  : error.toString(),
              'requestId': requestId,
            },
          }),
          headers: {
            'content-type': 'application/json; charset=utf-8',
            'x-request-id': requestId,
          },
        );
      }
    };
  }

  Handler securityHeadersMiddleware(Handler innerHandler) {
    return (Request req) async {
      if ((req.headers['upgrade'] ?? '').toLowerCase() == 'websocket') {
        return innerHandler(req);
      }
      final res = await innerHandler(req);
      final forwardedProto = req.headers['x-forwarded-proto']?.split(',').first.trim().toLowerCase();
      final isHttps = forwardedProto == 'https' || req.requestedUri.scheme == 'https';
      return res.change(
        headers: {
          'x-content-type-options': 'nosniff',
          'x-frame-options': 'SAMEORIGIN',
          'referrer-policy': 'strict-origin-when-cross-origin',
          if (isHttps) 'strict-transport-security': 'max-age=31536000; includeSubDomains',
        },
      );
    };
  }

  var pipeline = const Pipeline()
      .addMiddleware(corsMiddleware)
      .addMiddleware(securityHeadersMiddleware)
      .addMiddleware(requestContextAndLoggingMiddleware);

  if (enableRateLimit || rateLimiter != null) {
    pipeline = pipeline.addMiddleware((rateLimiter ?? DreamRateLimiter()).middleware);
  }

  return pipeline.addHandler(apiRouter.router.call);
}
