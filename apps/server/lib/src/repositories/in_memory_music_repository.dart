import '../auth/jwt_service.dart';
import '../models/music_models.dart';
import 'music_repository.dart';

/// Seeded in-memory implementation matching `db/migrations/002_seed.sql`.
/// Used for fast isolated automated tests and local fallback when PostgreSQL is offline.
class InMemoryMusicRepository implements MusicRepository {
  InMemoryMusicRepository() {
    _seed();
  }

  final Map<String, _UserState> _users = {};
  final List<MoodChip> _moods = [];
  final List<GenreItem> _genres = [];
  final Map<String, TrackItem> _tracks = {};
  final Map<String, _PlaylistState> _playlists = {};
  final Map<String, List<SearchHistoryItem>> _searchHistory = {};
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
      followingCount: 12,
      audioQuality: 'auto',
      sleepTimerMinutes: 0,
      likedTrackIds: {'trk_buoc_qua_mua_co_don', 'trk_mot_chieu_lo_dang'},
      downloadedTrackIds: {'trk_buoc_qua_mua_co_don', 'trk_troi_giua_thanh_pho'},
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

    _tracks['trk_buoc_qua_mua_co_don'] = const TrackItem(
      id: 'trk_buoc_qua_mua_co_don',
      title: 'Bước qua mùa cô đơn',
      artistId: 'art_vu',
      artistName: 'Vũ.',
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
  }

  TrackItem _hydrateTrack(String userId, TrackItem track) {
    final user = _users[userId];
    return track.copyWith(
      isLiked: user?.likedTrackIds.contains(track.id) ?? false,
      isDownloaded: user?.downloadedTrackIds.contains(track.id) ?? false,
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
      playlistCount: ownPlaylists + 1,
      likedTrackCount: u.likedTrackIds.length,
      followingCount: u.followingCount,
      audioQuality: u.audioQuality,
      sleepTimerMinutes: u.sleepTimerMinutes,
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
      followingCount: 0,
      audioQuality: 'auto',
      sleepTimerMinutes: 0,
      likedTrackIds: <String>{},
      downloadedTrackIds: <String>{},
    );
    _users[id] = user;
    _searchHistory[id] = [];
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
  Future<UserProfile?> updateUserSettings({
    required String userId,
    String? audioQuality,
    int? sleepTimerMinutes,
  }) async {
    final u = _users[userId];
    if (u == null) return null;
    if (audioQuality != null) u.audioQuality = audioQuality;
    if (sleepTimerMinutes != null) u.sleepTimerMinutes = sleepTimerMinutes;
    return _buildUserProfile(u);
  }

  @override
  Future<UserProfile?> upgradeToPlus(String userId) async {
    final u = _users[userId];
    if (u == null) return null;
    u.planTier = 'plus';
    return _buildUserProfile(u);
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

    final matches = _playlists.values
        .where((p) => p.id != 'pl_daily_mood_01')
        .where((p) => moodSlug == 'for_you' || p.moodSlug == moodSlug || p.isEditorial)
        .map((p) => _hydratePlaylist(userId, p))
        .toList();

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
  Future<List<GenreItem>> getGenres() async => List.unmodifiable(_genres);

  @override
  Future<Map<String, dynamic>> search({
    required String userId,
    required String query,
    String type = 'all',
  }) async {
    final q = query.trim().toLowerCase();
    final matchedTracks = _tracks.values
        .where((t) =>
            q.isEmpty ||
            t.title.toLowerCase().contains(q) ||
            t.artistName.toLowerCase().contains(q) ||
            t.genreSlug.toLowerCase().contains(q))
        .map((t) => _hydrateTrack(userId, t))
        .toList();

    final matchedPlaylists = _playlists.values
        .where((p) =>
            q.isEmpty ||
            p.title.toLowerCase().contains(q) ||
            p.curatorName.toLowerCase().contains(q) ||
            p.genreLabel.toLowerCase().contains(q))
        .map((p) => _hydratePlaylist(userId, p))
        .toList();

    return {
      'query': query,
      'tracks': (type == 'all' || type == 'track') ? matchedTracks.map((t) => t.toJson()).toList() : [],
      'playlists':
          (type == 'all' || type == 'playlist') ? matchedPlaylists.map((p) => p.toJson()).toList() : [],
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
    if (t != null && playedMs >= 10000) {
      _tracks[trackId] = t.copyWith(playCount: t.playCount + 1);
    }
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

    return LibraryOverview(
      likedCount: u?.likedTrackIds.length ?? liked.length,
      downloadedCount: u?.downloadedTrackIds.length ?? downloaded.length,
      playlists: playlists,
      likedTracks: liked,
      downloadedTracks: downloaded,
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
  Future<void> setTrackLiked(String userId, String trackId, bool liked) async {
    final u = _users[userId];
    if (u == null || !_tracks.containsKey(trackId)) return;
    if (liked) {
      u.likedTrackIds.add(trackId);
    } else {
      u.likedTrackIds.remove(trackId);
    }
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
  Future<void> setTrackDownloaded(String userId, String trackId, bool downloaded) async {
    final u = _users[userId];
    if (u == null || !_tracks.containsKey(trackId)) return;
    if (downloaded) {
      u.downloadedTrackIds.add(trackId);
    } else {
      u.downloadedTrackIds.remove(trackId);
    }
  }

  @override
  Future<PlaylistItem?> getPlaylist(String userId, String playlistId) async {
    final state = _playlists[playlistId];
    return state == null ? null : _hydratePlaylist(userId, state, withTracks: true);
  }

  @override
  Future<PlaylistItem> createPlaylist({
    required String userId,
    required String title,
    String description = '',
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
      moodSlug: 'for_you',
      trackIds: [],
    );
    _playlists[id] = state;
    return _hydratePlaylist(userId, state, withTracks: true);
  }

  @override
  Future<PlaylistItem?> addTrackToPlaylist({
    required String userId,
    required String playlistId,
    required String trackId,
  }) async {
    final state = _playlists[playlistId];
    if (state == null || !_tracks.containsKey(trackId)) return null;
    if (!state.trackIds.contains(trackId)) {
      state.trackIds.add(trackId);
      state.displayTrackCount = state.trackIds.length;
    }
    return _hydratePlaylist(userId, state, withTracks: true);
  }

  @override
  Future<bool> deletePlaylist(String userId, String playlistId) async {
    final state = _playlists[playlistId];
    if (state == null || state.ownerId != userId || state.isEditorial) return false;
    _playlists.remove(playlistId);
    return true;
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
    required this.followingCount,
    required this.audioQuality,
    required this.sleepTimerMinutes,
    required this.likedTrackIds,
    required this.downloadedTrackIds,
  });

  final String id;
  final String email;
  String handle;
  String displayName;
  String avatarUrl;
  final String passwordHash;
  String planTier;
  int followingCount;
  String audioQuality;
  int sleepTimerMinutes;
  final Set<String> likedTrackIds;
  final Set<String> downloadedTrackIds;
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
  });

  final String id;
  final String ownerId;
  final String curatorName;
  final String title;
  final String description;
  final String coverUrl;
  final String badgeLabel;
  final String genreLabel;
  int displayTrackCount;
  final bool isEditorial;
  final String moodSlug;
  final List<String> trackIds;
}
