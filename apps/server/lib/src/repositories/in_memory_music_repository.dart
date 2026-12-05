import '../auth/jwt_service.dart';
import '../billing/dream_plans.dart';
import '../models/music_models.dart';
import 'music_repository.dart';

/// Seeded in-memory implementation matching `db/migrations/002_seed.sql`.
class InMemoryMusicRepository implements MusicRepository {
  InMemoryMusicRepository() {
    _seed();
  }

  final Map<String, _UserState> _users = {};
  final List<MoodChip> _moods = [];
  final List<GenreItem> _genres = [];
  final Map<String, ArtistItem> _artists = {};
  final Map<String, AlbumItem> _albums = {};
  final Map<String, TrackItem> _tracks = {};
  final Map<String, _PlaylistState> _playlists = {};
  final Map<String, List<SearchHistoryItem>> _searchHistory = {};
  final Map<String, List<NotificationItem>> _notifications = {};
  final Map<String, List<ListeningHistoryEntry>> _listeningHistory = {};
  final Map<String, PlayerStateSnapshot> _playerStates = {};
  final Map<String, PaymentOrder> _paymentOrders = {};
  int _idSeq = 100;

  void _seed() {
    _users['usr_minhanh'] = _UserState(
      id: 'usr_minhanh',
      email: 'minhanh@dreammusic.app',
      handle: 'minhanh.mo',
      displayName: 'Minh Anh',
      avatarUrl: 'https://picsum.photos/seed/minhanh/200/200',
      passwordHash: JwtService.hashPassword('dream2026'),
      planTier: 'free',
      audioQuality: 'auto',
      sleepTimerMinutes: 0,
      wifiOnlyDownload: true,
      normalizeVolume: true,
      likedTrackIds: {'trk_buoc_qua_mua_co_don', 'trk_mot_chieu_lo_dang'},
      downloadedTrackIds: {'trk_buoc_qua_mua_co_don', 'trk_troi_giua_thanh_pho'},
      followedArtistIds: {'art_vu', 'art_mo'},
    );

    _moods.addAll(const [
      MoodChip(id: 'mood_for_you', slug: 'for_you', label: 'Dành cho bạn', active: true),
      MoodChip(id: 'mood_relax', slug: 'relax', label: 'Thư giãn', active: false),
      MoodChip(id: 'mood_focus', slug: 'focus', label: 'Tập trung', active: false),
      MoodChip(id: 'mood_energy', slug: 'energy', label: 'Năng lượng', active: false),
    ]);

    _genres.addAll(const [
      GenreItem(
        slug: 'indie-viet',
        name: 'Indie Việt',
        subtitle: 'TỰ DO & MỘNG MƠ',
        accentColor: '#DDF2A9',
        indexLabel: '01',
      ),
      GenreItem(
        slug: 'rnb-soul',
        name: 'R&B / Soul',
        subtitle: 'ÊM ÁI & SÂU LẮNG',
        accentColor: '#DCD3F8',
        indexLabel: '02',
      ),
      GenreItem(
        slug: 'v-pop',
        name: 'V-Pop',
        subtitle: 'GIAI ĐIỆU QUEN THUỘC',
        accentColor: '#FAD7C8',
        indexLabel: '03',
      ),
      GenreItem(
        slug: 'chill-lofi',
        name: 'Chill / Lo-fi',
        subtitle: 'THẢ LỎNG MỘT CHÚT',
        accentColor: '#D3ECFA',
        indexLabel: '04',
      ),
    ]);

    _artists['art_vu'] = const ArtistItem(
      id: 'art_vu',
      name: 'Vũ.',
      slug: 'vu',
      avatarUrl: 'https://picsum.photos/seed/artvu/200/200',
      verified: true,
    );
    _artists['art_mo'] = const ArtistItem(
      id: 'art_mo',
      name: 'mơ.',
      slug: 'mo',
      avatarUrl: 'https://picsum.photos/seed/artmo/200/200',
      verified: true,
    );
    _artists['art_thinhsuy'] = const ArtistItem(
      id: 'art_thinhsuy',
      name: 'Thịnh Suy',
      slug: 'thinh-suy',
      avatarUrl: 'https://picsum.photos/seed/thinhsuy/200/200',
      verified: true,
    );
    _artists['art_ngot'] = const ArtistItem(
      id: 'art_ngot',
      name: 'Ngọt',
      slug: 'ngot',
      avatarUrl: 'https://picsum.photos/seed/ngot/200/200',
      verified: true,
    );
    _artists['art_tlinh'] = const ArtistItem(
      id: 'art_tlinh',
      name: 'tlinh',
      slug: 'tlinh',
      avatarUrl: 'https://picsum.photos/seed/tlinh/200/200',
      verified: true,
    );

    _albums['alb_mot_van_nam'] = const AlbumItem(
      id: 'alb_mot_van_nam',
      artistId: 'art_vu',
      artistName: 'Vũ.',
      title: 'Một Vạn Năm',
      coverUrl: 'https://picsum.photos/seed/motvannam/400/400',
      releaseDate: '2022-09-14',
      albumType: 'album',
    );
    _albums['alb_mo_late_night'] = const AlbumItem(
      id: 'alb_mo_late_night',
      artistId: 'art_mo',
      artistName: 'mơ.',
      title: 'Trôi Giữa Thành Phố',
      coverUrl: 'https://picsum.photos/seed/latenight/400/400',
      releaseDate: '2025-11-01',
      albumType: 'ep',
    );
    _albums['alb_thinh_suy'] = const AlbumItem(
      id: 'alb_thinh_suy',
      artistId: 'art_thinhsuy',
      artistName: 'Thịnh Suy',
      title: 'Một Đêm Say',
      coverUrl: 'https://picsum.photos/seed/motdemsay/400/400',
      releaseDate: '2020-05-10',
      albumType: 'single',
    );

    _tracks['trk_buoc_qua_mua_co_don'] = const TrackItem(
      id: 'trk_buoc_qua_mua_co_don',
      title: 'Bước qua mùa cô đơn',
      artistId: 'art_vu',
      artistName: 'Vũ.',
      albumId: 'alb_mot_van_nam',
      albumTitle: 'Một Vạn Năm',
      durationMs: 278000,
      coverUrl: 'https://picsum.photos/seed/moonfield/400/400',
      genreSlug: 'indie-viet',
      moodTags: ['for_you', 'relax'],
      playCount: 1842900,
      isLiked: false,
      isDownloaded: false,
      lyrics: [
        LyricLine(timeMs: 0, line: 'Mùa thu đi qua phố vắng...'),
        LyricLine(timeMs: 4000, line: 'Cơn gió nhẹ lay hàng cây'),
        LyricLine(timeMs: 8000, line: 'Bước qua mùa cô đơn cùng giai điệu quen'),
      ],
    );

    _tracks['trk_mot_chieu_lo_dang'] = const TrackItem(
      id: 'trk_mot_chieu_lo_dang',
      title: 'Một chiều lơ đãng',
      artistId: 'art_mo',
      artistName: 'mơ.',
      albumId: 'alb_mo_late_night',
      albumTitle: 'Trôi Giữa Thành Phố',
      durationMs: 214000,
      coverUrl: 'https://picsum.photos/seed/moonfield/400/400',
      genreSlug: 'indie-viet',
      moodTags: ['for_you', 'relax', 'focus'],
      playCount: 920400,
      isLiked: false,
      isDownloaded: false,
      lyrics: [
        LyricLine(timeMs: 0, line: 'Chiều buông chậm trên mái phố'),
        LyricLine(timeMs: 4500, line: 'Một chút indie, một trời tự do'),
      ],
    );

    _tracks['trk_troi_giua_thanh_pho'] = const TrackItem(
      id: 'trk_troi_giua_thanh_pho',
      title: 'Trôi giữa thành phố',
      artistId: 'art_mo',
      artistName: 'mơ.',
      albumId: 'alb_mo_late_night',
      albumTitle: 'Trôi Giữa Thành Phố',
      durationMs: 236000,
      coverUrl: 'https://picsum.photos/seed/raincar/400/400',
      genreSlug: 'rnb-soul',
      moodTags: ['for_you', 'relax'],
      playCount: 785120,
      isLiked: false,
      isDownloaded: false,
      lyrics: [
        LyricLine(timeMs: 0, line: 'Ánh đèn vàng sau kính mưa'),
        LyricLine(timeMs: 4500, line: 'Nhịp R&B êm ái trôi qua đêm dài'),
      ],
    );

    _tracks['trk_mot_dem_say'] = const TrackItem(
      id: 'trk_mot_dem_say',
      title: 'Một đêm say',
      artistId: 'art_thinhsuy',
      artistName: 'Thịnh Suy',
      albumId: 'alb_thinh_suy',
      albumTitle: 'Một Đêm Say',
      durationMs: 252000,
      coverUrl: 'https://picsum.photos/seed/motdemsay/400/400',
      genreSlug: 'v-pop',
      moodTags: ['for_you', 'energy'],
      playCount: 2410000,
      isLiked: false,
      isDownloaded: false,
      lyrics: [
        LyricLine(timeMs: 0, line: 'Khi đôi môi em còn đỏ mọng...'),
      ],
    );

    _tracks['trk_nhung_ngay_diu_dang'] = const TrackItem(
      id: 'trk_nhung_ngay_diu_dang',
      title: 'Những ngày dịu dàng',
      artistId: 'art_mo',
      artistName: 'mơ.',
      albumId: 'alb_mo_late_night',
      albumTitle: 'Trôi Giữa Thành Phố',
      durationMs: 198000,
      coverUrl: 'https://picsum.photos/seed/purplehoodie/400/400',
      genreSlug: 'chill-lofi',
      moodTags: ['focus', 'relax'],
      playCount: 540200,
      isLiked: false,
      isDownloaded: false,
      lyrics: [
        LyricLine(timeMs: 0, line: 'Thả lỏng một chút cùng nhịp lo-fi'),
      ],
    );

    _playlists['pl_daily_mood_01'] = _PlaylistState(
      id: 'pl_daily_mood_01',
      ownerId: 'usr_mo_curator',
      curatorName: 'mơ.',
      title: 'Bật mood. Chạm cảm xúc.',
      description: 'Một chút indie, một trời tự do.',
      coverUrl: 'https://picsum.photos/seed/purplehoodie/600/400',
      badgeLabel: 'BẢN PHỐI MỖI NGÀY',
      genreLabel: 'Indie Việt',
      displayTrackCount: 30,
      isEditorial: true,
      moodSlug: 'for_you',
      trackIds: [
        'trk_buoc_qua_mua_co_don',
        'trk_mot_chieu_lo_dang',
        'trk_troi_giua_thanh_pho',
        'trk_mot_dem_say',
      ],
    );

    _playlists['pl_chieu_lo_dang'] = _PlaylistState(
      id: 'pl_chieu_lo_dang',
      ownerId: 'usr_minhanh',
      curatorName: 'mơ.',
      title: 'Một chiều lơ đãng',
      description: 'Những bản indie nhẹ nhàng cho buổi chiều thư thả.',
      coverUrl: 'https://picsum.photos/seed/moonfield/400/400',
      badgeLabel: 'INDIE VIỆT',
      genreLabel: 'Indie Việt',
      displayTrackCount: 24,
      isEditorial: true,
      moodSlug: 'for_you',
      trackIds: ['trk_buoc_qua_mua_co_don', 'trk_mot_chieu_lo_dang'],
    );

    _playlists['pl_troi_giua_thanh_pho'] = _PlaylistState(
      id: 'pl_troi_giua_thanh_pho',
      ownerId: 'usr_minhanh',
      curatorName: 'mơ.',
      title: 'Trôi giữa thành phố',
      description: 'R&B & Soul êm ái cho những chuyến xe đêm.',
      coverUrl: 'https://picsum.photos/seed/raincar/400/400',
      badgeLabel: 'LATE NIGHT',
      genreLabel: 'R&B, Soul',
      displayTrackCount: 32,
      isEditorial: true,
      moodSlug: 'relax',
      trackIds: ['trk_troi_giua_thanh_pho', 'trk_nhung_ngay_diu_dang'],
    );

    _playlists['pl_nhung_ngay_diu_dang'] = _PlaylistState(
      id: 'pl_nhung_ngay_diu_dang',
      ownerId: 'usr_minhanh',
      curatorName: 'Của bạn',
      title: 'Những ngày dịu dàng',
      description: 'Playlist cá nhân cho những ngày chậm lại.',
      coverUrl: 'https://picsum.photos/seed/purplehoodie/400/400',
      badgeLabel: '',
      genreLabel: 'Chill / Lo-fi',
      displayTrackCount: 18,
      isEditorial: false,
      moodSlug: 'focus',
      trackIds: ['trk_nhung_ngay_diu_dang', 'trk_mot_chieu_lo_dang'],
    );

    _playlists['pl_di_qua_thanh_xuan'] = _PlaylistState(
      id: 'pl_di_qua_thanh_xuan',
      ownerId: 'usr_minhanh',
      curatorName: 'Của bạn',
      title: 'Đi qua thanh xuân',
      description: 'Ký ức thanh xuân qua từng giai điệu.',
      coverUrl: 'https://picsum.photos/seed/moonfield/400/400',
      badgeLabel: '',
      genreLabel: 'V-Pop',
      displayTrackCount: 42,
      isEditorial: false,
      moodSlug: 'energy',
      trackIds: ['trk_mot_dem_say', 'trk_buoc_qua_mua_co_don'],
    );

    _searchHistory['usr_minhanh'] = [
      const SearchHistoryItem(
        id: 'sh_1',
        targetType: 'playlist',
        targetId: 'pl_chieu_lo_dang',
        title: 'Một chiều lơ đãng',
        subtitle: 'Playlist • mơ.',
        coverUrl: 'https://picsum.photos/seed/moonfield/400/400',
      ),
      const SearchHistoryItem(
        id: 'sh_2',
        targetType: 'playlist',
        targetId: 'pl_troi_giua_thanh_pho',
        title: 'Trôi giữa thành phố',
        subtitle: 'Playlist • mơ.',
        coverUrl: 'https://picsum.photos/seed/raincar/400/400',
      ),
    ];

    _notifications['usr_minhanh'] = [
      const NotificationItem(
        id: 'ntf_1',
        title: 'Bản phối mới hôm nay đã sẵn sàng',
        body: 'Bật mood. Chạm cảm xúc. — Tuyển tập Indie Việt dành riêng cho bạn.',
        unread: true,
        createdAt: '2026-12-05T07:00:00Z',
      ),
      const NotificationItem(
        id: 'ntf_2',
        title: 'Vũ. vừa phát hành phiên bản acoustic',
        body: 'Nghe ngay Bước qua mùa cô đơn trên Dream.',
        unread: false,
        createdAt: '2026-12-04T18:30:00Z',
      ),
    ];

    _playerStates['usr_minhanh'] = const PlayerStateSnapshot(
      currentTrackId: 'trk_buoc_qua_mua_co_don',
      positionMs: 42000,
      isPlaying: true,
      queueTrackIds: ['trk_buoc_qua_mua_co_don', 'trk_mot_chieu_lo_dang', 'trk_troi_giua_thanh_pho'],
    );
  }

