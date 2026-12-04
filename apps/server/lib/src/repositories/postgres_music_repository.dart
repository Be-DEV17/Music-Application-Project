import 'dart:convert';
import 'package:postgres/postgres.dart';
import '../models/music_models.dart';
import 'music_repository.dart';

/// PostgreSQL-backed implementation of [MusicRepository] using `package:postgres`.
class PostgresMusicRepository implements MusicRepository {
  PostgresMusicRepository(this._pool);

  final Pool _pool;

  static Future<PostgresMusicRepository> connect(String databaseUrl) async {
    final uri = Uri.parse(databaseUrl);
    final userInfo = uri.userInfo.split(':');
    final username = userInfo.isNotEmpty ? userInfo[0] : 'dream';
    final password = userInfo.length > 1 ? userInfo[1] : 'dream_secret_password';
    final dbName = uri.pathSegments.isNotEmpty ? uri.pathSegments.first : 'dream_music';

    final pool = Pool.withEndpoints(
      [
        Endpoint(
          host: uri.host.isNotEmpty ? uri.host : 'localhost',
          port: uri.hasPort ? uri.port : 5432,
          database: dbName,
          username: username,
          password: password,
        ),
      ],
      settings: PoolSettings(
        maxConnectionCount: 10,
        sslMode: SslMode.disable,
      ),
    );

    await pool.execute('SELECT 1');
    return PostgresMusicRepository(pool);
  }

  Future<void> close() => _pool.close();

  @override
  Future<AuthRecord?> findAuthByEmail(String email) async {
    final rows = await _pool.execute(
      Sql.named('''
        SELECT u.id, u.email, u.handle, u.display_name, u.avatar_url, u.password_hash, u.plan_tier,
               COALESCE(s.audio_quality, 'auto') AS audio_quality,
               COALESCE(s.sleep_timer_minutes, 0) AS sleep_timer_minutes,
               (SELECT COUNT(*)::int FROM playlists p WHERE p.owner_id = u.id) AS playlist_count,
               (SELECT COUNT(*)::int FROM user_liked_tracks l WHERE l.user_id = u.id) AS liked_count,
               (SELECT COUNT(*)::int FROM user_follows f WHERE f.user_id = u.id) AS following_count
        FROM users u
        LEFT JOIN user_settings s ON s.user_id = u.id
        WHERE LOWER(u.email) = LOWER(@email)
        LIMIT 1
      '''),
      parameters: {'email': email.trim()},
    );
    if (rows.isEmpty) return null;
    final row = rows.first.toColumnMap();
    return AuthRecord(
      user: _mapUserProfile(row),
      passwordHash: row['password_hash'] as String,
    );
  }

  @override
  Future<UserProfile> createUser({
    required String email,
    required String displayName,
    required String handle,
    required String passwordHash,
  }) async {
    final id = 'usr_${DateTime.now().microsecondsSinceEpoch}';
    final avatarUrl = 'https://picsum.photos/seed/$id/200/200';
    await _pool.execute(
      Sql.named('''
        INSERT INTO users (id, email, handle, display_name, avatar_url, password_hash, plan_tier)
        VALUES (@id, @email, @handle, @displayName, @avatarUrl, @passwordHash, 'free')
      '''),
      parameters: {
        'id': id,
        'email': email.trim().toLowerCase(),
        'handle': handle.trim(),
        'displayName': displayName.trim(),
        'avatarUrl': avatarUrl,
        'passwordHash': passwordHash,
      },
    );
    await _pool.execute(
      Sql.named('INSERT INTO user_settings (user_id) VALUES (@id) ON CONFLICT DO NOTHING'),
      parameters: {'id': id},
    );
    return (await getUserProfile(id))!;
  }

