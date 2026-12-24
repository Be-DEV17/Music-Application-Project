import 'dart:convert';
import 'package:postgres/postgres.dart';
import '../billing/dream_plans.dart';
import '../models/music_models.dart';
import 'music_repository.dart';

class _DiscoverCacheEntry {
  const _DiscoverCacheEntry({
    required this.payload,
    required this.expiresAt,
  });

  final DiscoverPayload payload;
  final DateTime expiresAt;
}

/// PostgreSQL-backed implementation of [MusicRepository] using `package:postgres`.
class PostgresMusicRepository implements MusicRepository {
  PostgresMusicRepository(this._pool);

  final Pool _pool;
  final Map<String, _DiscoverCacheEntry> _discoverCache = <String, _DiscoverCacheEntry>{};
  static const Duration _discoverCacheTtl = Duration(seconds: 20);
  static const int _maxDiscoverCacheEntries = 100;

  void _invalidateDiscoverCache({String? userId, bool clearAll = false}) {
    if (clearAll || userId == null || userId.isEmpty) {
      _discoverCache.clear();
      return;
    }
    final prefix = '$userId|';
    _discoverCache.removeWhere((k, _) => k.startsWith(prefix));
  }

  List<TrackItem> _diversifyByArtist(List<TrackItem> ranked) {
    if (ranked.length <= 2) return ranked;
    final remaining = [...ranked];
    final result = <TrackItem>[];
    String? lastArtist;
    while (remaining.isNotEmpty) {
      var pickIdx = 0;
      if (lastArtist != null) {
        final altIdx = remaining.indexWhere((t) => t.artistName != lastArtist);
        if (altIdx != -1) {
          pickIdx = altIdx;
        }
      }
      final picked = remaining.removeAt(pickIdx);
      result.add(picked);
      lastArtist = picked.artistName;
    }
    return result;
  }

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