  TrackItem _hydrateTrack(String userId, TrackItem track) {
    final user = _users[userId];
    return track.copyWith(
      isLiked: user?.likedTrackIds.contains(track.id) ?? false,
      isDownloaded: user?.downloadedTrackIds.contains(track.id) ?? false,
    );
  }

  ArtistItem _hydrateArtist(String userId, ArtistItem artist, {bool includeDetails = false}) {
    final user = _users[userId];
    final following = user?.followedArtistIds.contains(artist.id) ?? false;
    final topTracks = includeDetails
        ? _tracks.values
            .where((t) => t.artistId == artist.id)
            .map((t) => _hydrateTrack(userId, t))
            .toList()
        : const <TrackItem>[];
    final albums = includeDetails
        ? _albums.values.where((a) => a.artistId == artist.id).toList()
        : const <AlbumItem>[];
    return ArtistItem(
      id: artist.id,
      name: artist.name,
      slug: artist.slug,
      avatarUrl: artist.avatarUrl,
      verified: artist.verified,
      isFollowing: following,
      topTracks: topTracks,
      albums: albums,
    );
  }

  PlaylistItem _hydratePlaylist(String userId, _PlaylistState state, {bool withTracks = false}) {
    final user = _users[userId];
    final downloaded = user != null &&
        state.trackIds.isNotEmpty &&
        state.trackIds.any((tid) => user.downloadedTrackIds.contains(tid));
    final hydratedTracks = withTracks
        ? state.trackIds
            .map((id) => _tracks[id])
            .whereType<TrackItem>()
            .map((t) => _hydrateTrack(userId, t))
            .toList()
        : const <TrackItem>[];

    return PlaylistItem(
      id: state.id,
      ownerId: state.ownerId,
      curatorName: state.curatorName,
      title: state.title,
      description: state.description,
      coverUrl: state.coverUrl,
      badgeLabel: state.badgeLabel,
      genreLabel: state.genreLabel,
      trackCount: state.displayTrackCount > 0 ? state.displayTrackCount : state.trackIds.length,
      isEditorial: state.isEditorial,
      isDownloaded: downloaded,
      moodSlug: state.moodSlug,
      isPublic: state.isPublic,
      tracks: hydratedTracks,
    );
  }