  @override
  Future<UserProfile?> getUserProfile(String userId) async {
    final rows = await _pool.execute(
      Sql.named('''
        SELECT u.id, u.email, u.handle, u.display_name, u.avatar_url, u.plan_tier,
               COALESCE(s.audio_quality, 'auto') AS audio_quality,
               COALESCE(s.sleep_timer_minutes, 0) AS sleep_timer_minutes,
               (SELECT COUNT(*)::int FROM playlists p WHERE p.owner_id = u.id) AS playlist_count,
               (SELECT COUNT(*)::int FROM user_liked_tracks l WHERE l.user_id = u.id) AS liked_count,
               (SELECT COUNT(*)::int FROM user_follows f WHERE f.user_id = u.id) AS following_count
        FROM users u
        LEFT JOIN user_settings s ON s.user_id = u.id
        WHERE u.id = @id
        LIMIT 1
      '''),
      parameters: {'id': userId},
    );
    if (rows.isEmpty) return null;
    return _mapUserProfile(rows.first.toColumnMap());
  }

  @override
  Future<UserProfile?> updateUserProfile({
    required String userId,
    String? displayName,
    String? handle,
    String? avatarUrl,
  }) async {
    await _pool.execute(
      Sql.named('''
        UPDATE users
        SET display_name = COALESCE(@displayName, display_name),
            handle = COALESCE(@handle, handle),
            avatar_url = COALESCE(@avatarUrl, avatar_url)
        WHERE id = @id
      '''),
      parameters: {
        'id': userId,
        'displayName': displayName,
        'handle': handle,
        'avatarUrl': avatarUrl,
      },
    );
    return getUserProfile(userId);
  }

  @override
  Future<UserProfile?> updateUserSettings({
    required String userId,
    String? audioQuality,
    int? sleepTimerMinutes,
  }) async {
    await _pool.execute(
      Sql.named('''
        INSERT INTO user_settings (user_id, audio_quality, sleep_timer_minutes)
        VALUES (@id, COALESCE(@quality, 'auto'), COALESCE(@timer, 0))
        ON CONFLICT (user_id) DO UPDATE
        SET audio_quality = COALESCE(@quality, user_settings.audio_quality),
            sleep_timer_minutes = COALESCE(@timer, user_settings.sleep_timer_minutes)
      '''),
      parameters: {
        'id': userId,
        'quality': audioQuality,
        'timer': sleepTimerMinutes,
      },
    );
    return getUserProfile(userId);
  }

  @override
  Future<UserProfile?> upgradeToPlus(String userId) async {
    await _pool.execute(
      Sql.named("UPDATE users SET plan_tier = 'plus' WHERE id = @id"),
      parameters: {'id': userId},
    );
    return getUserProfile(userId);
  }

  @override
  Future<DiscoverPayload> getDiscover({
    required String userId,
    required String moodSlug,
  }) async {
    final moodRows = await _pool.execute(
      "SELECT id, slug, name FROM moods_genres WHERE kind = 'mood' ORDER BY sort_order ASC",
    );
    final moods = moodRows.map((r) {
      final m = r.toColumnMap();
      final slug = m['slug'] as String;
      return MoodChip(
        id: m['id'] as String,
        slug: slug,
        label: m['name'] as String,
        active: slug == moodSlug,
      );
    }).toList();

    final playlistRows = await _pool.execute(
      Sql.named('''
        SELECT p.*,
               EXISTS(
                 SELECT 1 FROM playlist_tracks pt
                 JOIN user_downloads ud ON ud.track_id = pt.track_id AND ud.user_id = @userId
                 WHERE pt.playlist_id = p.id
               ) AS is_downloaded
        FROM playlists p
        WHERE p.is_editorial = TRUE OR p.mood_slug = @mood
        ORDER BY p.updated_at DESC
      '''),
      parameters: {'userId': userId, 'mood': moodSlug},
    );

    final allPlaylists = playlistRows.map((r) => _mapPlaylist(r.toColumnMap())).toList();
    final hero = allPlaylists.firstWhere(
      (p) => p.id == 'pl_daily_mood_01',
      orElse: () => allPlaylists.first,
    );
    final tasteMatches = allPlaylists.where((p) => p.id != hero.id).toList();
    final tracks = await _queryTracks(userId: userId, moodFilter: moodSlug);

    return DiscoverPayload(
      moods: moods,
      heroMix: hero,
      tasteMatches: tasteMatches,
      featuredTracks: tracks,
    );
  }

