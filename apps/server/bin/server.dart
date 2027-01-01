import 'dart:io';
import 'package:dream_server/dream_server.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

Future<void> main() async {
  final env = Platform.environment;
  final appEnv = (env['APP_ENV'] ?? 'development').trim().toLowerCase();
  final isProduction = appEnv == 'production';
  final port = int.tryParse(env['PORT'] ?? '8080') ?? 8080;
  final dbDriver = env['DB_DRIVER'] ?? 'memory';
  final databaseUrl = env['DATABASE_URL'] ??
      'postgres://dream:dream_secret_password@localhost:5432/dream_music?sslmode=disable';
  final jwtSecret = env['JWT_SECRET'] ?? JwtService.defaultDevSecret;
  JwtService.validateProductionSecret(appEnv: appEnv, jwtSecret: jwtSecret);

  // Personalized Edition feature flags: hide Billing & Admin Dashboard by default (code preserved!)
  bool parseBoolFlag(String? raw, {required bool defaultValue}) {
    final v = (raw ?? '').trim().toLowerCase();
    if (v.isEmpty) return defaultValue;
    return v == 'true' || v == '1' || v == 'yes';
  }

  final billingEnabled = parseBoolFlag(env['ENABLE_BILLING'], defaultValue: false);
  final adminDashboardEnabled =
      parseBoolFlag(env['ENABLE_ADMIN_DASHBOARD'], defaultValue: false);
  final ffmpegEnabled =
      parseBoolFlag(env['ENABLE_FFMPEG_TRANSCODE'], defaultValue: true);

  final storageDriver = (env['STORAGE_DRIVER'] ?? 'local').trim().toLowerCase();
  final storageDir = env['STORAGE_DIR'] ?? './storage/audio';
  final releasesDir = env['RELEASES_DIR'] ?? './dist';
  final jamendoClientId = MusicProviderKeys.resolveJamendoClientId(env);
  final spotifyClientId = MusicProviderKeys.resolveSpotifyClientId(env);
  final spotifyClientSecret = MusicProviderKeys.resolveSpotifyClientSecret(env);
  final spotifyMarket = MusicProviderKeys.resolveSpotifyMarket(env);
  final audiusApiKey = (env['AUDIUS_API_KEY'] ?? '').trim();
  final googleClientId = (env['GOOGLE_CLIENT_ID'] ?? '').trim();
  final googleClientSecret = (env['GOOGLE_CLIENT_SECRET'] ?? '').trim();
  final googleExtraClientIds = (env['GOOGLE_EXTRA_CLIENT_IDS'] ?? '')
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();
  final resendApiKey = (env['RESEND_API_KEY'] ?? '').trim();
  final emailFrom = (env['EMAIL_FROM'] ?? 'Dream Music <noreply@dreammusic.app>').trim();
  final sentryDsn = (env['SENTRY_DSN'] ?? '').trim();

  final adminEmails = (env['ADMIN_EMAILS'] ?? (isProduction ? '' : 'minhanh@dreammusic.app'))
      .split(',')
      .map((e) => e.trim().toLowerCase())
      .where((e) => e.isNotEmpty)
      .toSet();

  final enableMockPayment = parseBoolFlag(
    env['ENABLE_MOCK_PAYMENT'],
    defaultValue: !isProduction,
  );

  final momoMode = (env['MOMO_MODE'] ?? 'personal_qr').trim();
  final momoWalletName = (env['MOMO_WALLET_NAME'] ?? 'DREAM MUSIC').trim();
  final momoWalletPhone = (env['MOMO_WALLET_PHONE'] ?? '0900000000').trim();
  final momoInstructions = (env['MOMO_INSTRUCTIONS'] ?? '').trim();
  final momoQrImagePath = (env['MOMO_QR_IMAGE_PATH'] ?? '').trim();
  final momoPartnerCode = (env['MOMO_PARTNER_CODE'] ?? '').trim();
  final momoAccessKey = (env['MOMO_ACCESS_KEY'] ?? '').trim();
  final momoSecretKey = (env['MOMO_SECRET_KEY'] ?? '').trim();

  final publicBaseUrl = env['PUBLIC_BASE_URL'] ?? '';
  final corsAllowedOrigins = env['CORS_ALLOWED_ORIGINS'] ?? '*';
  final tlsCertPath = (env['TLS_CERT_PATH'] ?? '').trim();
  final tlsKeyPath = (env['TLS_KEY_PATH'] ?? '').trim();

  final momoService = MomoPaymentService(
    mode: momoMode,
    walletName: momoWalletName,
    walletPhone: momoWalletPhone,
    instructions: momoInstructions,
    defaultQrImagePath: momoQrImagePath,
    partnerCode: momoPartnerCode,
    accessKey: momoAccessKey,
    secretKey: momoSecretKey,
  );

  late final MusicRepository repository;
  if (dbDriver == 'postgres') {
    print('Connecting to PostgreSQL at $databaseUrl ...');
    repository = await PostgresMusicRepository.connect(databaseUrl);
    print('Connected to PostgreSQL.');
  } else {
    print('Starting Dream server with InMemoryMusicRepository (dev mode).');
    repository = InMemoryMusicRepository(
      initialMomoConfig: MomoPaymentConfig(
        mode: momoService.defaultMode,
        walletName: momoService.defaultWalletName,
        walletPhone: momoService.defaultWalletPhone,
        instructions: momoService.defaultInstructions,
      ),
    );
  }

  late final AudioFileStorage audioStorage;
  if (storageDriver == 's3') {
    final s3Endpoint = (env['S3_ENDPOINT'] ?? '').trim();
    final s3Bucket = (env['S3_BUCKET'] ?? '').trim();
    final s3AccessKey = (env['S3_ACCESS_KEY_ID'] ?? '').trim();
    final s3SecretKey = (env['S3_SECRET_ACCESS_KEY'] ?? '').trim();
    if (s3Endpoint.isEmpty || s3Bucket.isEmpty || s3AccessKey.isEmpty || s3SecretKey.isEmpty) {
      throw StateError(
        'STORAGE_DRIVER=s3 yêu cầu đủ S3_ENDPOINT, S3_BUCKET, S3_ACCESS_KEY_ID và S3_SECRET_ACCESS_KEY.',
      );
    }
    audioStorage = S3AudioFileStorage(
      endpoint: s3Endpoint,
      bucket: s3Bucket,
      accessKeyId: s3AccessKey,
      secretAccessKey: s3SecretKey,
      region: (env['S3_REGION'] ?? 'auto').trim(),
      publicBaseUrl: (env['S3_PUBLIC_BASE_URL'] ?? '').trim(),
      usePresignedStream: parseBoolFlag(env['S3_PRESIGNED_STREAM'], defaultValue: true),
    );
  } else {
    audioStorage = LocalAudioFileStorage(baseDir: storageDir);
    await Directory(storageDir).create(recursive: true);
  }

  final roomHub = RoomRealtimeHub();
  final metrics = PrometheusMetrics(
    activeWsConnectionsProvider: () => roomHub.activeConnectionCount,
  );
  final transcoder = AudioTranscoderService(
    storage: audioStorage,
    enabled: ffmpegEnabled,
    onJobStatus: metrics.recordTranscodeJob,
  );
  final sentryReporter = SentryReporter(dsn: sentryDsn, environment: appEnv);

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
  final emailService = EmailService(
    resendApiKey: resendApiKey,
    fromEmail: emailFrom,
    isProduction: isProduction,
  );
  final googleAuthService = GoogleAuthService(
    clientId: googleClientId,
    clientSecret: googleClientSecret,
    extraClientIds: googleExtraClientIds,
  );

  final handler = createDreamServerHandler(
    repository: repository,
    jwtService: jwtService,
    audioStorage: audioStorage,
    jamendoService: jamendoService,
    spotifyService: spotifyService,
    audiusService: audiusService,
    chartService: chartService,
    emailService: emailService,
    googleAuthService: googleAuthService,
    momoService: momoService,
    roomHub: roomHub,
    transcoder: transcoder,
    metrics: metrics,
    sentryReporter: sentryReporter,
    enableRateLimit: true,
    enableStructuredLogs: isProduction || env['STRUCTURED_LOGS'] == 'true',
    billingEnabled: billingEnabled,
    adminDashboardEnabled: adminDashboardEnabled,
    appEnv: appEnv,
    enableMockPayment: enableMockPayment,
    adminEmails: adminEmails,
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
    '(env: $appEnv, storage: $storageDriver, billing: ${billingEnabled ? "on" : "hidden"}, admin: ${adminDashboardEnabled ? "on" : "hidden"}, '
    'googleAuth: ${googleAuthService.isConfigured ? "enabled" : "setup-ready"}, ffmpeg: ${ffmpegEnabled ? "on" : "off"}, '
    'metrics: /metrics, sentry: ${sentryReporter.isEnabled ? "on" : "off"}, audius: enabled, charts: deezer+itunes'
    '${publicBaseUrl.isNotEmpty ? ', publicBaseUrl: $publicBaseUrl' : ''})',
  );
}
