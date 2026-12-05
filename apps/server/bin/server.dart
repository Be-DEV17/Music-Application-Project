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
  final jamendoClientId = env['JAMENDO_CLIENT_ID'] ?? '';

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
  final handler = createDreamServerHandler(
    repository: repository,
    jwtService: jwtService,
    audioStorage: audioStorage,
    jamendoService: jamendoService,
  );

  final server = await shelf_io.serve(handler, InternetAddress.anyIPv4, port);
  print(
    'Dream Music HTTP Server listening on http://${server.address.host}:${server.port} '
    '(storage: $storageDir)',
  );
}