  @override
  Future<List<GenreItem>> getGenres() async {
    final rows = await _pool.execute(
      "SELECT slug, name, subtitle, accent_color, index_label FROM moods_genres WHERE kind = 'genre' ORDER BY sort_order ASC",
    );
    return rows.map((r) {
      final m = r.toColumnMap();
      return GenreItem(
        slug: m['slug'] as String,
        name: m['name'] as String,
        subtitle: m['subtitle'] as String,
        accentColor: m['accent_color'] as String,
        indexLabel: m['index_label'] as String,
      );
    }).toList();
  }

  @override
  Future<Map<String, dynamic>> search({
    required String userId,
    required String query,
    String type = 'all',
  }) async {
    final q = '%${query.trim()}%';
    final tracks = (type == 'all' || type == 'track')
        ? await _queryTracks(userId: userId, searchLike: q)
        : <TrackItem>[];

    final playlists = <PlaylistItem>[];
    if (type == 'all' || type == 'playlist') {
      final rows = await _pool.execute(
        Sql.named('''
          SELECT p.*, FALSE AS is_downloaded
          FROM playlists p
          WHERE p.title ILIKE @q OR p.curator_name ILIKE @q OR p.genre_label ILIKE @q
          ORDER BY p.updated_at DESC
          LIMIT 20
        '''),
        parameters: {'q': q},
      );
      playlists.addAll(rows.map((r) => _mapPlaylist(r.toColumnMap())));
    }

    return {
      'query': query,
      'tracks': tracks.map((t) => t.toJson()).toList(),
      'playlists': playlists.map((p) => p.toJson()).toList(),
    };
  }

  @override
  Future<List<SearchHistoryItem>> getSearchHistory(String userId) async {
    final rows = await _pool.execute(
      Sql.named('''
        SELECT id, target_type, target_id, title, subtitle, cover_url
        FROM search_history
        WHERE user_id = @userId
        ORDER BY searched_at DESC
        LIMIT 12
      '''),
      parameters: {'userId': userId},
    );
    return rows.map((r) {
      final m = r.toColumnMap();
      return SearchHistoryItem(
        id: m['id'] as String,
        targetType: m['target_type'] as String,
        targetId: m['target_id'] as String,
        title: m['title'] as String,
        subtitle: m['subtitle'] as String,
        coverUrl: m['cover_url'] as String,
      );
    }).toList();
  }

  @override
  Future<SearchHistoryItem> addSearchHistory({
    required String userId,
    required String targetType,
    required String targetId,
    required String title,
    required String subtitle,
    String coverUrl = '',
  }) async {
    final id = 'sh_${DateTime.now().microsecondsSinceEpoch}';
    await _pool.execute(
      Sql.named('''
        DELETE FROM search_history
        WHERE user_id = @userId AND target_type = @targetType AND target_id = @targetId
      '''),
      parameters: {
        'userId': userId,
        'targetType': targetType,
        'targetId': targetId,
      },
    );
    await _pool.execute(
      Sql.named('''
        INSERT INTO search_history (id, user_id, target_type, target_id, title, subtitle, cover_url)
        VALUES (@id, @userId, @targetType, @targetId, @title, @subtitle, @coverUrl)
      '''),
      parameters: {
        'id': id,
        'userId': userId,
        'targetType': targetType,
        'targetId': targetId,
        'title': title,
        'subtitle': subtitle,
        'coverUrl': coverUrl,
      },
    );
    return SearchHistoryItem(
      id: id,
      targetType: targetType,
      targetId: targetId,
      title: title,
      subtitle: subtitle,
      coverUrl: coverUrl,
    );
  }

  @override
  Future<void> deleteSearchHistoryItem(String userId, String historyId) async {
    await _pool.execute(
      Sql.named('DELETE FROM search_history WHERE user_id = @userId AND id = @id'),
      parameters: {'userId': userId, 'id': historyId},
    );
  }

  @override
  Future<void> clearSearchHistory(String userId) async {
    await _pool.execute(
      Sql.named('DELETE FROM search_history WHERE user_id = @userId'),
      parameters: {'userId': userId},
    );
  }

  @override
  Future<TrackItem?> recognizeAudioSample(String userId, {String? hint}) async {
    final tracks = await _queryTracks(
      userId: userId,
      searchLike: hint != null && hint.trim().isNotEmpty ? '%${hint.trim()}%' : null,
    );
    if (tracks.isNotEmpty) return tracks.first;
    final all = await _queryTracks(userId: userId);
    return all.isEmpty ? null : all.first;
  }