    final repo = PostgresMusicRepository(pool);
    await repo._ensureSchemaUpgrades();
    return repo;
  }

  /// Ensures schema columns/tables exist and removes legacy unowned mock tracks.
  Future<void> _ensureSchemaUpgrades() async {
    await _pool.execute('''
      CREATE TABLE IF NOT EXISTS user_sessions (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        refresh_token_hash TEXT UNIQUE NOT NULL,
        device_label TEXT NOT NULL DEFAULT 'Dream Client',
        revoked BOOLEAN NOT NULL DEFAULT FALSE,
        expires_at TIMESTAMPTZ NOT NULL,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      )
    ''');
    await _pool.execute(
      'ALTER TABLE tracks ADD COLUMN IF NOT EXISTS owner_user_id TEXT REFERENCES users(id) ON DELETE CASCADE',
    );
    await _pool.execute(
      "ALTER TABLE tracks ADD COLUMN IF NOT EXISTS artist_name TEXT NOT NULL DEFAULT 'Nghệ sĩ'",
    );
    await _pool.execute(
      "ALTER TABLE tracks ADD COLUMN IF NOT EXISTS album_title TEXT NOT NULL DEFAULT 'Tải lên cá nhân'",
    );
    await _pool.execute(
      "ALTER TABLE tracks ADD COLUMN IF NOT EXISTS original_filename TEXT NOT NULL DEFAULT ''",
    );
    await _pool.execute(
      "ALTER TABLE tracks ADD COLUMN IF NOT EXISTS mime_type TEXT NOT NULL DEFAULT 'audio/mpeg'",
    );
    await _pool.execute(
      'ALTER TABLE tracks ADD COLUMN IF NOT EXISTS file_size_bytes BIGINT NOT NULL DEFAULT 0',
    );
    await _pool.execute(
      "ALTER TABLE tracks ADD COLUMN IF NOT EXISTS visibility TEXT NOT NULL DEFAULT 'private'",
    );
    await _pool.execute(
      'ALTER TABLE tracks ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()',
    );
    await _pool.execute(
      'ALTER TABLE tracks ADD COLUMN IF NOT EXISTS download_count INT NOT NULL DEFAULT 0',
    );
    await _pool.execute(
      'ALTER TABLE tracks ADD COLUMN IF NOT EXISTS skip_count INT NOT NULL DEFAULT 0',
    );
    await _pool.execute(
      "ALTER TABLE tracks ADD COLUMN IF NOT EXISTS source_type TEXT NOT NULL DEFAULT 'upload'",
    );
    await _pool.execute(
      "ALTER TABLE tracks ADD COLUMN IF NOT EXISTS external_stream_url TEXT NOT NULL DEFAULT ''",
    );
    await _pool.execute(
      'ALTER TABLE user_downloads ADD COLUMN IF NOT EXISTS download_count INT NOT NULL DEFAULT 1',
    );
    await _pool.execute('''
      CREATE TABLE IF NOT EXISTS track_reports (
        id TEXT PRIMARY KEY,
        track_id TEXT NOT NULL REFERENCES tracks(id) ON DELETE CASCADE,
        user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        reason TEXT NOT NULL,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      )
    ''');
    await _pool.execute(
      'CREATE INDEX IF NOT EXISTS idx_listening_history_user_time ON listening_history (user_id, played_at DESC)',
    );
    await _pool.execute(
      'CREATE INDEX IF NOT EXISTS idx_tracks_public_genre_created ON tracks (visibility, genre_slug, created_at DESC)',
    );
    await _pool.execute(
      'CREATE INDEX IF NOT EXISTS idx_user_downloads_user_count ON user_downloads (user_id, download_count DESC)',
    );
    await _pool.execute('''
      CREATE TABLE IF NOT EXISTS notifications (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        title TEXT NOT NULL,
        body TEXT NOT NULL,
        is_unread BOOLEAN NOT NULL DEFAULT TRUE,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      )
    ''');
    await _pool.execute('''
      CREATE TABLE IF NOT EXISTS player_states (
        user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
        current_track_id TEXT REFERENCES tracks(id) ON DELETE SET NULL,
        position_ms INT NOT NULL DEFAULT 0,
        is_playing BOOLEAN NOT NULL DEFAULT FALSE,
        queue_track_ids JSONB NOT NULL DEFAULT '[]'::jsonb,
        updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      )
    ''');
    await _pool.execute('''
      CREATE TABLE IF NOT EXISTS user_wallpapers (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        name TEXT NOT NULL,
        media_type TEXT NOT NULL DEFAULT 'image',
        mime_type TEXT NOT NULL,
        file_path TEXT NOT NULL,
        file_size_bytes BIGINT NOT NULL DEFAULT 0,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      )
    ''');
    await _pool.execute(
      'CREATE INDEX IF NOT EXISTS idx_user_wallpapers_user_created ON user_wallpapers (user_id, created_at DESC)',
    );
    await _pool.execute('''
      CREATE TABLE IF NOT EXISTS user_wallpaper_settings (
        user_id TEXT PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
        active_wallpaper_id TEXT NOT NULL DEFAULT 'none',
        tone TEXT NOT NULL DEFAULT 'obsidian',
        fit_mode TEXT NOT NULL DEFAULT 'cover',
        motion_enabled BOOLEAN NOT NULL DEFAULT TRUE,
        dim_opacity DOUBLE PRECISION NOT NULL DEFAULT 0.14,
        blur_sigma DOUBLE PRECISION NOT NULL DEFAULT 0.0,
        glass_opacity DOUBLE PRECISION NOT NULL DEFAULT 0.42,
        updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      )
    ''');
    await _pool.execute('''
      CREATE TABLE IF NOT EXISTS external_tracks_cache (
        id TEXT PRIMARY KEY,
        source_type TEXT NOT NULL DEFAULT 'spotify',
        title TEXT NOT NULL,
        artist_id TEXT NOT NULL DEFAULT '',
        artist_name TEXT NOT NULL,
        album_id TEXT NOT NULL DEFAULT '',
        album_title TEXT NOT NULL DEFAULT '',
        duration_ms INT NOT NULL DEFAULT 180000,
        cover_url TEXT NOT NULL DEFAULT '',
        genre_slug TEXT NOT NULL DEFAULT 'v-pop',
        external_stream_url TEXT NOT NULL DEFAULT '',
        external_url TEXT NOT NULL DEFAULT '',
        popularity INT NOT NULL DEFAULT 0,
        synced_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      )
    ''');
    await _pool.execute(
      'CREATE INDEX IF NOT EXISTS idx_external_tracks_cache_source ON external_tracks_cache (source_type, synced_at DESC)',
    );
    await _pool.execute('''
      CREATE TABLE IF NOT EXISTS payment_orders (
        id TEXT PRIMARY KEY,
        user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        plan_code TEXT NOT NULL,
        amount_vnd INT NOT NULL,
        payment_method TEXT NOT NULL DEFAULT 'vietqr',
        qr_payload TEXT NOT NULL,
        status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'paid', 'expired', 'cancelled')),
        expires_at TIMESTAMPTZ NOT NULL,
        paid_at TIMESTAMPTZ,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      )
    ''');
    await _pool.execute('''
      CREATE TABLE IF NOT EXISTS listening_rooms (
        id TEXT PRIMARY KEY,
        code TEXT UNIQUE NOT NULL,
        name TEXT NOT NULL,
        host_user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        current_track_id TEXT REFERENCES tracks(id) ON DELETE SET NULL,
        is_playing BOOLEAN NOT NULL DEFAULT FALSE,
        position_ms INT NOT NULL DEFAULT 0,
        queue_track_ids JSONB NOT NULL DEFAULT '[]'::jsonb,
        is_active BOOLEAN NOT NULL DEFAULT TRUE,
        updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      )
    ''');
    await _pool.execute('''
      CREATE TABLE IF NOT EXISTS listening_room_members (
        room_id TEXT NOT NULL REFERENCES listening_rooms(id) ON DELETE CASCADE,
        user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        joined_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
        PRIMARY KEY (room_id, user_id)
      )
    ''');
    await _pool.execute('''
      CREATE TABLE IF NOT EXISTS listening_room_messages (
        id TEXT PRIMARY KEY,
        room_id TEXT NOT NULL REFERENCES listening_rooms(id) ON DELETE CASCADE,
        user_id TEXT NOT NULL REFERENCES users(id) ON DELETE CASCADE,
        message TEXT NOT NULL,
        created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
      )
    ''');
    await _pool.execute(
      'ALTER TABLE playlists ALTER COLUMN is_public SET DEFAULT FALSE',
    );
    // Remove legacy mock tracks/playlists that have no physical audio file
    await _pool.execute(
      "DELETE FROM tracks WHERE owner_user_id IS NULL AND audio_path LIKE '/api/v1/tracks/%/audio'",
    );
    await _pool.execute(
      "DELETE FROM playlists WHERE is_editorial = TRUE AND id IN ('pl_daily_mood_01', 'pl_chieu_lo_dang', 'pl_troi_giua_thanh_pho')",
    );
  }

  Future<void> close() => _pool.close();

  @override
  Future<AuthRecord?> findAuthByEmail(String email) async {
    final rows = await _pool.execute(
      Sql.named('''
        SELECT u.id, u.email, u.handle, u.display_name, u.avatar_url, u.password_hash, u.plan_tier,
               COALESCE(s.audio_quality, 'auto') AS audio_quality,
               COALESCE(s.sleep_timer_minutes, 0) AS sleep_timer_minutes,
               COALESCE(s.wifi_only_download, TRUE) AS wifi_only_download,
               COALESCE(s.normalize_volume, TRUE) AS normalize_volume,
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
  Future<bool> isHandleTaken(String handle, {String? excludeUserId}) async {
    final rows = await _pool.execute(
      Sql.named('''
        SELECT 1 FROM users
        WHERE LOWER(handle) = LOWER(@handle)
          AND (@excludeId::text IS NULL OR id <> @excludeId)
        LIMIT 1
      '''),
      parameters: {'handle': handle.trim(), 'excludeId': excludeUserId},
    );
    return rows.isNotEmpty;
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
    await _pool.execute(
      Sql.named('''
        INSERT INTO notifications (id, user_id, title, body, is_unread)
        VALUES (@ntfId, @userId, 'Chào mừng đến với Dream', 'Hãy tải lên file nhạc của riêng bạn để bắt đầu nghe nhạc.', TRUE)
      '''),
      parameters: {'ntfId': 'ntf_welcome_$id', 'userId': id},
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
               COALESCE(s.wifi_only_download, TRUE) AS wifi_only_download,
               COALESCE(s.normalize_volume, TRUE) AS normalize_volume,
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
  Future<bool> updateUserPassword({
    required String userId,
    required String currentPasswordHash,
    required String newPasswordHash,
  }) async {
    final res = await _pool.execute(
      Sql.named('''
        UPDATE users
        SET password_hash = @newHash
        WHERE id = @id AND password_hash = @currentHash
      '''),
      parameters: {
        'id': userId,
        'currentHash': currentPasswordHash,
        'newHash': newPasswordHash,
      },
    );
    return res.affectedRows > 0;
  }

  @override
  Future<UserProfile?> updateUserSettings({
    required String userId,
    String? audioQuality,
    int? sleepTimerMinutes,
    bool? wifiOnlyDownload,
    bool? normalizeVolume,
  }) async {
    await _pool.execute(
      Sql.named('''
        INSERT INTO user_settings (user_id, audio_quality, sleep_timer_minutes, wifi_only_download, normalize_volume)
        VALUES (
          @id,
          COALESCE(@quality, 'auto'),
          COALESCE(@timer, 0),
          COALESCE(@wifi, TRUE),
          COALESCE(@normalize, TRUE)
        )
        ON CONFLICT (user_id) DO UPDATE
        SET audio_quality = COALESCE(@quality, user_settings.audio_quality),
            sleep_timer_minutes = COALESCE(@timer, user_settings.sleep_timer_minutes),
            wifi_only_download = COALESCE(@wifi, user_settings.wifi_only_download),
            normalize_volume = COALESCE(@normalize, user_settings.normalize_volume)
      '''),
      parameters: {
        'id': userId,
        'quality': audioQuality,
        'timer': sleepTimerMinutes,
        'wifi': wifiOnlyDownload,
        'normalize': normalizeVolume,
      },
    );
    return getUserProfile(userId);
  }

  @override
  Future<UserProfile?> upgradeToPlus(
    String userId, {
    String planCode = 'dream_plus_monthly',
  }) async {
    final periodDays = planCode == 'dream_plus_yearly' ? 365 : 30;
    await _pool.execute(
      Sql.named("UPDATE users SET plan_tier = 'plus' WHERE id = @id"),
      parameters: {'id': userId},
    );
    await _pool.execute(
      Sql.named('''
        INSERT INTO subscriptions (id, user_id, plan_code, status, current_period_end)
        VALUES (@subId, @userId, @planCode, 'active', NOW() + (@days || ' days')::interval)
        ON CONFLICT (user_id) DO UPDATE
        SET plan_code = @planCode,
            status = 'active',
            current_period_end = NOW() + (@days || ' days')::interval
      '''),
      parameters: {
        'subId': 'sub_$userId',
        'userId': userId,
        'planCode': planCode,
        'days': '$periodDays',
      },
    );
    return getUserProfile(userId);
  }

  @override
  Future<UserProfile?> cancelSubscription(String userId) async {
    await _pool.execute(
      Sql.named("UPDATE users SET plan_tier = 'free' WHERE id = @id"),
      parameters: {'id': userId},
    );
    await _pool.execute(
      Sql.named("UPDATE subscriptions SET status = 'cancelled' WHERE user_id = @id"),
      parameters: {'id': userId},
    );
    return getUserProfile(userId);
  }

  @override
  Future<UserSessionItem> createUserSession({
    required String userId,
    required String refreshTokenHash,
    String deviceLabel = 'Dream Client',
    required DateTime expiresAt,
  }) async {
    final id = 'ses_${DateTime.now().microsecondsSinceEpoch}';
    await _pool.execute(
      Sql.named('''
        INSERT INTO user_sessions (id, user_id, refresh_token_hash, device_label, revoked, expires_at)
        VALUES (@id, @userId, @hash, @device, FALSE, @exp)
      '''),
      parameters: {
        'id': id,
        'userId': userId,
        'hash': refreshTokenHash,
        'device': deviceLabel,
        'exp': expiresAt.toUtc(),
      },
    );
    final rows = await _pool.execute(
      Sql.named('SELECT id, user_id, device_label, revoked, expires_at, created_at FROM user_sessions WHERE id = @id'),
      parameters: {'id': id},
    );
    final m = rows.first.toColumnMap();
    return UserSessionItem(
      id: m['id'] as String,
      userId: m['user_id'] as String,
      deviceLabel: m['device_label'] as String,
      revoked: m['revoked'] as bool? ?? false,
      expiresAt: (m['expires_at'] as DateTime).toUtc().toIso8601String(),
      createdAt: (m['created_at'] as DateTime).toUtc().toIso8601String(),
    );
  }

  @override
  Future<bool> isUserSessionActive(String refreshTokenHash) async {
    final rows = await _pool.execute(
      Sql.named('''
        SELECT 1 FROM user_sessions
        WHERE refresh_token_hash = @hash AND revoked = FALSE AND expires_at > NOW()
        LIMIT 1
      '''),
      parameters: {'hash': refreshTokenHash},
    );
    return rows.isNotEmpty;
  }

  @override
  Future<void> revokeUserSessionByHash(String refreshTokenHash) async {
    await _pool.execute(
      Sql.named('UPDATE user_sessions SET revoked = TRUE WHERE refresh_token_hash = @hash'),
      parameters: {'hash': refreshTokenHash},
    );
  }

  @override
  Future<void> revokeAllUserSessions(String userId) async {
    await _pool.execute(
      Sql.named('UPDATE user_sessions SET revoked = TRUE WHERE user_id = @userId'),
      parameters: {'userId': userId},
    );
  }

  @override
  Future<List<UserSessionItem>> listUserSessions(String userId) async {
    final rows = await _pool.execute(
      Sql.named('''
        SELECT id, user_id, device_label, revoked, expires_at, created_at
        FROM user_sessions
        WHERE user_id = @userId AND revoked = FALSE AND expires_at > NOW()
        ORDER BY created_at DESC
      '''),
      parameters: {'userId': userId},
    );
    return rows.map((r) {
      final m = r.toColumnMap();
      return UserSessionItem(
        id: m['id'] as String,
        userId: m['user_id'] as String,
        deviceLabel: m['device_label'] as String,
        revoked: m['revoked'] as bool? ?? false,
        expiresAt: (m['expires_at'] as DateTime).toUtc().toIso8601String(),
        createdAt: (m['created_at'] as DateTime).toUtc().toIso8601String(),
      );
    }).toList();
  }

  @override
  Future<PaymentOrder?> createQrPaymentOrder({
    required String userId,
    required String planCode,
    String paymentMethod = 'vietqr',
  }) async {
    final plan = DreamSubscriptionCatalog.findPurchasablePlan(planCode);
    if (plan == null) return null;

    final orderId = 'ord_${DateTime.now().microsecondsSinceEpoch}';
    final qrPayload = DreamSubscriptionCatalog.buildVietQrPayload(
      orderId: orderId,
      amountVnd: plan.priceVnd,
    );

    await _pool.execute(
      Sql.named('''
        INSERT INTO payment_orders (id, user_id, plan_code, amount_vnd, payment_method, qr_payload, status, expires_at)
        VALUES (@id, @userId, @planCode, @amount, @method, @qrPayload, 'pending', NOW() + interval '15 minutes')
      '''),
      parameters: {
        'id': orderId,
        'userId': userId,
        'planCode': plan.code,
        'amount': plan.priceVnd,
        'method': paymentMethod,
        'qrPayload': qrPayload,
      },
    );
    return getPaymentOrder(userId, orderId);
  }

  @override
  Future<PaymentOrder?> getPaymentOrder(String userId, String orderId) async {
    await _pool.execute(
      Sql.named('''
        UPDATE payment_orders
        SET status = 'expired'
        WHERE id = @id AND user_id = @userId AND status = 'pending' AND expires_at < NOW()
      '''),
      parameters: {'id': orderId, 'userId': userId},
    );
    final rows = await _pool.execute(
      Sql.named('''
        SELECT id, user_id, plan_code, amount_vnd, payment_method, qr_payload, status, expires_at, paid_at
        FROM payment_orders
        WHERE id = @id AND user_id = @userId
        LIMIT 1
      '''),
      parameters: {'id': orderId, 'userId': userId},
    );
    if (rows.isEmpty) return null;
    final m = rows.first.toColumnMap();
    final id = m['id'] as String;
    final planCode = m['plan_code'] as String;
    return PaymentOrder(
      id: id,
      userId: m['user_id'] as String,
      planCode: planCode,
      planName: DreamSubscriptionCatalog.planNameFor(planCode),
      amountVnd: (m['amount_vnd'] as num).toInt(),
      paymentMethod: m['payment_method'] as String,
      qrPayload: m['qr_payload'] as String,
      bankName: DreamSubscriptionCatalog.bankName,
      accountNumber: DreamSubscriptionCatalog.accountNumber,
      accountName: DreamSubscriptionCatalog.accountName,
      transferContent: DreamSubscriptionCatalog.buildTransferContent(id),
      status: m['status'] as String,
      expiresAt: (m['expires_at'] as DateTime).toUtc().toIso8601String(),
      paidAt: (m['paid_at'] as DateTime?)?.toUtc().toIso8601String(),
    );
  }

  @override
  Future<PaymentOrderMutationResult> confirmPaymentOrder(String userId, String orderId) async {
    final order = await getPaymentOrder(userId, orderId);
    if (order == null) {
      return const PaymentOrderMutationResult(status: MutationStatus.notFound);
    }
    if (order.status == 'cancelled' || order.status == 'expired') {
      return PaymentOrderMutationResult(status: MutationStatus.conflict, order: order);
    }
    if (order.status != 'paid') {
      await _pool.execute(
        Sql.named('''
          UPDATE payment_orders
          SET status = 'paid', paid_at = NOW()
          WHERE id = @id AND user_id = @userId
        '''),
        parameters: {'id': orderId, 'userId': userId},
      );
    }
    final user = await upgradeToPlus(userId, planCode: order.planCode);
    final updatedOrder = await getPaymentOrder(userId, orderId);
    return PaymentOrderMutationResult(
      status: MutationStatus.ok,
      order: updatedOrder,
      user: user,
    );
  }

  @override
  Future<PaymentOrderMutationResult> cancelPaymentOrder(String userId, String orderId) async {
    final order = await getPaymentOrder(userId, orderId);
    if (order == null) {
      return const PaymentOrderMutationResult(status: MutationStatus.notFound);
    }
    if (order.status != 'pending') {
      return PaymentOrderMutationResult(status: MutationStatus.conflict, order: order);
    }
    await _pool.execute(
      Sql.named('''
        UPDATE payment_orders
        SET status = 'cancelled'
        WHERE id = @id AND user_id = @userId
      '''),
      parameters: {'id': orderId, 'userId': userId},
    );
    return PaymentOrderMutationResult(
      status: MutationStatus.ok,
      order: await getPaymentOrder(userId, orderId),
    );
  }

  @override
  Future<DiscoverPayload> getDiscover({
    required String userId,
    required String moodSlug,
  }) async {
    final nowUtc = DateTime.now().toUtc();
    final cacheKey = '$userId|$moodSlug';
    final cached = _discoverCache[cacheKey];
    if (cached != null && nowUtc.isBefore(cached.expiresAt)) {
      return cached.payload;
    }

    if (userId.isEmpty) {
      final results = await Future.wait<dynamic>([
        _pool.execute(
          "SELECT id, slug, name FROM moods_genres WHERE kind = 'mood' ORDER BY sort_order ASC",
        ),
        getTasteMatches(userId: userId, moodSlug: moodSlug),
      ]);
      final moodRows = results[0] as Result;
      final tasteMatches = results[1] as List<PlaylistItem>;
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
      final payload = DiscoverPayload(
        moods: moods,
        heroMix: tasteMatches.isNotEmpty ? tasteMatches.first : null,
        tasteMatches: tasteMatches,
        featuredTracks: const <TrackItem>[],
      );
      _putDiscoverCache(cacheKey, payload, nowUtc);
      return payload;
    }

    // Run all 5 read queries in parallel and query `tracks` only ONCE.
    final results = await Future.wait<dynamic>([
      _pool.execute(
        "SELECT id, slug, name FROM moods_genres WHERE kind = 'mood' ORDER BY sort_order ASC",
      ),
      getTasteMatches(userId: userId, moodSlug: moodSlug),
      _queryTracks(viewerUserId: userId),
      _pool.execute(
        Sql.named('''
          SELECT track_id, MAX(played_at) AS last_played
          FROM listening_history
          WHERE user_id = @userId
          GROUP BY track_id
          ORDER BY last_played DESC
          LIMIT 12
        '''),
        parameters: {'userId': userId},
      ),
      _pool.execute(
        Sql.named('SELECT track_id, download_count FROM user_downloads WHERE user_id = @userId'),
        parameters: {'userId': userId},
      ),
    ]);

    final moodRows = results[0] as Result;
    final tasteMatches = results[1] as List<PlaylistItem>;
    final allVisibleTracks = results[2] as List<TrackItem>;
    final recentRows = results[3] as Result;
    final dlRows = results[4] as Result;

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

    bool matchesMood(TrackItem t) => moodSlug == 'for_you' || t.moodTags.contains(moodSlug);

    final allVisibleById = {for (final t in allVisibleTracks) t.id: t};
    final visibleMoodTracks = allVisibleTracks.where(matchesMood).toList();
    final tracks = visibleMoodTracks.where((t) => t.ownerUserId == userId).toList();

    // 1. Recently played for this user
    final recentlyPlayed = <TrackItem>[];
    for (final r in recentRows) {
      final tid = r.toColumnMap()['track_id'] as String;
      final item = allVisibleById[tid];
      if (item != null) recentlyPlayed.add(item);
    }

    // 2. Per-user download counts + preference signals for Scoring v2
    final userDownloadCounts = <String, int>{};
    for (final r in dlRows) {
      final m = r.toColumnMap();
      userDownloadCounts[m['track_id'] as String] =
          (m['download_count'] as num? ?? 1).toInt();
    }

    final genreWeights = <String, int>{};
    final artistWeights = <String, int>{};
    for (final t in allVisibleTracks) {
      if (t.isLiked) {
        genreWeights[t.genreSlug] = (genreWeights[t.genreSlug] ?? 0) + 5;
        artistWeights[t.artistName] = (artistWeights[t.artistName] ?? 0) + 4;
      }
      if (t.isDownloaded) {
        genreWeights[t.genreSlug] = (genreWeights[t.genreSlug] ?? 0) + 4;
        artistWeights[t.artistName] = (artistWeights[t.artistName] ?? 0) + 3;
      }
    }
    for (final t in recentlyPlayed) {
      genreWeights[t.genreSlug] = (genreWeights[t.genreSlug] ?? 0) + 2;
      artistWeights[t.artistName] = (artistWeights[t.artistName] ?? 0) + 2;
    }

    final sortedRecommended = [...visibleMoodTracks]
      ..sort((a, b) {
        int freshness(TrackItem t) {
          final dt = DateTime.tryParse(t.createdAt);
          if (dt == null) return 0;
          final ageDays = nowUtc.difference(dt.toUtc()).inDays;
          return ageDays <= 7 ? 4 : (ageDays <= 30 ? 2 : 0);
        }

        int score(TrackItem t) =>
            (genreWeights[t.genreSlug] ?? 0) +
            (artistWeights[t.artistName] ?? 0) +
            (t.isLiked ? 3 : 0) +
            (t.isDownloaded ? 2 : 0) +
            t.downloadCount +
            t.playCount +
            freshness(t) -
            (t.skipCount * 3);
        return score(b).compareTo(score(a));
      });
    final recommendedTracks = _diversifyByArtist(sortedRecommended);

    final topDownloadedTracks = allVisibleTracks
        .where((t) => (userDownloadCounts[t.id] ?? 0) > 0 || t.downloadCount > 0)
        .toList()
      ..sort((a, b) {
        final aScore = (userDownloadCounts[a.id] ?? 0) * 10 + a.downloadCount;
        final bScore = (userDownloadCounts[b.id] ?? 0) * 10 + b.downloadCount;
        return bScore.compareTo(aScore);
      });

    final trendingPublicTracks = allVisibleTracks
        .where((t) => t.visibility == 'public')
        .toList()
      ..sort((a, b) => (b.playCount + b.downloadCount * 2 - b.skipCount)
          .compareTo(a.playCount + a.downloadCount * 2 - a.skipCount));

    final payload = DiscoverPayload(
      moods: moods,
      heroMix: tasteMatches.isNotEmpty ? tasteMatches.first : null,
      tasteMatches: tasteMatches,
      featuredTracks: tracks,
      recentlyPlayed: recentlyPlayed,
      recommendedTracks: recommendedTracks.take(12).toList(),
      topDownloadedTracks: topDownloadedTracks.take(12).toList(),
      trendingPublicTracks: trendingPublicTracks.take(12).toList(),
    );
    _putDiscoverCache(cacheKey, payload, nowUtc);
    return payload;
  }

  void _putDiscoverCache(String key, DiscoverPayload payload, DateTime nowUtc) {
    if (_discoverCache.length >= _maxDiscoverCacheEntries) {
      _discoverCache.remove(_discoverCache.keys.first);
    }
    _discoverCache[key] = _DiscoverCacheEntry(
      payload: payload,
      expiresAt: nowUtc.add(_discoverCacheTtl),
    );
  }

  @override
  Future<List<PlaylistItem>> getTasteMatches({
    required String userId,
    String moodSlug = 'for_you',
    int limit = 20,
    int offset = 0,
  }) async {
    final rows = await _pool.execute(
      Sql.named('''
        SELECT p.*,
               EXISTS(
                 SELECT 1 FROM playlist_tracks pt
                 JOIN user_downloads ud ON ud.track_id = pt.track_id AND ud.user_id = @userId
                 WHERE pt.playlist_id = p.id
               ) AS is_downloaded
        FROM playlists p
        WHERE (p.is_public = TRUE OR p.owner_id = @userId)
          AND (@mood = 'for_you' OR p.mood_slug = @mood)
        ORDER BY p.updated_at DESC
        LIMIT @limit OFFSET @offset
      '''),
      parameters: {
        'userId': userId,
        'mood': moodSlug,
        'limit': limit,
        'offset': offset,
      },
    );
    return rows.map((r) => _mapPlaylist(r.toColumnMap())).toList();
  }

  @override
  Future<List<NotificationItem>> getNotifications(String userId) async {
    final rows = await _pool.execute(
      Sql.named('''
        SELECT id, title, body, is_unread, created_at
        FROM notifications
        WHERE user_id = @userId
        ORDER BY created_at DESC
        LIMIT 30
      '''),
      parameters: {'userId': userId},
    );
    return rows.map((r) {
      final m = r.toColumnMap();
      return NotificationItem(
        id: m['id'] as String,
        title: m['title'] as String,
        body: m['body'] as String,
        unread: m['is_unread'] as bool? ?? false,
        createdAt: (m['created_at'] as DateTime).toUtc().toIso8601String(),
      );
    }).toList();
  }

  @override
  Future<void> markNotificationsRead(String userId, {String? notificationId}) async {
    await _pool.execute(
      Sql.named('''
        UPDATE notifications
        SET is_unread = FALSE
        WHERE user_id = @userId AND (@ntfId::text IS NULL OR id = @ntfId)
      '''),
      parameters: {'userId': userId, 'ntfId': notificationId},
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
  Future<Map<String, dynamic>?> getGenreDetail(String userId, String slug) async {
    final genres = await getGenres();
    GenreItem? matched;
    for (final g in genres) {
      if (g.slug == slug) {
        matched = g;
        break;
      }
    }
    if (matched == null) return null;

    final tracks = await _queryTracks(viewerUserId: userId, genreSlug: slug);
    final plRows = await _pool.execute(
      Sql.named('''
        SELECT p.*, FALSE AS is_downloaded
        FROM playlists p
        WHERE (p.is_public = TRUE OR p.owner_id = @userId) AND p.genre_label ILIKE @q
        ORDER BY p.updated_at DESC
      '''),
      parameters: {'userId': userId, 'q': '%${matched.name.split(' ').first}%'},
    );
    final playlists = plRows.map((r) => _mapPlaylist(r.toColumnMap())).toList();

    return {
      'genre': matched.toJson(),
      'tracks': tracks.map((t) => t.toJson(viewerUserId: userId)).toList(),
      'playlists': playlists.map((p) => p.toJson()).toList(),
    };
  }

  @override
  Future<Map<String, dynamic>> search({
    required String userId,
    required String query,
    String type = 'all',
  }) async {
    final q = '%${query.trim()}%';
    final tracks = (type == 'all' || type == 'track')
        ? await _queryTracks(viewerUserId: userId, searchLike: q)
        : <TrackItem>[];

    final playlists = <PlaylistItem>[];
    if (type == 'all' || type == 'playlist') {
      final rows = await _pool.execute(
        Sql.named('''
          SELECT p.*, FALSE AS is_downloaded
          FROM playlists p
          WHERE (p.is_public = TRUE OR p.owner_id = @userId)
            AND (p.title ILIKE @q OR p.curator_name ILIKE @q OR p.genre_label ILIKE @q)
          ORDER BY p.updated_at DESC
          LIMIT 20
        '''),
        parameters: {'userId': userId, 'q': q},
      );
      playlists.addAll(rows.map((r) => _mapPlaylist(r.toColumnMap())));
    }

    final artists = <ArtistItem>[];
    if (type == 'all' || type == 'artist') {
      final rows = await _pool.execute(
        Sql.named('''
          SELECT a.id, a.name, a.slug, a.avatar_url, a.verified,
                 EXISTS(SELECT 1 FROM user_follows f WHERE f.user_id = @userId AND f.artist_id = a.id) AS is_following
          FROM artists a
          WHERE a.name ILIKE @q
          ORDER BY a.name ASC
          LIMIT 20
        '''),
        parameters: {'userId': userId, 'q': q},
      );
      artists.addAll(rows.map((r) => _mapArtist(r.toColumnMap())));
    }

    final albums = <AlbumItem>[];
    if (type == 'all' || type == 'album') {
      final rows = await _pool.execute(
        Sql.named('''
          SELECT al.id, al.artist_id, ar.name AS artist_name, al.title, al.cover_url, al.release_date, al.album_type
          FROM albums al
          JOIN artists ar ON ar.id = al.artist_id
          WHERE al.title ILIKE @q OR ar.name ILIKE @q
          ORDER BY al.release_date DESC NULLS LAST
          LIMIT 20
        '''),
        parameters: {'q': q},
      );
      albums.addAll(rows.map((r) => _mapAlbum(r.toColumnMap())));
    }

    return {
      'query': query,
      'tracks': tracks.map((t) => t.toJson(viewerUserId: userId)).toList(),
      'playlists': playlists.map((p) => p.toJson()).toList(),
      'artists': artists.map((a) => a.toJson()).toList(),
      'albums': albums.map((al) => al.toJson()).toList(),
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
      viewerUserId: userId,
      searchLike: hint != null && hint.trim().isNotEmpty ? '%${hint.trim()}%' : null,
    );
    if (tracks.isNotEmpty) return tracks.first;
    final all = await _queryTracks(viewerUserId: userId);
    return all.isEmpty ? null : all.first;
  }

  @override
  Future<TrackItem?> getTrack(String? userId, String trackId) async {
    final list = await _queryTracks(viewerUserId: userId, trackId: trackId);
    return list.isEmpty ? null : list.first;
  }

  @override
  Future<List<TrackItem>> getUserUploadedTracks(String userId) {
    return _queryTracks(viewerUserId: userId, onlyOwnedBy: userId);
  }

  @override
  Future<TrackItem> createUploadedTrack({
    required String trackId,
    required String ownerUserId,
    required String title,
    required String artistName,
    required String albumTitle,
    required int durationMs,
    required String filePath,
    required String originalFilename,
    required String mimeType,
    required int fileSizeBytes,
    required String visibility,
    required String genreSlug,
    required List<String> moodTags,
    String? coverUrl,
    List<LyricLine> lyrics = const [],
  }) async {
    final effectiveCover = (coverUrl != null && coverUrl.trim().isNotEmpty)
        ? coverUrl.trim()
        : 'https://picsum.photos/seed/$trackId/400/400';
    final lyricsJson = jsonEncode(lyrics.map((l) => l.toJson()).toList());
    await _pool.execute(
      Sql.named('''
        INSERT INTO tracks (
          id, owner_user_id, title, artist_name, album_title, duration_ms,
          audio_path, original_filename, mime_type, file_size_bytes, visibility,
          cover_url, lyrics_synced, mood_tags, genre_slug
        )
        VALUES (
          @id, @ownerId, @title, @artistName, @albumTitle, @durationMs,
          @filePath, @origName, @mimeType, @sizeBytes, @visibility,
          @coverUrl, @lyrics::jsonb, @moodTags, @genreSlug
        )
      '''),
      parameters: {
        'id': trackId,
        'ownerId': ownerUserId,
        'title': title,
        'artistName': artistName,
        'albumTitle': albumTitle,
        'durationMs': durationMs,
        'filePath': filePath,
        'origName': originalFilename,
        'mimeType': mimeType,
        'sizeBytes': fileSizeBytes,
        'visibility': visibility,
        'coverUrl': effectiveCover,
        'lyrics': lyricsJson,
        'moodTags': moodTags,
        'genreSlug': genreSlug,
      },
    );
    _invalidateDiscoverCache(
      userId: ownerUserId,
      clearAll: visibility == 'public',
    );
    return (await getTrack(ownerUserId, trackId))!;
  }

  @override
  Future<TrackMutationResult> updateTrackMetadata({
    required String userId,
    required String trackId,
    String? title,
    String? artistName,
    String? albumTitle,
    String? visibility,
    String? genreSlug,
    String? coverUrl,
    List<LyricLine>? lyrics,
  }) async {
    final existing = await _pool.execute(
      Sql.named('SELECT owner_user_id FROM tracks WHERE id = @id LIMIT 1'),
      parameters: {'id': trackId},
    );
    if (existing.isEmpty) return const TrackMutationResult(status: MutationStatus.notFound);
    if (existing.first.toColumnMap()['owner_user_id'] != userId) {
      return const TrackMutationResult(status: MutationStatus.forbidden);
    }
    final lyricsJson = lyrics != null
        ? jsonEncode(lyrics.map((l) => l.toJson()).toList())
        : null;
    await _pool.execute(
      Sql.named('''
        UPDATE tracks
        SET title = COALESCE(@title, title),
            artist_name = COALESCE(@artistName, artist_name),
            album_title = COALESCE(@albumTitle, album_title),
            visibility = COALESCE(@visibility, visibility),
            genre_slug = COALESCE(@genreSlug, genre_slug),
            cover_url = COALESCE(@coverUrl, cover_url),
            lyrics_synced = COALESCE(@lyrics::jsonb, lyrics_synced)
        WHERE id = @id
      '''),
      parameters: {
        'id': trackId,
        'title': title?.trim(),
        'artistName': artistName?.trim(),
        'albumTitle': albumTitle?.trim(),
        'visibility': visibility,
        'genreSlug': genreSlug,
        'coverUrl': coverUrl?.trim(),
        'lyrics': lyricsJson,
      },
    );
    _invalidateDiscoverCache(clearAll: true);
    return TrackMutationResult(
      status: MutationStatus.ok,
      track: await getTrack(userId, trackId),
    );
  }

  @override
  Future<TrackMutationResult> deleteUploadedTrack(String userId, String trackId) async {
    final existing = await getTrack(userId, trackId);
    if (existing == null) {
      final anyRow = await _pool.execute(
        Sql.named('SELECT 1 FROM tracks WHERE id = @id LIMIT 1'),
        parameters: {'id': trackId},
      );
      return TrackMutationResult(
        status: anyRow.isEmpty ? MutationStatus.notFound : MutationStatus.forbidden,
      );
    }
    if (existing.ownerUserId != userId) {
      return const TrackMutationResult(status: MutationStatus.forbidden);
    }
    await _pool.execute(
      Sql.named('DELETE FROM tracks WHERE id = @id AND owner_user_id = @userId'),
      parameters: {'id': trackId, 'userId': userId},
    );
    _invalidateDiscoverCache(clearAll: true);
    return TrackMutationResult(status: MutationStatus.ok, track: existing);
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
  Future<List<TrackItem>> getRadioTracks({
    required String userId,
    required String seedTrackId,
    int limit = 15,
  }) async {
    final seed = await getTrack(userId, seedTrackId);
    final visible = await _queryTracks(viewerUserId: userId);
    if (visible.isEmpty) return const [];
    visible.sort((a, b) {
      int score(TrackItem t) {
        if (t.id == seedTrackId) return 1000;
        var s = t.playCount + t.downloadCount;
        if (seed != null) {
          if (t.genreSlug == seed.genreSlug) s += 20;
          if (t.artistName == seed.artistName) s += 15;
        }
        return s;
      }
      return score(b).compareTo(score(a));
    });
    return visible.take(limit).toList();
  }

  @override
  Future<void> reportTrack({
    required String userId,
    required String trackId,
    required String reason,
  }) async {
    final id = 'rep_${DateTime.now().microsecondsSinceEpoch}';
    await _pool.execute(
      Sql.named('''
        INSERT INTO track_reports (id, track_id, user_id, reason)
        VALUES (@id, @trackId, @userId, @reason)
      '''),
      parameters: {'id': id, 'trackId': trackId, 'userId': userId, 'reason': reason},
    );
  }

  @override
  Future<void> recordPlayEvent({
    required String userId,
    required String trackId,
    required int playedMs,
    required String source,
    bool skipped = false,
  }) async {
    final track = await getTrack(userId, trackId);
    if (track == null) return;
    if (skipped) {
      await _pool.execute(
        Sql.named('UPDATE tracks SET skip_count = skip_count + 1 WHERE id = @trackId'),
        parameters: {'trackId': trackId},
      );
      _invalidateDiscoverCache(userId: userId, clearAll: track.visibility == 'public');
      return;
    }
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
    _invalidateDiscoverCache(userId: userId);
  }

  @override
  Future<List<ListeningHistoryEntry>> getListeningHistory(
    String userId, {
    int limit = 20,
  }) async {
    final rows = await _pool.execute(
      Sql.named('''
        SELECT lh.track_id, lh.played_ms, lh.source, lh.played_at
        FROM listening_history lh
        WHERE lh.user_id = @userId
        ORDER BY lh.played_at DESC
        LIMIT @limit
      '''),
      parameters: {'userId': userId, 'limit': limit},
    );

    final result = <ListeningHistoryEntry>[];
    for (final r in rows) {
      final m = r.toColumnMap();
      final track = await getTrack(userId, m['track_id'] as String);
      if (track != null) {
        result.add(
          ListeningHistoryEntry(
            track: track,
            playedMs: (m['played_ms'] as num).toInt(),
            source: m['source'] as String,
            playedAt: (m['played_at'] as DateTime).toUtc().toIso8601String(),
          ),
        );
      }
    }
    return result;
  }

  @override
  Future<ArtistItem?> getArtist(String userId, String artistId) async {
    final rows = await _pool.execute(
      Sql.named('''
        SELECT a.id, a.name, a.slug, a.avatar_url, a.verified,
               EXISTS(SELECT 1 FROM user_follows f WHERE f.user_id = @userId AND f.artist_id = a.id) AS is_following
        FROM artists a
        WHERE a.id = @artistId
        LIMIT 1
      '''),
      parameters: {'userId': userId, 'artistId': artistId},
    );
    if (rows.isEmpty) return null;
    final base = _mapArtist(rows.first.toColumnMap());
    final topTracks = await _queryTracks(viewerUserId: userId, artistId: artistId);
    final albumRows = await _pool.execute(
      Sql.named('''
        SELECT al.id, al.artist_id, ar.name AS artist_name, al.title, al.cover_url, al.release_date, al.album_type
        FROM albums al
        JOIN artists ar ON ar.id = al.artist_id
        WHERE al.artist_id = @artistId
        ORDER BY al.release_date DESC NULLS LAST
      '''),
      parameters: {'artistId': artistId},
    );
    return ArtistItem(
      id: base.id,
      name: base.name,
      slug: base.slug,
      avatarUrl: base.avatarUrl,
      verified: base.verified,
      isFollowing: base.isFollowing,
      topTracks: topTracks,
      albums: albumRows.map((r) => _mapAlbum(r.toColumnMap())).toList(),
    );
  }

  @override
  Future<bool> setArtistFollowed(String userId, String artistId, bool followed) async {
    final exists = await _pool.execute(
      Sql.named('SELECT 1 FROM artists WHERE id = @id LIMIT 1'),
      parameters: {'id': artistId},
    );
    if (exists.isEmpty) return false;
    if (followed) {
      await _pool.execute(
        Sql.named('''
          INSERT INTO user_follows (user_id, artist_id)
          VALUES (@userId, @artistId)
          ON CONFLICT DO NOTHING
        '''),
        parameters: {'userId': userId, 'artistId': artistId},
      );
    } else {
      await _pool.execute(
        Sql.named('DELETE FROM user_follows WHERE user_id = @userId AND artist_id = @artistId'),
        parameters: {'userId': userId, 'artistId': artistId},
      );
    }
    return true;
  }

  @override
  Future<AlbumItem?> getAlbum(String userId, String albumId) async {
    final rows = await _pool.execute(
      Sql.named('''
        SELECT al.id, al.artist_id, ar.name AS artist_name, al.title, al.cover_url, al.release_date, al.album_type
        FROM albums al
        JOIN artists ar ON ar.id = al.artist_id
        WHERE al.id = @albumId
        LIMIT 1
      '''),
      parameters: {'albumId': albumId},
    );
    if (rows.isEmpty) return null;
    final base = _mapAlbum(rows.first.toColumnMap());
    final tracks = await _queryTracks(viewerUserId: userId, albumId: albumId);
    return AlbumItem(
      id: base.id,
      artistId: base.artistId,
      artistName: base.artistName,
      title: base.title,
      coverUrl: base.coverUrl,
      releaseDate: base.releaseDate,
      albumType: base.albumType,
      tracks: tracks,
    );
  }

  @override
  Future<PlayerStateSnapshot> getPlayerState(String userId) async {
    final rows = await _pool.execute(
      Sql.named('''
        SELECT current_track_id, position_ms, is_playing, queue_track_ids
        FROM player_states
        WHERE user_id = @userId
        LIMIT 1
      '''),
      parameters: {'userId': userId},
    );
    if (rows.isEmpty) {
      return const PlayerStateSnapshot(
        currentTrackId: null,
        positionMs: 0,
        isPlaying: false,
        queueTrackIds: [],
      );
    }
    final m = rows.first.toColumnMap();
    final rawQueue = m['queue_track_ids'];
    final queueList = (rawQueue is String ? jsonDecode(rawQueue) : rawQueue) as List? ?? const [];
    return PlayerStateSnapshot(
      currentTrackId: m['current_track_id'] as String?,
      positionMs: (m['position_ms'] as num? ?? 0).toInt(),
      isPlaying: m['is_playing'] as bool? ?? false,
      queueTrackIds: queueList.cast<String>(),
    );
  }

  @override
  Future<PlayerStateSnapshot> savePlayerState(
    String userId,
    PlayerStateSnapshot state,
  ) async {
    await _pool.execute(
      Sql.named('''
        INSERT INTO player_states (user_id, current_track_id, position_ms, is_playing, queue_track_ids, updated_at)
        VALUES (@userId, @trackId, @pos, @playing, @queue::jsonb, NOW())
        ON CONFLICT (user_id) DO UPDATE
        SET current_track_id = @trackId,
            position_ms = @pos,
            is_playing = @playing,
            queue_track_ids = @queue::jsonb,
            updated_at = NOW()
      '''),
      parameters: {
        'userId': userId,
        'trackId': state.currentTrackId,
        'pos': state.positionMs,
        'playing': state.isPlaying,
        'queue': jsonEncode(state.queueTrackIds),
      },
    );
    return state;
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
        WHERE p.owner_id = @userId
        ORDER BY $orderBy
      '''),
      parameters: {'userId': userId},
    );

    final playlists = rows.map((r) => _mapPlaylist(r.toColumnMap())).where((p) {
      if (filterType == 'album') return p.isEditorial;
      return true;
    }).toList();

    final artistRows = await _pool.execute(
      Sql.named('''
        SELECT a.id, a.name, a.slug, a.avatar_url, a.verified, TRUE AS is_following
        FROM artists a
        JOIN user_follows f ON f.artist_id = a.id
        WHERE f.user_id = @userId
        ORDER BY f.followed_at DESC
      '''),
      parameters: {'userId': userId},
    );

    final albumRows = await _pool.execute('''
      SELECT al.id, al.artist_id, ar.name AS artist_name, al.title, al.cover_url, al.release_date, al.album_type
      FROM albums al
      JOIN artists ar ON ar.id = al.artist_id
      ORDER BY al.release_date DESC NULLS LAST
    ''');

    return LibraryOverview(
      likedCount: liked.length,
      downloadedCount: downloaded.length,
      playlists: playlists,
      likedTracks: liked,
      downloadedTracks: downloaded,
      followedArtists: artistRows.map((r) => _mapArtist(r.toColumnMap())).toList(),
      albums: albumRows.map((r) => _mapAlbum(r.toColumnMap())).toList(),
    );
  }

  @override
  Future<List<TrackItem>> getLikedTracks(String userId) {
    return _queryTracks(viewerUserId: userId, onlyLiked: true);
  }

  @override
  Future<bool> setTrackLiked(String userId, String trackId, bool liked) async {
    final track = await getTrack(userId, trackId);
    if (track == null) return false;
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
    _invalidateDiscoverCache(userId: userId);
    return true;
  }

  @override
  Future<List<TrackItem>> getDownloadedTracks(String userId) {
    return _queryTracks(viewerUserId: userId, onlyDownloaded: true);
  }

  @override
  Future<bool> setTrackDownloaded(String userId, String trackId, bool downloaded) async {
    final track = await getTrack(userId, trackId);
    if (track == null) return false;
    if (downloaded) {
      await _pool.execute(
        Sql.named('''
          INSERT INTO user_downloads (user_id, track_id, quality, size_bytes, download_count, downloaded_at)
          VALUES (@userId, @trackId, 'high', @sizeBytes, 1, NOW())
          ON CONFLICT (user_id, track_id) DO UPDATE
          SET download_count = user_downloads.download_count + 1,
              downloaded_at = NOW()
        '''),
        parameters: {
          'userId': userId,
          'trackId': trackId,
          'sizeBytes': track.fileSizeBytes,
        },
      );
      await _pool.execute(
        Sql.named('UPDATE tracks SET download_count = download_count + 1 WHERE id = @trackId'),
        parameters: {'trackId': trackId},
      );
    } else {
      await _pool.execute(
        Sql.named('DELETE FROM user_downloads WHERE user_id = @userId AND track_id = @trackId'),
        parameters: {'userId': userId, 'trackId': trackId},
      );
    }
    _invalidateDiscoverCache(userId: userId, clearAll: track.visibility == 'public');
    return true;
  }

  @override
  Future<PlaylistItem?> getPlaylist(String userId, String playlistId) async {
    final rows = await _pool.execute(
      Sql.named('SELECT p.*, FALSE AS is_downloaded FROM playlists p WHERE p.id = @id LIMIT 1'),
      parameters: {'id': playlistId},
    );
    if (rows.isEmpty) return null;
    final base = _mapPlaylist(rows.first.toColumnMap());
    if (!base.isPublic && base.ownerId != userId) return null;
    final tracks = await _queryTracks(viewerUserId: userId, playlistId: playlistId);
    return PlaylistItem(
      id: base.id,
      ownerId: base.ownerId,
      curatorName: base.curatorName,
      title: base.title,
      description: base.description,
      coverUrl: base.coverUrl,
      badgeLabel: base.badgeLabel,
      genreLabel: base.genreLabel,
      trackCount: tracks.length,
      isEditorial: base.isEditorial,
      isDownloaded: tracks.any((t) => t.isDownloaded),
      moodSlug: base.moodSlug,
      isPublic: base.isPublic,
      tracks: tracks,
    );
  }

  @override
  Future<PlaylistItem> createPlaylist({
    required String userId,
    required String title,
    String description = '',
    bool isPublic = false,
  }) async {
    final id = 'pl_${DateTime.now().microsecondsSinceEpoch}';
    final coverUrl = 'https://picsum.photos/seed/$id/400/400';
    await _pool.execute(
      Sql.named('''
        INSERT INTO playlists (id, owner_id, curator_name, title, description, cover_url, genre_label, display_track_count, is_editorial, is_public)
        VALUES (@id, @ownerId, 'Của bạn', @title, @description, @coverUrl, 'Của bạn', 0, FALSE, @isPublic)
      '''),
      parameters: {
        'id': id,
        'ownerId': userId,
        'title': title.trim(),
        'description': description.trim(),
        'coverUrl': coverUrl,
        'isPublic': isPublic,
      },
    );
    return (await getPlaylist(userId, id))!;
  }

  @override
  Future<PlaylistMutationResult> updatePlaylist({
    required String userId,
    required String playlistId,
    String? title,
    String? description,
    bool? isPublic,
  }) async {
    final existing = await _pool.execute(
      Sql.named('SELECT owner_id, is_editorial FROM playlists WHERE id = @id LIMIT 1'),
      parameters: {'id': playlistId},
    );
    if (existing.isEmpty) {
      return const PlaylistMutationResult(status: MutationStatus.notFound);
    }
    final m = existing.first.toColumnMap();
    if (m['owner_id'] != userId || (m['is_editorial'] as bool? ?? false)) {
      return const PlaylistMutationResult(status: MutationStatus.forbidden);
    }
    await _pool.execute(
      Sql.named('''
        UPDATE playlists
        SET title = COALESCE(@title, title),
            description = COALESCE(@description, description),
            is_public = COALESCE(@isPublic, is_public),
            updated_at = NOW()
        WHERE id = @id
      '''),
      parameters: {
        'id': playlistId,
        'title': title?.trim(),
        'description': description?.trim(),
        'isPublic': isPublic,
      },
    );
    return PlaylistMutationResult(
      status: MutationStatus.ok,
      playlist: await getPlaylist(userId, playlistId),
    );
  }

  @override
  Future<PlaylistMutationResult> addTrackToPlaylist({
    required String userId,
    required String playlistId,
    required String trackId,
  }) async {
    final existing = await _pool.execute(
      Sql.named('SELECT owner_id, is_editorial FROM playlists WHERE id = @id LIMIT 1'),
      parameters: {'id': playlistId},
    );
    final track = await getTrack(userId, trackId);
    if (existing.isEmpty || track == null) {
      return const PlaylistMutationResult(status: MutationStatus.notFound);
    }
    final m = existing.first.toColumnMap();
    if (m['owner_id'] != userId || (m['is_editorial'] as bool? ?? false)) {
      return const PlaylistMutationResult(status: MutationStatus.forbidden);
    }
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
    return PlaylistMutationResult(
      status: MutationStatus.ok,
      playlist: await getPlaylist(userId, playlistId),
    );
  }

  @override
  Future<PlaylistMutationResult> removeTrackFromPlaylist({
    required String userId,
    required String playlistId,
    required String trackId,
  }) async {
    final existing = await _pool.execute(
      Sql.named('SELECT owner_id, is_editorial FROM playlists WHERE id = @id LIMIT 1'),
      parameters: {'id': playlistId},
    );
    if (existing.isEmpty) {
      return const PlaylistMutationResult(status: MutationStatus.notFound);
    }
    final m = existing.first.toColumnMap();
    if (m['owner_id'] != userId || (m['is_editorial'] as bool? ?? false)) {
      return const PlaylistMutationResult(status: MutationStatus.forbidden);
    }
    await _pool.execute(
      Sql.named('DELETE FROM playlist_tracks WHERE playlist_id = @playlistId AND track_id = @trackId'),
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
    return PlaylistMutationResult(
      status: MutationStatus.ok,
      playlist: await getPlaylist(userId, playlistId),
    );
  }

  @override
  Future<PlaylistMutationResult> downloadPlaylist({
    required String userId,
    required String playlistId,
  }) async {
    final existing = await _pool.execute(
      Sql.named('SELECT id FROM playlists WHERE id = @id LIMIT 1'),
      parameters: {'id': playlistId},
    );
    if (existing.isEmpty) {
      return const PlaylistMutationResult(status: MutationStatus.notFound);
    }
    await _pool.execute(
      Sql.named('''
        INSERT INTO user_downloads (user_id, track_id, quality)
        SELECT @userId, pt.track_id, 'high'
        FROM playlist_tracks pt
        WHERE pt.playlist_id = @playlistId
        ON CONFLICT DO NOTHING
      '''),
      parameters: {'userId': userId, 'playlistId': playlistId},
    );
    return PlaylistMutationResult(
      status: MutationStatus.ok,
      playlist: await getPlaylist(userId, playlistId),
    );
  }

  @override
  Future<MutationStatus> deletePlaylist(String userId, String playlistId) async {
    final existing = await _pool.execute(
      Sql.named('SELECT owner_id, is_editorial FROM playlists WHERE id = @id LIMIT 1'),
      parameters: {'id': playlistId},
    );
    if (existing.isEmpty) return MutationStatus.notFound;
    final m = existing.first.toColumnMap();
    if (m['owner_id'] != userId || (m['is_editorial'] as bool? ?? false)) {
      return MutationStatus.forbidden;
    }
    await _pool.execute(
      Sql.named('DELETE FROM playlists WHERE id = @id'),
      parameters: {'id': playlistId},
    );
    return MutationStatus.ok;
  }

  Future<List<TrackItem>> _queryTracks({
    required String? viewerUserId,
    String? trackId,
    String? onlyOwnedBy,
    String? playlistId,
    String? artistId,
    String? albumId,
    String? genreSlug,
    String? moodFilter,
    String? searchLike,
    bool onlyLiked = false,
    bool onlyDownloaded = false,
  }) async {
    final uid = viewerUserId ?? '';
    final rows = await _pool.execute(
      Sql.named('''
        SELECT t.id, COALESCE(t.owner_user_id, '') AS owner_user_id,
               t.title, t.duration_ms, t.audio_path, t.original_filename,
               t.mime_type, t.file_size_bytes, t.visibility, t.created_at,
               t.cover_url, t.lyrics_synced, t.play_count, COALESCE(t.download_count, 0) AS download_count, COALESCE(t.skip_count, 0) AS skip_count, t.mood_tags, t.genre_slug,
               COALESCE(t.album_id, '') AS album_id,
               COALESCE(a.id, 'art_user') AS artist_id,
               COALESCE(a.name, t.artist_name) AS artist_name,
               COALESCE(al.title, t.album_title) AS album_title,
               EXISTS(SELECT 1 FROM user_liked_tracks l WHERE l.user_id = @uid AND l.track_id = t.id) AS is_liked,
               EXISTS(SELECT 1 FROM user_downloads d WHERE d.user_id = @uid AND d.track_id = t.id) AS is_downloaded
        FROM tracks t
        LEFT JOIN track_artists ta ON ta.track_id = t.id
        LEFT JOIN artists a ON a.id = ta.artist_id
        LEFT JOIN albums al ON al.id = t.album_id
        WHERE (t.visibility = 'public' OR (@uid <> '' AND t.owner_user_id = @uid))
          AND (@trackId::text IS NULL OR t.id = @trackId)
          AND (@onlyOwnedBy::text IS NULL OR t.owner_user_id = @onlyOwnedBy)
          AND (@playlistId::text IS NULL OR EXISTS(SELECT 1 FROM playlist_tracks pt WHERE pt.playlist_id = @playlistId AND pt.track_id = t.id))
          AND (@artistId::text IS NULL OR a.id = @artistId)
          AND (@albumId::text IS NULL OR t.album_id = @albumId)
          AND (@genreSlug::text IS NULL OR t.genre_slug = @genreSlug)
          AND (@moodFilter::text IS NULL OR @moodFilter = 'for_you' OR @moodFilter = ANY(t.mood_tags))
          AND (@searchLike::text IS NULL OR t.title ILIKE @searchLike OR t.artist_name ILIKE @searchLike OR COALESCE(a.name, '') ILIKE @searchLike OR t.genre_slug ILIKE @searchLike)
          AND (@onlyLiked::bool = FALSE OR (@uid <> '' AND EXISTS(SELECT 1 FROM user_liked_tracks l WHERE l.user_id = @uid AND l.track_id = t.id)))
          AND (@onlyDownloaded::bool = FALSE OR (@uid <> '' AND EXISTS(SELECT 1 FROM user_downloads d WHERE d.user_id = @uid AND d.track_id = t.id)))
        ORDER BY t.created_at DESC, t.play_count DESC
      '''),
      parameters: {
        'uid': uid,
        'trackId': trackId,
        'onlyOwnedBy': onlyOwnedBy,
        'playlistId': playlistId,
        'artistId': artistId,
        'albumId': albumId,
        'genreSlug': genreSlug,
        'moodFilter': moodFilter,
        'searchLike': searchLike,
        'onlyLiked': onlyLiked,
        'onlyDownloaded': onlyDownloaded,
      },
    );

    return rows.map((r) {
      final m = r.toColumnMap();
      final created = m['created_at'];
      return TrackItem(
        id: m['id'] as String,
        ownerUserId: m['owner_user_id'] as String,
        title: m['title'] as String,
        artistId: m['artist_id'] as String,
        artistName: m['artist_name'] as String,
        albumId: m['album_id'] as String,
        albumTitle: m['album_title'] as String,
        durationMs: (m['duration_ms'] as num).toInt(),
        filePath: m['audio_path'] as String,
        originalFilename: m['original_filename'] as String,
        mimeType: m['mime_type'] as String,
        fileSizeBytes: (m['file_size_bytes'] as num? ?? 0).toInt(),
        visibility: m['visibility'] as String? ?? 'private',
        createdAt: created is DateTime ? created.toUtc().toIso8601String() : '',
        coverUrl: m['cover_url'] as String,
        genreSlug: m['genre_slug'] as String,
        moodTags: (m['mood_tags'] as List?)?.cast<String>() ?? const ['for_you'],
        playCount: (m['play_count'] as num).toInt(),
        downloadCount: (m['download_count'] as num? ?? 0).toInt(),
        skipCount: (m['skip_count'] as num? ?? 0).toInt(),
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
      wifiOnlyDownload: m['wifi_only_download'] as bool? ?? true,
      normalizeVolume: m['normalize_volume'] as bool? ?? true,
    );
  }

  ArtistItem _mapArtist(Map<String, dynamic> m) {
    return ArtistItem(
      id: m['id'] as String,
      name: m['name'] as String,
      slug: m['slug'] as String,
      avatarUrl: m['avatar_url'] as String,
      verified: m['verified'] as bool? ?? false,
      isFollowing: m['is_following'] as bool? ?? false,
    );
  }

  AlbumItem _mapAlbum(Map<String, dynamic> m) {
    final releaseDate = m['release_date'];
    return AlbumItem(
      id: m['id'] as String,
      artistId: m['artist_id'] as String,
      artistName: m['artist_name'] as String,
      title: m['title'] as String,
      coverUrl: m['cover_url'] as String,
      releaseDate: releaseDate is DateTime
          ? releaseDate.toIso8601String().split('T').first
          : (releaseDate?.toString() ?? ''),
      albumType: m['album_type'] as String? ?? 'album',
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
      isPublic: m['is_public'] as bool? ?? true,
    );
  }

  @override
  Future<PublicUserProfileView?> getPublicUserProfile(
    String viewerUserId,
    String targetUserId,
  ) async {
    final userRows = await _pool.execute(
      Sql.named('''
        SELECT id, display_name, handle, avatar_url, plan_tier
        FROM users
        WHERE id = @targetId
        LIMIT 1
      '''),
      parameters: {'targetId': targetUserId},
    );
    if (userRows.isEmpty) return null;
    final u = userRows.first.toColumnMap();
    final isSelf = viewerUserId == targetUserId;
    final allOwned = await _queryTracks(
      viewerUserId: viewerUserId,
      onlyOwnedBy: targetUserId,
    );
    final visible = isSelf
        ? allOwned
        : allOwned.where((t) => t.visibility == 'public').toList();
    return PublicUserProfileView(
      userId: u['id'] as String,
      displayName: u['display_name'] as String,
      handle: u['handle'] as String,
      avatarUrl: u['avatar_url'] as String? ?? '',
      planTier: u['plan_tier'] as String? ?? 'free',
      isSelf: isSelf,
      tracks: visible,
    );
  }

  Future<ListeningRoom?> _loadListeningRoom(String viewerUserId, String roomId) async {
    final roomRows = await _pool.execute(
      Sql.named('''
        SELECT r.*, h.display_name AS host_display_name
        FROM listening_rooms r
        JOIN users h ON h.id = r.host_user_id
        WHERE r.id = @roomId AND r.is_active = TRUE
        LIMIT 1
      '''),
      parameters: {'roomId': roomId},
    );
    if (roomRows.isEmpty) return null;
    final m = roomRows.first.toColumnMap();

    final currentTrackId = m['current_track_id'] as String?;
    TrackItem? currentTrack;
    if (currentTrackId != null && currentTrackId.isNotEmpty) {
      final t = await getTrack(viewerUserId, currentTrackId);
      if (t != null && t.visibility == 'public') {
        currentTrack = t;
      }
    }

    final rawQueue = m['queue_track_ids'];
    final decodedQueue = rawQueue is String ? jsonDecode(rawQueue) : rawQueue;
    final queueIds = decodedQueue is List
        ? decodedQueue.map((e) => e.toString()).toList()
        : <String>[];
    final queueTracks = <TrackItem>[];
    for (final qid in queueIds) {
      final qt = await getTrack(viewerUserId, qid);
      if (qt != null && qt.visibility == 'public') {
        queueTracks.add(qt);
      }
    }

    final memberRows = await _pool.execute(
      Sql.named('''
        SELECT u.id, u.display_name, u.handle, u.avatar_url,
               (u.id = r.host_user_id) AS is_host,
               (SELECT COUNT(*)::int FROM tracks t WHERE t.owner_user_id = u.id AND t.visibility = 'public') AS public_track_count
        FROM listening_room_members m
        JOIN listening_rooms r ON r.id = m.room_id
        JOIN users u ON u.id = m.user_id
        WHERE m.room_id = @roomId
        ORDER BY m.joined_at ASC
      '''),
      parameters: {'roomId': roomId},
    );
    final members = memberRows.map((r) {
      final row = r.toColumnMap();
      return ListeningRoomMember(
        userId: row['id'] as String,
        displayName: row['display_name'] as String,
        handle: row['handle'] as String,
        avatarUrl: row['avatar_url'] as String? ?? '',
        isHost: row['is_host'] as bool? ?? false,
        publicTrackCount: (row['public_track_count'] as num? ?? 0).toInt(),
      );
    }).toList();

    final msgRows = await _pool.execute(
      Sql.named('''
        SELECT msg.id, msg.user_id, u.display_name, msg.message, msg.created_at
        FROM listening_room_messages msg
        JOIN users u ON u.id = msg.user_id
        WHERE msg.room_id = @roomId
        ORDER BY msg.created_at DESC
        LIMIT 30
      '''),
      parameters: {'roomId': roomId},
    );
    final messages = msgRows.reversed.map((r) {
      final row = r.toColumnMap();
      final created = row['created_at'];
      return ListeningRoomMessage(
        id: row['id'] as String,
        userId: row['user_id'] as String,
        displayName: row['display_name'] as String,
        message: row['message'] as String,
        createdAt: created is DateTime ? created.toUtc().toIso8601String() : '',
      );
    }).toList();

    final availableTracks = <TrackItem>[];
    for (final mem in members) {
      final owned = await _queryTracks(
        viewerUserId: viewerUserId,
        onlyOwnedBy: mem.userId,
      );
      availableTracks.addAll(owned.where((t) => t.visibility == 'public'));
    }

    final updated = m['updated_at'];
    return ListeningRoom(
      id: m['id'] as String,
      code: m['code'] as String,
      name: m['name'] as String,
      hostUserId: m['host_user_id'] as String,
      hostDisplayName: m['host_display_name'] as String? ?? 'Host',
      isActive: m['is_active'] as bool? ?? true,
      isJoined: members.any((mem) => mem.userId == viewerUserId),
      isPlaying: currentTrack != null && (m['is_playing'] as bool? ?? false),
      positionMs: (m['position_ms'] as num? ?? 0).toInt(),
      updatedAt: updated is DateTime ? updated.toUtc().toIso8601String() : '',
      currentTrack: currentTrack,
      queue: queueTracks,
      availableTracks: availableTracks,
      members: members,
      messages: messages,
    );
  }

  Future<bool> _isRoomMember(String roomId, String userId) async {
    final rows = await _pool.execute(
      Sql.named(
        'SELECT 1 FROM listening_room_members WHERE room_id = @roomId AND user_id = @userId LIMIT 1',
      ),
      parameters: {'roomId': roomId, 'userId': userId},
    );
    return rows.isNotEmpty;
  }

  @override
  Future<List<ListeningRoom>> listListeningRooms(String userId) async {
    final rows = await _pool.execute(
      '''
        SELECT id FROM listening_rooms
        WHERE is_active = TRUE
        ORDER BY updated_at DESC
        LIMIT 30
      ''',
    );
    final rooms = <ListeningRoom>[];
    for (final r in rows) {
      final room = await _loadListeningRoom(userId, r.toColumnMap()['id'] as String);
      if (room != null) rooms.add(room);
    }
    return rooms;
  }

  @override
  Future<ListeningRoom> createListeningRoom({
    required String userId,
    required String name,
  }) async {
    final micros = DateTime.now().microsecondsSinceEpoch;
    final id = 'room_$micros';
    final codeSuffix = (micros % 899999 + 100000).toString();
    final code = 'DRM$codeSuffix';
    final cleanName = name.trim().isEmpty ? 'Phòng nghe Dream' : name.trim();

    await _pool.execute(
      Sql.named('''
        INSERT INTO listening_rooms (id, code, name, host_user_id)
        VALUES (@id, @code, @name, @hostUserId)
      '''),
      parameters: {
        'id': id,
        'code': code,
        'name': cleanName,
        'hostUserId': userId,
      },
    );
    await _pool.execute(
      Sql.named('''
        INSERT INTO listening_room_members (room_id, user_id)
        VALUES (@roomId, @userId)
        ON CONFLICT DO NOTHING
      '''),
      parameters: {'roomId': id, 'userId': userId},
    );
    return (await _loadListeningRoom(userId, id))!;
  }

  @override
  Future<RoomMutationResult> joinListeningRoom({
    required String userId,
    String? roomId,
    String? code,
  }) async {
    String? targetId;
    if (roomId != null && roomId.trim().isNotEmpty) {
      final rows = await _pool.execute(
        Sql.named('SELECT id FROM listening_rooms WHERE id = @id AND is_active = TRUE LIMIT 1'),
        parameters: {'id': roomId.trim()},
      );
      if (rows.isNotEmpty) targetId = rows.first.toColumnMap()['id'] as String;
    } else if (code != null && code.trim().isNotEmpty) {
      final rows = await _pool.execute(
        Sql.named(
          'SELECT id FROM listening_rooms WHERE UPPER(code) = UPPER(@code) AND is_active = TRUE LIMIT 1',
        ),
        parameters: {'code': code.trim()},
      );
      if (rows.isNotEmpty) targetId = rows.first.toColumnMap()['id'] as String;
    }
    if (targetId == null) {
      return const RoomMutationResult(
        status: MutationStatus.notFound,
        errorCode: 'ROOM_NOT_FOUND',
        errorMessage: 'Không tìm thấy phòng nghe nhạc.',
      );
    }
    await _pool.execute(
      Sql.named('''
        INSERT INTO listening_room_members (room_id, user_id)
        VALUES (@roomId, @userId)
        ON CONFLICT DO NOTHING
      '''),
      parameters: {'roomId': targetId, 'userId': userId},
    );
    await _pool.execute(
      Sql.named('UPDATE listening_rooms SET updated_at = NOW() WHERE id = @roomId'),
      parameters: {'roomId': targetId},
    );
    final loaded = await _loadListeningRoom(userId, targetId);
    return RoomMutationResult(status: MutationStatus.ok, room: loaded);
  }

  @override
  Future<RoomMutationResult> getListeningRoom({
    required String userId,
    required String roomId,
  }) async {
    final loaded = await _loadListeningRoom(userId, roomId);
    if (loaded == null) {
      return const RoomMutationResult(
        status: MutationStatus.notFound,
        errorCode: 'ROOM_NOT_FOUND',
        errorMessage: 'Không tìm thấy phòng nghe nhạc.',
      );
    }
    if (!loaded.isJoined) {
      return const RoomMutationResult(
        status: MutationStatus.forbidden,
        errorCode: 'NOT_A_MEMBER',
        errorMessage: 'Bạn chưa tham gia phòng nghe này.',
      );
    }
    return RoomMutationResult(status: MutationStatus.ok, room: loaded);
  }

  @override
  Future<RoomMutationResult> leaveListeningRoom({
    required String userId,
    required String roomId,
  }) async {
    final loaded = await _loadListeningRoom(userId, roomId);
    if (loaded == null) {
      return const RoomMutationResult(status: MutationStatus.notFound);
    }
    await _pool.execute(
      Sql.named('DELETE FROM listening_room_members WHERE room_id = @roomId AND user_id = @userId'),
      parameters: {'roomId': roomId, 'userId': userId},
    );
    final remaining = await _pool.execute(
      Sql.named('SELECT user_id FROM listening_room_members WHERE room_id = @roomId ORDER BY joined_at ASC'),
      parameters: {'roomId': roomId},
    );
    if (remaining.isEmpty) {
      await _pool.execute(
        Sql.named('UPDATE listening_rooms SET is_active = FALSE, is_playing = FALSE, updated_at = NOW() WHERE id = @roomId'),
        parameters: {'roomId': roomId},
      );
    } else if (loaded.hostUserId == userId) {
      final nextHost = remaining.first.toColumnMap()['user_id'] as String;
      await _pool.execute(
        Sql.named('UPDATE listening_rooms SET host_user_id = @nextHost, updated_at = NOW() WHERE id = @roomId'),
        parameters: {'roomId': roomId, 'nextHost': nextHost},
      );
    }
    return const RoomMutationResult(status: MutationStatus.ok);
  }

  @override
  Future<RoomMutationResult> enqueueTrackInRoom({
    required String userId,
    required String roomId,
    required String trackId,
  }) async {
    final room = await _loadListeningRoom(userId, roomId);
    if (room == null) return const RoomMutationResult(status: MutationStatus.notFound);
    if (!await _isRoomMember(roomId, userId)) {
      return const RoomMutationResult(status: MutationStatus.forbidden);
    }
    final track = await getTrack(userId, trackId);
    if (track == null) {
      return const RoomMutationResult(
        status: MutationStatus.notFound,
        errorCode: 'TRACK_NOT_FOUND',
        errorMessage: 'Không tìm thấy bài hát.',
      );
    }
    if (track.visibility != 'public') {
      return const RoomMutationResult(
        status: MutationStatus.forbidden,
        errorCode: 'TRACK_PRIVATE',
        errorMessage: 'Chỉ có thể chia sẻ bài hát đang ở chế độ Công khai (Public).',
      );
    }
    final queueIds = room.queue.map((t) => t.id).toList();
    if (!queueIds.contains(trackId)) {
      queueIds.add(trackId);
    }
    final shouldStart = room.currentTrack == null;
    await _pool.execute(
      Sql.named('''
        UPDATE listening_rooms
        SET queue_track_ids = @queue::jsonb,
            current_track_id = CASE WHEN @shouldStart THEN @trackId ELSE current_track_id END,
            is_playing = CASE WHEN @shouldStart THEN TRUE ELSE is_playing END,
            position_ms = CASE WHEN @shouldStart THEN 0 ELSE position_ms END,
            updated_at = NOW()
        WHERE id = @roomId
      '''),
      parameters: {
        'roomId': roomId,
        'queue': jsonEncode(queueIds),
        'trackId': trackId,
        'shouldStart': shouldStart,
      },
    );
    return RoomMutationResult(
      status: MutationStatus.ok,
      room: await _loadListeningRoom(userId, roomId),
    );
  }

  @override
  Future<RoomMutationResult> updateRoomPlayback({
    required String userId,
    required String roomId,
    String? trackId,
    bool? isPlaying,
    int? positionMs,
  }) async {
    final room = await _loadListeningRoom(userId, roomId);
    if (room == null) return const RoomMutationResult(status: MutationStatus.notFound);
    if (!await _isRoomMember(roomId, userId)) {
      return const RoomMutationResult(status: MutationStatus.forbidden);
    }
    final queueIds = room.queue.map((t) => t.id).toList();
    if (trackId != null) {
      final track = await getTrack(userId, trackId);
      if (track == null) {
        return const RoomMutationResult(status: MutationStatus.notFound);
      }
      if (track.visibility != 'public') {
        return const RoomMutationResult(
          status: MutationStatus.forbidden,
          errorCode: 'TRACK_PRIVATE',
          errorMessage: 'Bài hát phải ở chế độ Công khai (Public) để phát trong nhóm.',
        );
      }
      if (!queueIds.contains(trackId)) {
        queueIds.add(trackId);
      }
    }
    await _pool.execute(
      Sql.named('''
        UPDATE listening_rooms
        SET current_track_id = COALESCE(@trackId, current_track_id),
            is_playing = COALESCE(@isPlaying, is_playing),
            position_ms = COALESCE(@positionMs, position_ms),
            queue_track_ids = @queue::jsonb,
            updated_at = NOW()
        WHERE id = @roomId
      '''),
      parameters: {
        'roomId': roomId,
        'trackId': trackId,
        'isPlaying': isPlaying,
        'positionMs': positionMs == null ? null : (positionMs < 0 ? 0 : positionMs),
        'queue': jsonEncode(queueIds),
      },
    );
    return RoomMutationResult(
      status: MutationStatus.ok,
      room: await _loadListeningRoom(userId, roomId),
    );
  }

  @override
  Future<RoomMutationResult> sendRoomMessage({
    required String userId,
    required String roomId,
    required String message,
  }) async {
    final room = await _loadListeningRoom(userId, roomId);
    if (room == null) return const RoomMutationResult(status: MutationStatus.notFound);
    if (!await _isRoomMember(roomId, userId)) {
      return const RoomMutationResult(status: MutationStatus.forbidden);
    }
    final clean = message.trim();
    if (clean.isNotEmpty) {
      await _pool.execute(
        Sql.named('''
          INSERT INTO listening_room_messages (id, room_id, user_id, message)
          VALUES (@id, @roomId, @userId, @message)
        '''),
        parameters: {
          'id': 'rmsg_${DateTime.now().microsecondsSinceEpoch}',
          'roomId': roomId,
          'userId': userId,
          'message': clean,
        },
      );
      await _pool.execute(
        Sql.named('UPDATE listening_rooms SET updated_at = NOW() WHERE id = @roomId'),
        parameters: {'roomId': roomId},
      );
    }
    return RoomMutationResult(
      status: MutationStatus.ok,
      room: await _loadListeningRoom(userId, roomId),
    );
  }

  @override
  Future<UserListeningInsights> getUserListeningInsights(
    String userId, {
    int days = 30,
  }) async {
    final cutoff = days > 0 ? DateTime.now().toUtc().subtract(Duration(days: days)) : null;

    final results = await Future.wait<dynamic>([
      _pool.execute(
        Sql.named('''
          SELECT lh.track_id,
                 lh.played_ms,
                 lh.played_at,
                 COALESCE(a.name, t.artist_name) AS artist_name,
                 t.genre_slug
          FROM listening_history lh
          JOIN tracks t ON t.id = lh.track_id
          LEFT JOIN track_artists ta ON ta.track_id = t.id
          LEFT JOIN artists a ON a.id = ta.artist_id
          WHERE lh.user_id = @userId
            AND (@cutoff::timestamptz IS NULL OR lh.played_at >= @cutoff::timestamptz)
          ORDER BY lh.played_at DESC
          LIMIT 500
        '''),
        parameters: {'userId': userId, 'cutoff': cutoff},
      ),
      _pool.execute(
        Sql.named('SELECT COUNT(*) AS c FROM user_liked_tracks WHERE user_id = @userId'),
        parameters: {'userId': userId},
      ),
      _pool.execute(
        Sql.named('SELECT COUNT(*) AS c FROM user_downloads WHERE user_id = @userId'),
        parameters: {'userId': userId},
      ),
      _queryTracks(viewerUserId: userId),
    ]);

    final rows = results[0] as Result;
    final likedCount = ((results[1] as Result).first.toColumnMap()['c'] as num? ?? 0).toInt();
    final downloadedCount = ((results[2] as Result).first.toColumnMap()['c'] as num? ?? 0).toInt();
    final visibleById = {for (final t in results[3] as List<TrackItem>) t.id: t};

    final trackCounts = <String, int>{};
    final artistCounts = <String, int>{};
    final genreCounts = <String, int>{};
    final hourCounts = <int, int>{};
    var totalMs = 0;

    for (final r in rows) {
      final m = r.toColumnMap();
      final tid = m['track_id'] as String;
      final artist = (m['artist_name'] as String? ?? 'Nghệ sĩ').trim();
      final genre = (m['genre_slug'] as String? ?? 'indie-viet').trim();
      final playedMs = (m['played_ms'] as num? ?? 0).toInt();
      final playedAt = m['played_at'];

      trackCounts[tid] = (trackCounts[tid] ?? 0) + 1;
      artistCounts[artist] = (artistCounts[artist] ?? 0) + 1;
      genreCounts[genre] = (genreCounts[genre] ?? 0) + 1;
      totalMs += playedMs > 0 ? playedMs : 30000;
      if (playedAt is DateTime) {
        final h = playedAt.toLocal().hour;
        hourCounts[h] = (hourCounts[h] ?? 0) + 1;
      }
    }

    final sortedArtists = artistCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final sortedGenres = genreCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final sortedHours = hourCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final sortedTrackIds = trackCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final topTracks = <TrackItem>[];
    for (final kv in sortedTrackIds.take(5)) {
      final item = visibleById[kv.key];
      if (item != null) topTracks.add(item);
    }

    final peakHour = sortedHours.isNotEmpty ? sortedHours.first.key : 21;
    final totalMinutes = totalMs > 0 ? (totalMs / 60000).ceil() : 0;

    return UserListeningInsights(
      periodDays: days,
      totalPlays: rows.length,
      totalMinutes: totalMinutes,
      uniqueTracksCount: trackCounts.length,
      topGenre: sortedGenres.isNotEmpty ? sortedGenres.first.key : 'indie-viet',
      peakHour: peakHour,
      peakHourLabel: UserListeningInsights.formatPeakHourLabel(peakHour),
      likedCount: likedCount,
      downloadedCount: downloadedCount,
      topArtists: sortedArtists
          .take(5)
          .map((e) => TopArtistStat(artistName: e.key, playCount: e.value))
          .toList(),
      topTracks: topTracks,
    );
  }

  UserWallpaperItem _mapWallpaperRow(Map<String, dynamic> m) {
    final createdAt = m['created_at'];
    return UserWallpaperItem(
      id: m['id'] as String,
      userId: m['user_id'] as String,
      name: m['name'] as String? ?? 'Hình nền',
      mediaType: m['media_type'] as String? ?? 'image',
      mimeType: m['mime_type'] as String? ?? 'image/jpeg',
      filePath: m['file_path'] as String? ?? '',
      fileSizeBytes: (m['file_size_bytes'] as num? ?? 0).toInt(),
      createdAt: createdAt is DateTime
          ? createdAt.toUtc().toIso8601String()
          : (createdAt?.toString() ?? DateTime.now().toUtc().toIso8601String()),
    );
  }

  UserWallpaperSettings _mapWallpaperSettingsRow(Map<String, dynamic> m) {
    return UserWallpaperSettings(
      activeWallpaperId: m['active_wallpaper_id'] as String? ?? 'none',
      tone: m['tone'] as String? ?? 'obsidian',
      fitMode: m['fit_mode'] as String? ?? 'cover',
      motionEnabled: m['motion_enabled'] as bool? ?? true,
      dimOpacity: (m['dim_opacity'] as num? ?? 0.14).toDouble().clamp(0.0, 0.75),
      blurSigma: (m['blur_sigma'] as num? ?? 0.0).toDouble().clamp(0.0, 16.0),
      glassOpacity: (m['glass_opacity'] as num? ?? 0.42).toDouble().clamp(0.10, 0.85),
    );
  }

  @override
  Future<UserWallpapersPayload> getUserWallpapers(String userId) async {
    final results = await Future.wait([
      _pool.execute(
        Sql.named('''
          SELECT id, user_id, name, media_type, mime_type, file_path, file_size_bytes, created_at
          FROM user_wallpapers
          WHERE user_id = @userId
          ORDER BY created_at DESC
        '''),
        parameters: {'userId': userId},
      ),
      _pool.execute(
        Sql.named('''
          SELECT active_wallpaper_id, tone, fit_mode, motion_enabled, dim_opacity, blur_sigma, glass_opacity
          FROM user_wallpaper_settings
          WHERE user_id = @userId
          LIMIT 1
        '''),
        parameters: {'userId': userId},
      ),
    ]);
    final items = (results[0]).map((r) => _mapWallpaperRow(r.toColumnMap())).toList();
    final settingsRes = results[1];
    final settings = settingsRes.isEmpty
        ? const UserWallpaperSettings()
        : _mapWallpaperSettingsRow(settingsRes.first.toColumnMap());
    return UserWallpapersPayload(settings: settings, items: items);
  }

  @override
  Future<UserWallpaperItem?> getWallpaperById(String wallpaperId) async {
    final res = await _pool.execute(
      Sql.named('''
        SELECT id, user_id, name, media_type, mime_type, file_path, file_size_bytes, created_at
        FROM user_wallpapers
        WHERE id = @id
        LIMIT 1
      '''),
      parameters: {'id': wallpaperId},
    );
    if (res.isEmpty) return null;
    return _mapWallpaperRow(res.first.toColumnMap());
  }

  @override
  Future<UserWallpaperItem> createUserWallpaper({
    required String wallpaperId,
    required String userId,
    required String name,
    required String mediaType,
    required String mimeType,
    required String filePath,
    required int fileSizeBytes,
  }) async {
    final res = await _pool.execute(
      Sql.named('''
        INSERT INTO user_wallpapers (id, user_id, name, media_type, mime_type, file_path, file_size_bytes)
        VALUES (@id, @userId, @name, @mediaType, @mimeType, @filePath, @size)
        RETURNING id, user_id, name, media_type, mime_type, file_path, file_size_bytes, created_at
      '''),
      parameters: {
        'id': wallpaperId,
        'userId': userId,
        'name': name,
        'mediaType': mediaType,
        'mimeType': mimeType,
        'filePath': filePath,
        'size': fileSizeBytes,
      },
    );
    await updateUserWallpaperSettings(
      userId: userId,
      activeWallpaperId: wallpaperId,
      motionEnabled: mediaType == 'video' ? true : null,
    );
    return _mapWallpaperRow(res.first.toColumnMap());
  }

  @override
  Future<UserWallpaperItem?> renameUserWallpaper({
    required String userId,
    required String wallpaperId,
    required String name,
  }) async {
    final res = await _pool.execute(
      Sql.named('''
        UPDATE user_wallpapers
        SET name = @name
        WHERE id = @id AND user_id = @userId
        RETURNING id, user_id, name, media_type, mime_type, file_path, file_size_bytes, created_at
      '''),
      parameters: {'id': wallpaperId, 'userId': userId, 'name': name},
    );
    if (res.isEmpty) return null;
    return _mapWallpaperRow(res.first.toColumnMap());
  }

  @override
  Future<UserWallpaperItem?> deleteUserWallpaper({
    required String userId,
    required String wallpaperId,
  }) async {
    final res = await _pool.execute(
      Sql.named('''
        DELETE FROM user_wallpapers
        WHERE id = @id AND user_id = @userId
        RETURNING id, user_id, name, media_type, mime_type, file_path, file_size_bytes, created_at
      '''),
      parameters: {'id': wallpaperId, 'userId': userId},
    );
    if (res.isEmpty) return null;
    final deleted = _mapWallpaperRow(res.first.toColumnMap());
    final current = await getUserWallpapers(userId);
    if (current.settings.activeWallpaperId == wallpaperId) {
      final fallbackId =
          current.items.isNotEmpty ? current.items.first.id : 'none';
      await updateUserWallpaperSettings(
        userId: userId,
        activeWallpaperId: fallbackId,
      );
    }
    return deleted;
  }

  @override
  Future<List<UserWallpaperItem>> clearUserWallpapers(String userId) async {
    final res = await _pool.execute(
      Sql.named('''
        DELETE FROM user_wallpapers
        WHERE user_id = @userId
        RETURNING id, user_id, name, media_type, mime_type, file_path, file_size_bytes, created_at
      '''),
      parameters: {'userId': userId},
    );
    final removed = res.map((r) => _mapWallpaperRow(r.toColumnMap())).toList();
    final current = await getUserWallpapers(userId);
    if (removed.any((w) => w.id == current.settings.activeWallpaperId)) {
      await updateUserWallpaperSettings(
        userId: userId,
        activeWallpaperId: 'none',
      );
    }
    return removed;
  }

  @override
  Future<UserWallpaperSettings> updateUserWallpaperSettings({
    required String userId,
    String? activeWallpaperId,
    String? tone,
    String? fitMode,
    bool? motionEnabled,
    double? dimOpacity,
    double? blurSigma,
    double? glassOpacity,
  }) async {
    final existingRes = await _pool.execute(
      Sql.named('''
        SELECT active_wallpaper_id, tone, fit_mode, motion_enabled, dim_opacity, blur_sigma, glass_opacity
        FROM user_wallpaper_settings
        WHERE user_id = @userId
        LIMIT 1
      '''),
      parameters: {'userId': userId},
    );
    final prev = existingRes.isEmpty
        ? const UserWallpaperSettings()
        : _mapWallpaperSettingsRow(existingRes.first.toColumnMap());
    final next = prev.copyWith(
      activeWallpaperId: activeWallpaperId,
      tone: tone,
      fitMode: fitMode,
      motionEnabled: motionEnabled,
      dimOpacity: dimOpacity?.clamp(0.0, 0.75),
      blurSigma: blurSigma?.clamp(0.0, 16.0),
      glassOpacity: glassOpacity?.clamp(0.10, 0.85),
    );
    await _pool.execute(
      Sql.named('''
        INSERT INTO user_wallpaper_settings
          (user_id, active_wallpaper_id, tone, fit_mode, motion_enabled, dim_opacity, blur_sigma, glass_opacity, updated_at)
        VALUES
          (@userId, @activeId, @tone, @fitMode, @motion, @dim, @blur, @glass, NOW())
        ON CONFLICT (user_id) DO UPDATE SET
          active_wallpaper_id = EXCLUDED.active_wallpaper_id,
          tone = EXCLUDED.tone,
          fit_mode = EXCLUDED.fit_mode,
          motion_enabled = EXCLUDED.motion_enabled,
          dim_opacity = EXCLUDED.dim_opacity,
          blur_sigma = EXCLUDED.blur_sigma,
          glass_opacity = EXCLUDED.glass_opacity,
          updated_at = NOW()
      '''),
      parameters: {
        'userId': userId,
        'activeId': next.activeWallpaperId,
        'tone': next.tone,
        'fitMode': next.fitMode,
        'motion': next.motionEnabled,
        'dim': next.dimOpacity,
        'blur': next.blurSigma,
        'glass': next.glassOpacity,
      },
    );
    return next;
  }

  TrackItem _mapExternalTrackRow(ResultRow row) {
    final m = row.toColumnMap();
    final id = m['id']?.toString() ?? '';
    final sourceType = m['source_type']?.toString() ?? 'spotify';
    return TrackItem(
      id: id,
      ownerUserId: '${sourceType}_catalog',
      title: m['title']?.toString() ?? '',
      artistId: m['artist_id']?.toString() ?? '',
      artistName: m['artist_name']?.toString() ?? 'Artist',
      albumId: m['album_id']?.toString() ?? '',
      albumTitle: m['album_title']?.toString() ?? '',
      durationMs: (m['duration_ms'] as num? ?? 180000).toInt(),
      originalFilename: '$id.mp3',
      mimeType: 'audio/mpeg',
      visibility: 'public',
      coverUrl: m['cover_url']?.toString() ?? '',
      genreSlug: m['genre_slug']?.toString() ?? 'v-pop',
      moodTags: const ['for_you'],
      playCount: (m['popularity'] as num? ?? 0).toInt(),
      isLiked: false,
      isDownloaded: false,
      lyrics: const [],
      sourceType: sourceType,
      externalStreamUrl: m['external_stream_url']?.toString() ?? '',
      externalUrl: m['external_url']?.toString() ?? '',
    );
  }

  @override
  Future<void> upsertExternalTracks(List<TrackItem> tracks) async {
    for (final t in tracks) {
      if (t.id.trim().isEmpty) continue;
      await _pool.execute(
        Sql.named('''
          INSERT INTO external_tracks_cache
            (id, source_type, title, artist_id, artist_name, album_id, album_title,
             duration_ms, cover_url, genre_slug, external_stream_url, external_url,
             popularity, synced_at)
          VALUES
            (@id, @sourceType, @title, @artistId, @artistName, @albumId, @albumTitle,
             @durationMs, @coverUrl, @genreSlug, @streamUrl, @externalUrl,
             @popularity, NOW())
          ON CONFLICT (id) DO UPDATE SET
            title = EXCLUDED.title,
            artist_name = EXCLUDED.artist_name,
            album_title = EXCLUDED.album_title,
            duration_ms = EXCLUDED.duration_ms,
            cover_url = EXCLUDED.cover_url,
            genre_slug = EXCLUDED.genre_slug,
            external_stream_url = EXCLUDED.external_stream_url,
            external_url = EXCLUDED.external_url,
            popularity = EXCLUDED.popularity,
            synced_at = NOW()
        '''),
        parameters: {
          'id': t.id,
          'sourceType': t.sourceType,
          'title': t.title,
          'artistId': t.artistId,
          'artistName': t.artistName,
          'albumId': t.albumId,
          'albumTitle': t.albumTitle,
          'durationMs': t.durationMs,
          'coverUrl': t.coverUrl,
          'genreSlug': t.genreSlug,
          'streamUrl': t.externalStreamUrl,
          'externalUrl': t.externalUrl,
          'popularity': t.playCount,
        },
      );
    }
  }

  @override
  Future<List<TrackItem>> searchExternalTracks({
    required String query,
    String? sourceType,
    String? genreSlug,
    int limit = 20,
  }) async {
    final cleanQ = query.trim();
    if (cleanQ.isEmpty && (genreSlug == null || genreSlug.trim().isEmpty)) {
      return getExternalTracks(sourceType: sourceType, limit: limit);
    }
    final like = '%$cleanQ%';
    final hasSource = sourceType != null && sourceType.trim().isNotEmpty;
    final hasGenre = genreSlug != null &&
        genreSlug.trim().isNotEmpty &&
        genreSlug.trim().toLowerCase() != 'all';
    final res = await _pool.execute(
      Sql.named('''
        SELECT id, source_type, title, artist_id, artist_name, album_id, album_title,
               duration_ms, cover_url, genre_slug, external_stream_url, external_url, popularity
        FROM external_tracks_cache
        WHERE (@hasSource = FALSE OR source_type = @sourceType)
          AND (@hasGenre = FALSE OR LOWER(genre_slug) = LOWER(@genreSlug))
          AND (@cleanQ = '' OR title ILIKE @like OR artist_name ILIKE @like OR album_title ILIKE @like OR genre_slug ILIKE @like)
        ORDER BY popularity DESC, synced_at DESC
        LIMIT @lim
      '''),
      parameters: {
        'hasSource': hasSource,
        'sourceType': sourceType?.trim() ?? '',
        'hasGenre': hasGenre,
        'genreSlug': genreSlug?.trim() ?? '',
        'cleanQ': cleanQ,
        'like': like,
        'lim': limit.clamp(1, 50),
      },
    );
    return res.map(_mapExternalTrackRow).toList();
  }

  @override
  Future<List<TrackItem>> getExternalTracks({
    String? sourceType,
    String? genreSlug,
    int limit = 20,
  }) async {
    final hasSource = sourceType != null && sourceType.trim().isNotEmpty;
    final hasGenre = genreSlug != null &&
        genreSlug.trim().isNotEmpty &&
        genreSlug.trim().toLowerCase() != 'all';
    final res = await _pool.execute(
      Sql.named('''
        SELECT id, source_type, title, artist_id, artist_name, album_id, album_title,
               duration_ms, cover_url, genre_slug, external_stream_url, external_url, popularity
        FROM external_tracks_cache
        WHERE (@hasSource = FALSE OR source_type = @sourceType)
          AND (@hasGenre = FALSE OR LOWER(genre_slug) = LOWER(@genreSlug))
        ORDER BY synced_at DESC, popularity DESC
        LIMIT @lim
      '''),
      parameters: {
        'hasSource': hasSource,
        'sourceType': sourceType?.trim() ?? '',
        'hasGenre': hasGenre,
        'genreSlug': genreSlug?.trim() ?? '',
        'lim': limit.clamp(1, 50),
      },
    );
    return res.map(_mapExternalTrackRow).toList();
  }
}