  UserProfile _buildUserProfile(_UserState u) {
    final ownPlaylists = _playlists.values.where((p) => p.ownerId == u.id).length;
    return UserProfile(
      id: u.id,
      email: u.email,
      handle: u.handle,
      displayName: u.displayName,
      avatarUrl: u.avatarUrl,
      planTier: u.planTier,
      playlistCount: ownPlaylists,
      likedTrackCount: u.likedTrackIds.length,
      followingCount: u.followedArtistIds.length,
      audioQuality: u.audioQuality,
      sleepTimerMinutes: u.sleepTimerMinutes,
      wifiOnlyDownload: u.wifiOnlyDownload,
      normalizeVolume: u.normalizeVolume,
    );
  }

  @override
  Future<AuthRecord?> findAuthByEmail(String email) async {
    final normalized = email.trim().toLowerCase();
    for (final u in _users.values) {
      if (u.email.toLowerCase() == normalized) {
        return AuthRecord(user: _buildUserProfile(u), passwordHash: u.passwordHash);
      }
    }
    return null;
  }

  @override
  Future<bool> isHandleTaken(String handle, {String? excludeUserId}) async {
    final normalized = handle.trim().toLowerCase();
    return _users.values.any(
      (u) => u.handle.toLowerCase() == normalized && u.id != excludeUserId,
    );
  }

