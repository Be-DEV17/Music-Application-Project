import 'dart:io';
import 'package:dream_server/dream_server.dart';
import 'package:test/test.dart';

/// Runs against a real PostgreSQL 16 instance when `TEST_DATABASE_URL` is provided
/// (enabled automatically in GitHub Actions CI via the postgres:16-alpine service).
void main() {
  final dbUrl = (Platform.environment['TEST_DATABASE_URL'] ?? '').trim();

  test(
    'PostgreSQL 16 real integration: migrations, unaccent/pg_trgm Vietnamese search, Room CRUD & Admin Dashboard SQL',
    () async {
      final repo = await PostgresMusicRepository.connect(dbUrl);
      addTearDown(repo.close);

      final suffix = DateTime.now().microsecondsSinceEpoch;
      final admin = await repo.createUser(
        email: 'pg_admin_$suffix@dreammusic.app',
        displayName: 'PG Admin',
        handle: 'pgadmin_$suffix',
        passwordHash: JwtService.hashPassword('pgpass123'),
      );
      await repo.setUserRole(userId: admin.id, role: 'admin');

      final uploaded = await repo.createUploadedTrack(
        trackId: 'trk_pg_$suffix',
        ownerUserId: admin.id,
        title: 'Đừng Làm Trái Tim Anh Đau',
        artistName: 'Sơn Tùng M-TP',
        albumTitle: 'Single',
        durationMs: 240000,
        filePath: '${admin.id}/trk_pg_$suffix.mp3',
        originalFilename: 'dung_lam.mp3',
        mimeType: 'audio/mpeg',
        fileSizeBytes: 2048000,
        visibility: 'public',
        genreSlug: 'v-pop',
        moodTags: const ['for_you'],
      );

      // Vietnamese accent-insensitive search via PostgreSQL unaccent + pg_trgm GIN index
      final searchRes = await repo.search(userId: admin.id, query: 'dung lam trai tim');
      final foundTracks = (searchRes['tracks'] as List).cast<Map<String, dynamic>>();
      expect(foundTracks.any((t) => t['id'] == uploaded.id), isTrue);

      // Room CRUD on PostgreSQL
      final room = await repo.createListeningRoom(
        userId: admin.id,
        name: 'PG Room $suffix',
      );
      final renamed = await repo.updateListeningRoom(
        userId: admin.id,
        roomId: room.id,
        name: 'PG Room Renamed',
        allowMemberControl: true,
      );
      expect(renamed.status, MutationStatus.ok);
      expect(renamed.room!.name, 'PG Room Renamed');
      expect(renamed.room!.allowMemberControl, isTrue);

      // Admin Dashboard SQL aggregates count the uploaded track & active room accurately
      final stats = await repo.getAdminDashboardStats();
      expect(stats.uploadedTracksCount, greaterThanOrEqualTo(1));
      expect(stats.totalTracks, greaterThanOrEqualTo(stats.uploadedTracksCount));
      expect(stats.totalUsers, greaterThanOrEqualTo(1));
      expect(stats.activeRoomsCount, greaterThanOrEqualTo(1));

      final deleted = await repo.deleteListeningRoom(userId: admin.id, roomId: room.id);
      expect(deleted.status, MutationStatus.ok);
    },
    skip: dbUrl.isEmpty
        ? 'Set TEST_DATABASE_URL to run real PostgreSQL 16 integration tests'
        : false,
  );
}
