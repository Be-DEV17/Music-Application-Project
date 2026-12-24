import 'dart:convert';
import 'dart:io';
import 'package:shelf/shelf.dart';
import 'package:shelf_cors_headers/shelf_cors_headers.dart';
import 'auth/jwt_service.dart';
import 'repositories/music_repository.dart';
import 'routes/api_router.dart';
import 'services/audius_catalog_service.dart';
import 'services/deezer_itunes_catalog_service.dart';
import 'services/jamendo_catalog_service.dart';
import 'services/spotify_catalog_service.dart';
import 'storage/audio_file_storage.dart';

/// Creates the Shelf HTTP pipeline with CORS, security headers, JSON error recovery, and API routes.
Handler createDreamServerHandler({
  required MusicRepository repository,
  required JwtService jwtService,
  AudioFileStorage? audioStorage,
  JamendoCatalogService? jamendoService,
  SpotifyCatalogService? spotifyService,
  AudiusCatalogService? audiusService,
  DeezerItunesCatalogService? chartService,
  String? publicBaseUrl,
  String corsAllowedOrigins = '*',
  String? releasesDir,
}) {
  final storage = audioStorage ??
      LocalAudioFileStorage(
        baseDir: '${Directory.systemTemp.path}${Platform.pathSeparator}dream_audio_default',
      );
  final jamendo = jamendoService ?? JamendoCatalogService();
  final spotify = spotifyService ?? SpotifyCatalogService();
  final audius = audiusService ?? AudiusCatalogService();
  final charts = chartService ?? DeezerItunesCatalogService();
  final apiRouter = ApiRouter(
    repository: repository,
    jwtService: jwtService,
    audioStorage: storage,
    jamendoService: jamendo,
    spotifyService: spotify,
    audiusService: audius,
    chartService: charts,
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

  Handler securityHeadersMiddleware(Handler innerHandler) {
    return (Request req) async {
      final res = await innerHandler(req);
      final forwardedProto = req.headers['x-forwarded-proto']?.split(',').first.trim().toLowerCase();
      final isHttps = forwardedProto == 'https' || req.requestedUri.scheme == 'https';
      return res.change(
        headers: {
          'x-content-type-options': 'nosniff',
          'referrer-policy': 'strict-origin-when-cross-origin',
          if (isHttps) 'strict-transport-security': 'max-age=31536000; includeSubDomains',
        },
      );
    };
  }

  final errorMiddleware = createMiddleware(
    errorHandler: (Object error, StackTrace stackTrace) {
      return Response.internalServerError(
        body: jsonEncode({
          'success': false,
          'data': null,
          'error': {'code': 'INTERNAL_ERROR', 'message': error.toString()},
        }),
        headers: {'content-type': 'application/json; charset=utf-8'},
      );
    },
  );

  return const Pipeline()
      .addMiddleware(corsMiddleware)
      .addMiddleware(securityHeadersMiddleware)
      .addMiddleware(errorMiddleware)
      .addHandler(apiRouter.router.call);
}