  @override
  Future<UserProfile> createUser({
    required String email,
    required String displayName,
    required String handle,
    required String passwordHash,
  }) async {
    final id = 'usr_${++_idSeq}';
    final user = _UserState(
      id: id,
      email: email.trim().toLowerCase(),
      handle: handle.trim(),
      displayName: displayName.trim(),
      avatarUrl: 'https://picsum.photos/seed/$id/200/200',
      passwordHash: passwordHash,
      planTier: 'free',
      audioQuality: 'auto',
      sleepTimerMinutes: 0,
      wifiOnlyDownload: true,
      normalizeVolume: true,
      likedTrackIds: <String>{},
      downloadedTrackIds: <String>{},
      followedArtistIds: <String>{},
    );
    _users[id] = user;
    _searchHistory[id] = [];
    _notifications[id] = [
      NotificationItem(
        id: 'ntf_welcome_$id',
        title: 'Chào mừng đến với Dream',
        body: 'Khám phá những giai điệu hợp gu của bạn ngay hôm nay.',
        unread: true,
        createdAt: DateTime.now().toUtc().toIso8601String(),
      ),
    ];
    return _buildUserProfile(user);
  }

  @override
  Future<UserProfile?> getUserProfile(String userId) async {
    final u = _users[userId];
    return u == null ? null : _buildUserProfile(u);
  }

  @override
  Future<UserProfile?> updateUserProfile({
    required String userId,
    String? displayName,
    String? handle,
    String? avatarUrl,
  }) async {
    final u = _users[userId];
    if (u == null) return null;
    if (displayName != null && displayName.trim().isNotEmpty) {
      u.displayName = displayName.trim();
    }
    if (handle != null && handle.trim().isNotEmpty) {
      u.handle = handle.trim();
    }
    if (avatarUrl != null && avatarUrl.trim().isNotEmpty) {
      u.avatarUrl = avatarUrl.trim();
    }
    return _buildUserProfile(u);
  }

  @override
  Future<bool> updateUserPassword({
    required String userId,
    required String currentPasswordHash,
    required String newPasswordHash,
  }) async {
    final u = _users[userId];
    if (u == null || u.passwordHash != currentPasswordHash) return false;
    u.passwordHash = newPasswordHash;
    return true;
  }