  @override
  Future<TrackItem?> getTrack(String userId, String trackId) async {
    final list = await _queryTracks(userId: userId, trackId: trackId);
    return list.isEmpty ? null : list.first;
  }

  @override
  Future<List<LyricLine>> getTrackLyrics(String trackId) async {
    final rows = await _pool.execute(
      Sql.named('SELECT lyrics_synced FROM tracks WHERE id = @id LIMIT 1'),
      parameters: {'id': trackId},
    );
    if (rows.isEmpty) return const [];
    return _parseLyrics(rows.first.toColumnMap()['lyrics_synced']);
  }

  @override
  Future<void> recordPlayEvent({
    required String userId,
    required String trackId,
    required int playedMs,
    required String source,
  }) async {
    await _pool.execute(
      Sql.named('''
        INSERT INTO listening_history (user_id, track_id, played_ms, source)
        VALUES (@userId, @trackId, @playedMs, @source)
      '''),
      parameters: {
        'userId': userId,
        'trackId': trackId,
        'playedMs': playedMs,
        'source': source,
      },
    );
    if (playedMs >= 10000) {
      await _pool.execute(
        Sql.named('UPDATE tracks SET play_count = play_count + 1 WHERE id = @trackId'),
        parameters: {'trackId': trackId},
      );
    }
  }

  @override
  Future<LibraryOverview> getLibrary({
    required String userId,
    String filterType = 'all',
    String sort = 'recent',
  }) async {
    final liked = await getLikedTracks(userId);
    final downloaded = await getDownloadedTracks(userId);

    final orderBy = switch (sort) {
      'alpha' => 'p.title ASC',
      'track_count' => 'p.display_track_count DESC',
      _ => 'p.updated_at DESC',
    };

    final rows = await _pool.execute(
      Sql.named('''
        SELECT p.*,
               EXISTS(
                 SELECT 1 FROM playlist_tracks pt
                 JOIN user_downloads ud ON ud.track_id = pt.track_id AND ud.user_id = @userId
                 WHERE pt.playlist_id = p.id
               ) AS is_downloaded
        FROM playlists p
        WHERE p.owner_id = @userId OR p.is_editorial = TRUE
        ORDER BY $orderBy
      '''),
      parameters: {'userId': userId},
    );

    final playlists = rows.map((r) => _mapPlaylist(r.toColumnMap())).where((p) {
      if (filterType == 'album') return p.isEditorial;
      return true;
    }).toList();

    return LibraryOverview(
      likedCount: liked.length,
      downloadedCount: downloaded.length,
      playlists: playlists,
      likedTracks: liked,
      downloadedTracks: downloaded,
    );
  }

  @override
  Future<List<TrackItem>> getLikedTracks(String userId) {
    return _queryTracks(userId: userId, onlyLiked: true);
  }

  @override
  Future<void> setTrackLiked(String userId, String trackId, bool liked) async {
    if (liked) {
      await _pool.execute(
        Sql.named('''
          INSERT INTO user_liked_tracks (user_id, track_id)
          VALUES (@userId, @trackId)
          ON CONFLICT DO NOTHING
        '''),
        parameters: {'userId': userId, 'trackId': trackId},
      );
    } else {
      await _pool.execute(
        Sql.named('DELETE FROM user_liked_tracks WHERE user_id = @userId AND track_id = @trackId'),
        parameters: {'userId': userId, 'trackId': trackId},
      );
    }
  }

  @override
  Future<List<TrackItem>> getDownloadedTracks(String userId) {
    return _queryTracks(userId: userId, onlyDownloaded: true);
  }

  @override
  Future<void> setTrackDownloaded(String userId, String trackId, bool downloaded) async {
    if (downloaded) {
      await _pool.execute(
        Sql.named('''
          INSERT INTO user_downloads (user_id, track_id, quality)
          VALUES (@userId, @trackId, 'high')
          ON CONFLICT DO NOTHING
        '''),
        parameters: {'userId': userId, 'trackId': trackId},
      );
    } else {
      await _pool.execute(
        Sql.named('DELETE FROM user_downloads WHERE user_id = @userId AND track_id = @trackId'),
        parameters: {'userId': userId, 'trackId': trackId},
      );
    }
  }

