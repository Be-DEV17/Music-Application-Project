import 'dart:io';
import 'package:dream_server/dream_server.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

Future<void> main() async {
  final env = Platform.environment;
  final port = int.tryParse(env['PORT'] ?? '8080') ?? 8080;
  final dbDriver = env['DB_DRIVER'] ?? 'memory';
  final databaseUrl = env['DATABASE_URL'] ??
      'postgres://dream:dream_secret_password@localhost:5432/dream_music?sslmode=disable';
  final jwtSecret = env['JWT_SECRET'] ?? 'dream_dev_jwt_secret_2026';
  final storageDir = env['STORAGE_DIR'] ?? './storage/audio';
  final releasesDir = env['RELEASES_DIR'] ?? './dist';
  final jamendoClientId = MusicProviderKeys.resolveJamendoClientId(env);
  final spotifyClientId = MusicProviderKeys.resolveSpotifyClientId(env);
  final spotifyClientSecret = MusicProviderKeys.resolveSpotifyClientSecret(env);
  final spotifyMarket = MusicProviderKeys.resolveSpotifyMarket(env);
  final audiusApiKey = (env['AUDIUS_API_KEY'] ?? '').trim();
  final publicBaseUrl = env['PUBLIC_BASE_URL'] ?? '';
  final corsAllowedOrigins = env['CORS_ALLOWED_ORIGINS'] ?? '*';
  final tlsCertPath = (env['TLS_CERT_PATH'] ?? '').trim();
  final tlsKeyPath = (env['TLS_KEY_PATH'] ?? '').trim();

  late final MusicRepository repository;
  if (dbDriver == 'postgres') {
    print('Connecting to PostgreSQL at $databaseUrl ...');
    repository = await PostgresMusicRepository.connect(databaseUrl);
    print('Connected to PostgreSQL.');
  } else {
    print('Starting Dream server with InMemoryMusicRepository (dev mode).');
    repository = InMemoryMusicRepository();
  }

  final audioStorage = LocalAudioFileStorage(baseDir: storageDir);
  await Directory(storageDir).create(recursive: true);

  final jwtService = JwtService(secret: jwtSecret);
  final jamendoService = JamendoCatalogService(initialClientId: jamendoClientId);
  final spotifyService = SpotifyCatalogService(
    clientId: spotifyClientId,
    clientSecret: spotifyClientSecret,
    defaultMarket: spotifyMarket,
  );
  final audiusService = AudiusCatalogService(
    appName: 'DreamMusic',
    apiKey: audiusApiKey,
  );
  final chartService = DeezerItunesCatalogService();
  final handler = createDreamServerHandler(
    repository: repository,
    jwtService: jwtService,
    audioStorage: audioStorage,
    jamendoService: jamendoService,
    spotifyService: spotifyService,
    audiusService: audiusService,
    chartService: chartService,
    publicBaseUrl: publicBaseUrl,
    corsAllowedOrigins: corsAllowedOrigins,
    releasesDir: releasesDir,
  );

  SecurityContext? securityContext;
  if (tlsCertPath.isNotEmpty && tlsKeyPath.isNotEmpty) {
    securityContext = SecurityContext()
      ..useCertificateChain(tlsCertPath)
      ..usePrivateKey(tlsKeyPath);
  }

  final server = await shelf_io.serve(
    handler,
    InternetAddress.anyIPv4,
    port,
    securityContext: securityContext,
  );
  final scheme = securityContext != null ? 'https' : 'http';
  print(
    'Dream Music Server listening on $scheme://${server.address.host}:${server.port} '
    '(storage: $storageDir, audius: enabled, charts: deezer+itunes, spotify: ${spotifyService.isConfigured ? "enabled/$spotifyMarket" : "off"}, jamendo: ${jamendoService.isConfigured ? "enabled" : "off"}${publicBaseUrl.isNotEmpty ? ', publicBaseUrl: $publicBaseUrl' : ''})',
  );
}