  @override
  Future<UserProfile?> updateUserSettings({
    required String userId,
    String? audioQuality,
    int? sleepTimerMinutes,
    bool? wifiOnlyDownload,
    bool? normalizeVolume,
  }) async {
    final u = _users[userId];
    if (u == null) return null;
    if (audioQuality != null) u.audioQuality = audioQuality;
    if (sleepTimerMinutes != null) u.sleepTimerMinutes = sleepTimerMinutes;
    if (wifiOnlyDownload != null) u.wifiOnlyDownload = wifiOnlyDownload;
    if (normalizeVolume != null) u.normalizeVolume = normalizeVolume;
    return _buildUserProfile(u);
  }

  @override
  Future<UserProfile?> upgradeToPlus(
    String userId, {
    String planCode = 'dream_plus_monthly',
  }) async {
    final u = _users[userId];
    if (u == null) return null;
    u.planTier = 'plus';
    return _buildUserProfile(u);
  }

  @override
  Future<UserProfile?> cancelSubscription(String userId) async {
    final u = _users[userId];
    if (u == null) return null;
    u.planTier = 'free';
    return _buildUserProfile(u);
  }

  @override
  Future<PaymentOrder?> createQrPaymentOrder({
    required String userId,
    required String planCode,
    String paymentMethod = 'vietqr',
  }) async {
    if (!_users.containsKey(userId)) return null;
    final plan = DreamSubscriptionCatalog.findPurchasablePlan(planCode);
    if (plan == null) return null;

    final orderId = 'ord_${++_idSeq}';
    final expiresAt = DateTime.now().toUtc().add(const Duration(minutes: 15)).toIso8601String();
    final order = PaymentOrder(
      id: orderId,
      userId: userId,
      planCode: plan.code,
      planName: plan.name,
      amountVnd: plan.priceVnd,
      paymentMethod: paymentMethod,
      qrPayload: DreamSubscriptionCatalog.buildVietQrPayload(
        orderId: orderId,
        amountVnd: plan.priceVnd,
      ),
      bankName: DreamSubscriptionCatalog.bankName,
      accountNumber: DreamSubscriptionCatalog.accountNumber,
      accountName: DreamSubscriptionCatalog.accountName,
      transferContent: DreamSubscriptionCatalog.buildTransferContent(orderId),
      status: 'pending',
      expiresAt: expiresAt,
    );
    _paymentOrders[orderId] = order;
    return order;
  }

  @override
  Future<PaymentOrder?> getPaymentOrder(String userId, String orderId) async {
    final order = _paymentOrders[orderId];
    if (order == null || order.userId != userId) return null;
    if (order.status == 'pending') {
      final expiry = DateTime.tryParse(order.expiresAt);
      if (expiry != null && DateTime.now().toUtc().isAfter(expiry)) {
        final expired = order.copyWith(status: 'expired');
        _paymentOrders[orderId] = expired;
        return expired;
      }
    }
    return order;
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
    if (order.status == 'paid') {
      final user = await getUserProfile(userId);
      return PaymentOrderMutationResult(status: MutationStatus.ok, order: order, user: user);
    }

    final paid = order.copyWith(
      status: 'paid',
      paidAt: DateTime.now().toUtc().toIso8601String(),
    );
    _paymentOrders[orderId] = paid;
    final user = await upgradeToPlus(userId, planCode: order.planCode);
    return PaymentOrderMutationResult(status: MutationStatus.ok, order: paid, user: user);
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
    final cancelled = order.copyWith(status: 'cancelled');
    _paymentOrders[orderId] = cancelled;
    return PaymentOrderMutationResult(status: MutationStatus.ok, order: cancelled);
  }

  @override
  Future<DiscoverPayload> getDiscover({
    required String userId,
    required String moodSlug,
  }) async {
    final moods = _moods
        .map((m) => MoodChip(id: m.id, slug: m.slug, label: m.label, active: m.slug == moodSlug))
        .toList();

    final hero = _hydratePlaylist(userId, _playlists['pl_daily_mood_01']!, withTracks: true);
    final matches = await getTasteMatches(userId: userId, moodSlug: moodSlug);
    final featuredTracks = _tracks.values
        .where((t) => moodSlug == 'for_you' || t.moodTags.contains(moodSlug))
        .map((t) => _hydrateTrack(userId, t))
        .toList();

    return DiscoverPayload(
      moods: moods,
      heroMix: hero,
      tasteMatches: matches,
      featuredTracks: featuredTracks,
    );
  }

  @override
  Future<List<PlaylistItem>> getTasteMatches({
    required String userId,
    String moodSlug = 'for_you',
    int limit = 20,
    int offset = 0,
  }) async {
    final filtered = _playlists.values
        .where((p) => p.id != 'pl_daily_mood_01')
        .where((p) => moodSlug == 'for_you' || p.moodSlug == moodSlug || p.isEditorial)
        .map((p) => _hydratePlaylist(userId, p))
        .toList();
    if (offset >= filtered.length) return const [];
    final end = (offset + limit).clamp(0, filtered.length);
    return filtered.sublist(offset, end);
  }

  @override
  Future<List<NotificationItem>> getNotifications(String userId) async {
    return List.unmodifiable(_notifications[userId] ?? const []);
  }