  @override
  Future<PlaylistItem?> getPlaylist(String userId, String playlistId) async {
    final rows = await _pool.execute(
      Sql.named('SELECT p.*, FALSE AS is_downloaded FROM playlists p WHERE p.id = @id LIMIT 1'),
      parameters: {'id': playlistId},
    );
    if (rows.isEmpty) return null;
    final base = _mapPlaylist(rows.first.toColumnMap());
    final tracks = await _queryTracks(userId: userId, playlistId: playlistId);
    return PlaylistItem(
      id: base.id,
      ownerId: base.ownerId,
      curatorName: base.curatorName,
      title: base.title,
      description: base.description,
      coverUrl: base.coverUrl,
      badgeLabel: base.badgeLabel,
      genreLabel: base.genreLabel,
      trackCount: base.trackCount > 0 ? base.trackCount : tracks.length,
      isEditorial: base.isEditorial,
      isDownloaded: tracks.any((t) => t.isDownloaded),
      moodSlug: base.moodSlug,
      tracks: tracks,
    );
  }

  @override
  Future<PlaylistItem> createPlaylist({
    required String userId,
    required String title,
    String description = '',
  }) async {
    final id = 'pl_${DateTime.now().microsecondsSinceEpoch}';
    final coverUrl = 'https://picsum.photos/seed/$id/400/400';
    await _pool.execute(
      Sql.named('''
        INSERT INTO playlists (id, owner_id, curator_name, title, description, cover_url, genre_label, display_track_count, is_editorial)
        VALUES (@id, @ownerId, 'Của bạn', @title, @description, @coverUrl, 'Của bạn', 0, FALSE)
      '''),
      parameters: {
        'id': id,
        'ownerId': userId,
        'title': title.trim(),
        'description': description.trim(),
        'coverUrl': coverUrl,
      },
    );
    return (await getPlaylist(userId, id))!;
  }

  @override
  Future<PlaylistItem?> addTrackToPlaylist({
    required String userId,
    required String playlistId,
    required String trackId,
  }) async {
    await _pool.execute(
      Sql.named('''
        INSERT INTO playlist_tracks (playlist_id, track_id, position)
        VALUES (
          @playlistId,
          @trackId,
          COALESCE((SELECT MAX(position) + 1 FROM playlist_tracks WHERE playlist_id = @playlistId), 1)
        )
        ON CONFLICT DO NOTHING
      '''),
      parameters: {'playlistId': playlistId, 'trackId': trackId},
    );
    await _pool.execute(
      Sql.named('''
        UPDATE playlists
        SET display_track_count = (SELECT COUNT(*)::int FROM playlist_tracks WHERE playlist_id = @playlistId),
            updated_at = NOW()
        WHERE id = @playlistId
      '''),
      parameters: {'playlistId': playlistId},
    );
    return getPlaylist(userId, playlistId);
  }

  @override
  Future<bool> deletePlaylist(String userId, String playlistId) async {
    final res = await _pool.execute(
      Sql.named('DELETE FROM playlists WHERE id = @id AND owner_id = @userId AND is_editorial = FALSE'),
      parameters: {'id': playlistId, 'userId': userId},
    );
    return res.affectedRows > 0;
  }