  @override
  Future<void> markNotificationsRead(String userId, {String? notificationId}) async {
    final list = _notifications[userId];
    if (list == null) return;
    for (var i = 0; i < list.length; i++) {
      if (notificationId == null || list[i].id == notificationId) {
        list[i] = list[i].copyWith(unread: false);
      }
    }
  }

  @override
  Future<List<GenreItem>> getGenres() async => List.unmodifiable(_genres);

  @override
  Future<Map<String, dynamic>?> getGenreDetail(String userId, String slug) async {
    GenreItem? genre;
    for (final g in _genres) {
      if (g.slug == slug) {
        genre = g;
        break;
      }
    }
    if (genre == null) return null;

    final tracks = _tracks.values
        .where((t) => t.genreSlug == slug)
        .map((t) => _hydrateTrack(userId, t))
        .toList();
    final playlists = _playlists.values
        .where((p) => p.genreLabel.toLowerCase().contains(genre!.name.split(' ').first.toLowerCase()))
        .map((p) => _hydratePlaylist(userId, p))
        .toList();

    return {
      'genre': genre.toJson(),
      'tracks': tracks.map((t) => t.toJson()).toList(),
      'playlists': playlists.map((p) => p.toJson()).toList(),
    };
  }

  @override
  Future<Map<String, dynamic>> search({
    required String userId,
    required String query,
    String type = 'all',
  }) async {
    final q = query.trim().toLowerCase();
    final matchedTracks = (type == 'all' || type == 'track')
        ? _tracks.values
            .where((t) =>
                q.isEmpty ||
                t.title.toLowerCase().contains(q) ||
                t.artistName.toLowerCase().contains(q) ||
                t.genreSlug.toLowerCase().contains(q))
            .map((t) => _hydrateTrack(userId, t))
            .toList()
        : const <TrackItem>[];

    final matchedPlaylists = (type == 'all' || type == 'playlist')
        ? _playlists.values
            .where((p) =>
                q.isEmpty ||
                p.title.toLowerCase().contains(q) ||
                p.curatorName.toLowerCase().contains(q) ||
                p.genreLabel.toLowerCase().contains(q))
            .map((p) => _hydratePlaylist(userId, p))
            .toList()
        : const <PlaylistItem>[];

    final matchedArtists = (type == 'all' || type == 'artist')
        ? _artists.values
            .where((a) => q.isEmpty || a.name.toLowerCase().contains(q))
            .map((a) => _hydrateArtist(userId, a))
            .toList()
        : const <ArtistItem>[];

    final matchedAlbums = (type == 'all' || type == 'album')
        ? _albums.values
            .where((al) =>
                q.isEmpty ||
                al.title.toLowerCase().contains(q) ||
                al.artistName.toLowerCase().contains(q))
            .toList()
        : const <AlbumItem>[];

    return {
      'query': query,
      'tracks': matchedTracks.map((t) => t.toJson()).toList(),
      'playlists': matchedPlaylists.map((p) => p.toJson()).toList(),
      'artists': matchedArtists.map((a) => a.toJson()).toList(),
      'albums': matchedAlbums.map((al) => al.toJson()).toList(),
    };
  }

  @override
  Future<List<SearchHistoryItem>> getSearchHistory(String userId) async {
    return List.unmodifiable(_searchHistory[userId] ?? const []);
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
    final list = _searchHistory.putIfAbsent(userId, () => []);
    list.removeWhere((e) => e.targetId == targetId && e.targetType == targetType);
    final item = SearchHistoryItem(
      id: 'sh_${++_idSeq}',
      targetType: targetType,
      targetId: targetId,
      title: title,
      subtitle: subtitle,
      coverUrl: coverUrl,
    );
    list.insert(0, item);
    if (list.length > 12) list.removeLast();
    return item;
  }

  @override
  Future<void> deleteSearchHistoryItem(String userId, String historyId) async {
    _searchHistory[userId]?.removeWhere((e) => e.id == historyId);
  }

  @override
  Future<void> clearSearchHistory(String userId) async {
    _searchHistory[userId]?.clear();
  }

  @override
  Future<TrackItem?> recognizeAudioSample(String userId, {String? hint}) async {
    if (hint != null && hint.trim().isNotEmpty) {
      final h = hint.toLowerCase();
      for (final t in _tracks.values) {
        if (t.title.toLowerCase().contains(h) || t.artistName.toLowerCase().contains(h)) {
          return _hydrateTrack(userId, t);
        }
      }
    }
    return _hydrateTrack(userId, _tracks['trk_buoc_qua_mua_co_don']!);
  }

  @override
  Future<TrackItem?> getTrack(String userId, String trackId) async {
    final t = _tracks[trackId];
    return t == null ? null : _hydrateTrack(userId, t);
  }

  @override
  Future<List<LyricLine>> getTrackLyrics(String trackId) async {
    return _tracks[trackId]?.lyrics ?? const [];
  }

  @override
  Future<void> recordPlayEvent({
    required String userId,
    required String trackId,
    required int playedMs,
    required String source,
  }) async {
    final t = _tracks[trackId];
    if (t == null) return;
    if (playedMs >= 10000) {
      _tracks[trackId] = t.copyWith(playCount: t.playCount + 1);
    }
    final list = _listeningHistory.putIfAbsent(userId, () => []);
    list.insert(
      0,
      ListeningHistoryEntry(
        track: _hydrateTrack(userId, _tracks[trackId]!),
        playedMs: playedMs,
        source: source,
        playedAt: DateTime.now().toUtc().toIso8601String(),
      ),
    );
    if (list.length > 50) list.removeLast();
  }

  @override
  Future<List<ListeningHistoryEntry>> getListeningHistory(
    String userId, {
    int limit = 20,
  }) async {
    final list = _listeningHistory[userId] ?? const [];
    return list.take(limit).toList();
  }

  @override
  Future<ArtistItem?> getArtist(String userId, String artistId) async {
    final artist = _artists[artistId];
    return artist == null ? null : _hydrateArtist(userId, artist, includeDetails: true);
  }

  @override
  Future<bool> setArtistFollowed(String userId, String artistId, bool followed) async {
    final u = _users[userId];
    if (u == null || !_artists.containsKey(artistId)) return false;
    if (followed) {
      u.followedArtistIds.add(artistId);
    } else {
      u.followedArtistIds.remove(artistId);
    }
    return true;
  }

  @override
  Future<AlbumItem?> getAlbum(String userId, String albumId) async {
    final album = _albums[albumId];
    if (album == null) return null;
    final tracks = _tracks.values
        .where((t) => t.albumId == albumId)
        .map((t) => _hydrateTrack(userId, t))
        .toList();
    return AlbumItem(
      id: album.id,
      artistId: album.artistId,
      artistName: album.artistName,
      title: album.title,
      coverUrl: album.coverUrl,
      releaseDate: album.releaseDate,
      albumType: album.albumType,
      tracks: tracks,
    );
  }

  @override
  Future<PlayerStateSnapshot> getPlayerState(String userId) async {
    return _playerStates[userId] ??
        const PlayerStateSnapshot(
          currentTrackId: 'trk_buoc_qua_mua_co_don',
          positionMs: 0,
          isPlaying: false,
          queueTrackIds: ['trk_buoc_qua_mua_co_don'],
        );
  }

  @override
  Future<PlayerStateSnapshot> savePlayerState(
    String userId,
    PlayerStateSnapshot state,
  ) async {
    _playerStates[userId] = state;
    return state;
  }

  @override
  Future<LibraryOverview> getLibrary({
    required String userId,
    String filterType = 'all',
    String sort = 'recent',
  }) async {
    final u = _users[userId];
    final liked = await getLikedTracks(userId);
    final downloaded = await getDownloadedTracks(userId);
    final playlists = _playlists.values
        .where((p) => p.ownerId == userId || p.id == 'pl_daily_mood_01')
        .where((p) {
          if (filterType == 'playlist') return true;
          if (filterType == 'album') return p.isEditorial;
          return true;
        })
        .map((p) => _hydratePlaylist(userId, p))
        .toList();

    if (sort == 'alpha') {
      playlists.sort((a, b) => a.title.compareTo(b.title));
    } else if (sort == 'track_count') {
      playlists.sort((a, b) => b.trackCount.compareTo(a.trackCount));
    }

    final followedArtists = (u?.followedArtistIds ?? const <String>{})
        .map((id) => _artists[id])
        .whereType<ArtistItem>()
        .map((a) => _hydrateArtist(userId, a))
        .toList();

    final albums = _albums.values.toList();

    return LibraryOverview(
      likedCount: u?.likedTrackIds.length ?? liked.length,
      downloadedCount: u?.downloadedTrackIds.length ?? downloaded.length,
      playlists: playlists,
      likedTracks: liked,
      downloadedTracks: downloaded,
      followedArtists: followedArtists,
      albums: albums,
    );
  }

  @override
  Future<List<TrackItem>> getLikedTracks(String userId) async {
    final u = _users[userId];
    if (u == null) return const [];
    return u.likedTrackIds
        .map((id) => _tracks[id])
        .whereType<TrackItem>()
        .map((t) => _hydrateTrack(userId, t))
        .toList();
  }

  @override
  Future<bool> setTrackLiked(String userId, String trackId, bool liked) async {
    final u = _users[userId];
    if (u == null || !_tracks.containsKey(trackId)) return false;
    if (liked) {
      u.likedTrackIds.add(trackId);
    } else {
      u.likedTrackIds.remove(trackId);
    }
    return true;
  }

  @override
  Future<List<TrackItem>> getDownloadedTracks(String userId) async {
    final u = _users[userId];
    if (u == null) return const [];
    return u.downloadedTrackIds
        .map((id) => _tracks[id])
        .whereType<TrackItem>()
        .map((t) => _hydrateTrack(userId, t))
        .toList();
  }

  @override
  Future<bool> setTrackDownloaded(String userId, String trackId, bool downloaded) async {
    final u = _users[userId];
    if (u == null || !_tracks.containsKey(trackId)) return false;
    if (downloaded) {
      u.downloadedTrackIds.add(trackId);
    } else {
      u.downloadedTrackIds.remove(trackId);
    }
    return true;
  }

  @override
  Future<PlaylistItem?> getPlaylist(String userId, String playlistId) async {
    final state = _playlists[playlistId];
    if (state == null) return null;
    if (!state.isPublic && state.ownerId != userId) return null;
    return _hydratePlaylist(userId, state, withTracks: true);
  }