  Future<List<TrackItem>> _queryTracks({
    required String userId,
    String? trackId,
    String? playlistId,
    String? moodFilter,
    String? searchLike,
    bool onlyLiked = false,
    bool onlyDownloaded = false,
  }) async {
    final rows = await _pool.execute(
      Sql.named('''
        SELECT t.id, t.title, t.duration_ms, t.cover_url, t.lyrics_synced, t.play_count,
               t.mood_tags, t.genre_slug,
               COALESCE(a.id, 'art_unknown') AS artist_id,
               COALESCE(a.name, 'Nghệ sĩ') AS artist_name,
               COALESCE(al.title, 'Single') AS album_title,
               EXISTS(SELECT 1 FROM user_liked_tracks l WHERE l.user_id = @userId AND l.track_id = t.id) AS is_liked,
               EXISTS(SELECT 1 FROM user_downloads d WHERE d.user_id = @userId AND d.track_id = t.id) AS is_downloaded
        FROM tracks t
        LEFT JOIN track_artists ta ON ta.track_id = t.id
        LEFT JOIN artists a ON a.id = ta.artist_id
        LEFT JOIN albums al ON al.id = t.album_id
        WHERE (@trackId::text IS NULL OR t.id = @trackId)
          AND (@playlistId::text IS NULL OR EXISTS(SELECT 1 FROM playlist_tracks pt WHERE pt.playlist_id = @playlistId AND pt.track_id = t.id))
          AND (@moodFilter::text IS NULL OR @moodFilter = 'for_you' OR @moodFilter = ANY(t.mood_tags))
          AND (@searchLike::text IS NULL OR t.title ILIKE @searchLike OR a.name ILIKE @searchLike OR t.genre_slug ILIKE @searchLike)
          AND (@onlyLiked::bool = FALSE OR EXISTS(SELECT 1 FROM user_liked_tracks l WHERE l.user_id = @userId AND l.track_id = t.id))
          AND (@onlyDownloaded::bool = FALSE OR EXISTS(SELECT 1 FROM user_downloads d WHERE d.user_id = @userId AND d.track_id = t.id))
        ORDER BY t.play_count DESC
      '''),
      parameters: {
        'userId': userId,
        'trackId': trackId,
        'playlistId': playlistId,
        'moodFilter': moodFilter,
        'searchLike': searchLike,
        'onlyLiked': onlyLiked,
        'onlyDownloaded': onlyDownloaded,
      },
    );

    return rows.map((r) {
      final m = r.toColumnMap();
      return TrackItem(
        id: m['id'] as String,
        title: m['title'] as String,
        artistId: m['artist_id'] as String,
        artistName: m['artist_name'] as String,
        albumTitle: m['album_title'] as String,
        durationMs: (m['duration_ms'] as num).toInt(),
        coverUrl: m['cover_url'] as String,
        genreSlug: m['genre_slug'] as String,
        moodTags: (m['mood_tags'] as List?)?.cast<String>() ?? const ['for_you'],
        playCount: (m['play_count'] as num).toInt(),
        isLiked: m['is_liked'] as bool? ?? false,
        isDownloaded: m['is_downloaded'] as bool? ?? false,
        lyrics: _parseLyrics(m['lyrics_synced']),
      );
    }).toList();
  }

  List<LyricLine> _parseLyrics(dynamic raw) {
    final decoded = raw is String ? jsonDecode(raw) : raw;
    if (decoded is! List) return const [];
    return decoded
        .whereType<Map>()
        .map(
          (item) => LyricLine(
            timeMs: (item['timeMs'] as num? ?? 0).toInt(),
            line: item['line'] as String? ?? '',
          ),
        )
        .toList();
  }

  UserProfile _mapUserProfile(Map<String, dynamic> m) {
    return UserProfile(
      id: m['id'] as String,
      email: m['email'] as String,
      handle: m['handle'] as String,
      displayName: m['display_name'] as String,
      avatarUrl: m['avatar_url'] as String,
      planTier: m['plan_tier'] as String,
      playlistCount: (m['playlist_count'] as num).toInt(),
      likedTrackCount: (m['liked_count'] as num).toInt(),
      followingCount: (m['following_count'] as num).toInt(),
      audioQuality: m['audio_quality'] as String,
      sleepTimerMinutes: (m['sleep_timer_minutes'] as num).toInt(),
    );
  }

  PlaylistItem _mapPlaylist(Map<String, dynamic> m) {
    return PlaylistItem(
      id: m['id'] as String,
      ownerId: m['owner_id'] as String,
      curatorName: m['curator_name'] as String,
      title: m['title'] as String,
      description: m['description'] as String,
      coverUrl: m['cover_url'] as String,
      badgeLabel: m['badge_label'] as String,
      genreLabel: m['genre_label'] as String,
      trackCount: (m['display_track_count'] as num).toInt(),
      isEditorial: m['is_editorial'] as bool? ?? false,
      isDownloaded: m['is_downloaded'] as bool? ?? false,
      moodSlug: m['mood_slug'] as String? ?? 'for_you',
    );
  }
}