  @override
  Future<PlaylistItem> createPlaylist({
    required String userId,
    required String title,
    String description = '',
    bool isPublic = true,
  }) async {
    final id = 'pl_${++_idSeq}';
    final state = _PlaylistState(
      id: id,
      ownerId: userId,
      curatorName: 'Của bạn',
      title: title.trim(),
      description: description.trim(),
      coverUrl: 'https://picsum.photos/seed/$id/400/400',
      badgeLabel: '',
      genreLabel: 'Của bạn',
      displayTrackCount: 0,
      isEditorial: false,
      isPublic: isPublic,
      moodSlug: 'for_you',
      trackIds: [],
    );
    _playlists[id] = state;
    return _hydratePlaylist(userId, state, withTracks: true);
  }

  @override
  Future<PlaylistMutationResult> updatePlaylist({
    required String userId,
    required String playlistId,
    String? title,
    String? description,
    bool? isPublic,
  }) async {
    final state = _playlists[playlistId];
    if (state == null) {
      return const PlaylistMutationResult(status: MutationStatus.notFound);
    }
    if (state.ownerId != userId || state.isEditorial) {
      return const PlaylistMutationResult(status: MutationStatus.forbidden);
    }
    if (title != null && title.trim().isNotEmpty) state.title = title.trim();
    if (description != null) state.description = description.trim();
    if (isPublic != null) state.isPublic = isPublic;
    return PlaylistMutationResult(
      status: MutationStatus.ok,
      playlist: _hydratePlaylist(userId, state, withTracks: true),
    );
  }

  @override
  Future<PlaylistMutationResult> addTrackToPlaylist({
    required String userId,
    required String playlistId,
    required String trackId,
  }) async {
    final state = _playlists[playlistId];
    if (state == null || !_tracks.containsKey(trackId)) {
      return const PlaylistMutationResult(status: MutationStatus.notFound);
    }
    if (state.ownerId != userId || state.isEditorial) {
      return const PlaylistMutationResult(status: MutationStatus.forbidden);
    }
    if (!state.trackIds.contains(trackId)) {
      state.trackIds.add(trackId);
      state.displayTrackCount = state.trackIds.length;
    }
    return PlaylistMutationResult(
      status: MutationStatus.ok,
      playlist: _hydratePlaylist(userId, state, withTracks: true),
    );
  }

  @override
  Future<PlaylistMutationResult> removeTrackFromPlaylist({
    required String userId,
    required String playlistId,
    required String trackId,
  }) async {
    final state = _playlists[playlistId];
    if (state == null) {
      return const PlaylistMutationResult(status: MutationStatus.notFound);
    }
    if (state.ownerId != userId || state.isEditorial) {
      return const PlaylistMutationResult(status: MutationStatus.forbidden);
    }
    state.trackIds.remove(trackId);
    state.displayTrackCount = state.trackIds.length;
    return PlaylistMutationResult(
      status: MutationStatus.ok,
      playlist: _hydratePlaylist(userId, state, withTracks: true),
    );
  }

  @override
  Future<PlaylistMutationResult> downloadPlaylist({
    required String userId,
    required String playlistId,
  }) async {
    final state = _playlists[playlistId];
    final u = _users[userId];
    if (state == null || u == null) {
      return const PlaylistMutationResult(status: MutationStatus.notFound);
    }
    for (final trackId in state.trackIds) {
      if (_tracks.containsKey(trackId)) {
        u.downloadedTrackIds.add(trackId);
      }
    }
    return PlaylistMutationResult(
      status: MutationStatus.ok,
      playlist: _hydratePlaylist(userId, state, withTracks: true),
    );
  }

  @override
  Future<MutationStatus> deletePlaylist(String userId, String playlistId) async {
    final state = _playlists[playlistId];
    if (state == null) return MutationStatus.notFound;
    if (state.ownerId != userId || state.isEditorial) return MutationStatus.forbidden;
    _playlists.remove(playlistId);
    return MutationStatus.ok;
  }
}

class _UserState {
  _UserState({
    required this.id,
    required this.email,
    required this.handle,
    required this.displayName,
    required this.avatarUrl,
    required this.passwordHash,
    required this.planTier,
    required this.audioQuality,
    required this.sleepTimerMinutes,
    required this.wifiOnlyDownload,
    required this.normalizeVolume,
    required this.likedTrackIds,
    required this.downloadedTrackIds,
    required this.followedArtistIds,
  });

  final String id;
  final String email;
  String handle;
  String displayName;
  String avatarUrl;
  String passwordHash;
  String planTier;
  String audioQuality;
  int sleepTimerMinutes;
  bool wifiOnlyDownload;
  bool normalizeVolume;
  final Set<String> likedTrackIds;
  final Set<String> downloadedTrackIds;
  final Set<String> followedArtistIds;
}

class _PlaylistState {
  _PlaylistState({
    required this.id,
    required this.ownerId,
    required this.curatorName,
    required this.title,
    required this.description,
    required this.coverUrl,
    required this.badgeLabel,
    required this.genreLabel,
    required this.displayTrackCount,
    required this.isEditorial,
    required this.moodSlug,
    required this.trackIds,
    this.isPublic = true,
  });

  final String id;
  final String ownerId;
  final String curatorName;
  String title;
  String description;
  final String coverUrl;
  final String badgeLabel;
  final String genreLabel;
  int displayTrackCount;
  final bool isEditorial;
  final String moodSlug;
  bool isPublic;
  final List<String> trackIds;
}
