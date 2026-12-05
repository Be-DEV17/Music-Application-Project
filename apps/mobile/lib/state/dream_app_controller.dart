import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/dream_models.dart';
import '../services/dream_api_client.dart';

class DreamAppController extends ChangeNotifier {
  DreamAppController({required this.api});

  final DreamApiClient api;

  int currentTabIndex = 0;
  bool isLoading = true;
  bool isConnected = false;
  String? errorMessage;

  String selectedMood = 'for_you';
  String libraryFilter = 'all';
  String librarySort = 'recent';

  DreamUser? user;
  DreamDiscoverData? discoverData;
  List<DreamGenre> genres = const [];
  List<DreamSearchHistory> recentSearches = const [];
  DreamLibraryData? libraryData;
  List<DreamSubscriptionPlan> subscriptionPlans = const [];
  DreamPaymentOrder? activeQrOrder;
  bool isBillingBusy = false;

  String searchQuery = '';
  List<DreamTrack> searchTracks = const [];
  List<DreamPlaylist> searchPlaylists = const [];
  DreamTrack? recognizedTrack;

  // Player state
  DreamTrack? currentTrack;
  List<DreamTrack> queue = const [];
  bool isPlaying = true;
  int positionMs = 42000;
  String? currentStreamUrl;
  String grantedQuality = 'high';
  List<DreamLyricLine> currentLyrics = const [];
  Timer? _ticker;
  bool _isDisposed = false;

  Future<void> initialize() async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();

    try {
      user = await api.login(
        email: 'minhanh@dreammusic.app',
        password: 'dream2026',
      );
      final results = await Future.wait([
        api.getDiscover(mood: selectedMood),
        api.getGenres(),
        api.getRecentSearch(),
        api.getLibrary(type: libraryFilter, sort: librarySort),
      ]);
      discoverData = results[0] as DreamDiscoverData;
      genres = results[1] as List<DreamGenre>;
      recentSearches = results[2] as List<DreamSearchHistory>;
      libraryData = results[3] as DreamLibraryData;
      isConnected = true;

      final tracks = discoverData?.featuredTracks ?? const [];
      if (tracks.isNotEmpty) {
        queue = tracks;
        currentTrack = tracks.first;
        await _loadTrackStreamAndLyrics(tracks.first);
      }
    } catch (e) {
      isConnected = false;
      errorMessage = e.toString();
      _applyOfflineSeed();
    } finally {
      isLoading = false;
      _ensureTicker();
      notifyListeners();
    }
  }

  void setTab(int index) {
    currentTabIndex = index;
    notifyListeners();
  }

  Future<void> selectMood(String moodId) async {
    selectedMood = moodId;
    notifyListeners();
    if (!isConnected) return;
    try {
      discoverData = await api.getDiscover(mood: moodId);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> playTrack(DreamTrack track, {List<DreamTrack>? newQueue}) async {
    currentTrack = track;
    if (newQueue != null && newQueue.isNotEmpty) {
      queue = newQueue;
    }
    isPlaying = true;
    positionMs = 0;
    notifyListeners();
    await _loadTrackStreamAndLyrics(track);
    notifyListeners();
  }

  Future<void> playPlaylistById(String playlistId) async {
    if (isConnected) {
      try {
        final pl = await api.getPlaylist(playlistId);
        if (pl.tracks.isNotEmpty) {
          await playTrack(pl.tracks.first, newQueue: pl.tracks);
          return;
        }
      } catch (_) {}
    }
    if (queue.isNotEmpty) {
      await playTrack(queue.first);
    }
  }

  void togglePlayPause() {
    isPlaying = !isPlaying;
    notifyListeners();
  }

  void seekTo(int ms) {
    final maxMs = currentTrack?.durationMs ?? 180000;
    positionMs = ms.clamp(0, maxMs);
    notifyListeners();
  }

  Future<void> skipNext() async {
    if (queue.isEmpty || currentTrack == null) return;
    final idx = queue.indexWhere((t) => t.id == currentTrack!.id);
    final next = queue[(idx + 1) % queue.length];
    await playTrack(next);
  }

  Future<void> skipPrevious() async {
    if (queue.isEmpty || currentTrack == null) return;
    final idx = queue.indexWhere((t) => t.id == currentTrack!.id);
    final prev = queue[(idx - 1 + queue.length) % queue.length];
    await playTrack(prev);
  }

  Future<void> toggleLikeCurrentTrack() async {
    final track = currentTrack;
    if (track == null) return;
    await toggleTrackLike(track);
  }

  Future<void> toggleDownloadCurrentTrack() async {
    final track = currentTrack;
    if (track == null) return;
    await toggleTrackDownload(track);
  }

  Future<void> toggleTrackLike(DreamTrack track) async {
    final nextLiked = !track.isLiked;
    if (currentTrack?.id == track.id) {
      currentTrack = currentTrack!.copyWith(isLiked: nextLiked);
    }
    queue = queue
        .map((t) => t.id == track.id ? t.copyWith(isLiked: nextLiked) : t)
        .toList();
    notifyListeners();

    if (isConnected) {
      await api.setTrackLiked(track.id, nextLiked);
      libraryData = await api.getLibrary(type: libraryFilter, sort: librarySort);
      user = await api.getProfile();
      notifyListeners();
    } else if (libraryData != null) {
      final updatedLikes = nextLiked
          ? [track.copyWith(isLiked: true), ...libraryData!.likedTracks.where((t) => t.id != track.id)]
          : libraryData!.likedTracks.where((t) => t.id != track.id).toList();
      libraryData = DreamLibraryData(
        likedCount: updatedLikes.length,
        downloadedCount: libraryData!.downloadedCount,
        playlists: libraryData!.playlists,
        likedTracks: updatedLikes,
        downloadedTracks: libraryData!.downloadedTracks,
        artists: libraryData!.artists,
        albums: libraryData!.albums,
      );
      notifyListeners();
    }
  }

  Future<void> toggleTrackDownload(DreamTrack track) async {
    final nextDownloaded = !track.isDownloaded;
    if (currentTrack?.id == track.id) {
      currentTrack = currentTrack!.copyWith(isDownloaded: nextDownloaded);
    }
    queue = queue
        .map((t) => t.id == track.id ? t.copyWith(isDownloaded: nextDownloaded) : t)
        .toList();
    notifyListeners();

    if (isConnected) {
      await api.setTrackDownloaded(track.id, nextDownloaded);
      libraryData = await api.getLibrary(type: libraryFilter, sort: librarySort);
      notifyListeners();
    } else if (libraryData != null) {
      final updatedDl = nextDownloaded
          ? [track.copyWith(isDownloaded: true), ...libraryData!.downloadedTracks.where((t) => t.id != track.id)]
          : libraryData!.downloadedTracks.where((t) => t.id != track.id).toList();
      libraryData = DreamLibraryData(
        likedCount: libraryData!.likedCount,
        downloadedCount: updatedDl.length,
        playlists: libraryData!.playlists,
        likedTracks: libraryData!.likedTracks,
        downloadedTracks: updatedDl,
        artists: libraryData!.artists,
        albums: libraryData!.albums,
      );
      notifyListeners();
    }
  }

  Future<List<DreamTrack>> fetchLikedTracks() async {
    if (isConnected) {
      final items = await api.getLikes();
      libraryData = await api.getLibrary(type: libraryFilter, sort: librarySort);
      notifyListeners();
      return items;
    }
    return libraryData?.likedTracks ?? const [];
  }

  Future<List<DreamTrack>> fetchDownloadedTracks() async {
    if (isConnected) {
      final items = await api.getDownloads();
      libraryData = await api.getLibrary(type: libraryFilter, sort: librarySort);
      notifyListeners();
      return items;
    }
    return libraryData?.downloadedTracks ?? const [];
  }

  Future<List<DreamTrack>> fetchCatalogTracks() async {
    if (isConnected) {
      final res = await api.search('');
      return res.tracks;
    }
    return discoverData?.featuredTracks ?? queue;
  }

  Future<DreamPlaylist?> loadPlaylistDetail(String playlistId) async {
    if (isConnected) {
      return api.getPlaylist(playlistId);
    }
    final found = libraryData?.playlists.where((p) => p.id == playlistId).toList() ?? const [];
    return found.isEmpty ? null : found.first;
  }

  Future<DreamPlaylist?> updatePlaylistDetails(
    String playlistId, {
    String? title,
    String? description,
  }) async {
    if (isConnected) {
      final updated = await api.updatePlaylist(
        playlistId,
        title: title,
        description: description,
      );
      libraryData = await api.getLibrary(type: libraryFilter, sort: librarySort);
      notifyListeners();
      return updated;
    }
    return null;
  }

  Future<DreamPlaylist?> addTrackToPlaylist(String playlistId, DreamTrack track) async {
    if (isConnected) {
      final updated = await api.addTrackToPlaylist(playlistId, track.id);
      libraryData = await api.getLibrary(type: libraryFilter, sort: librarySort);
      notifyListeners();
      return updated;
    }
    return null;
  }

  Future<DreamPlaylist?> removeTrackFromPlaylist(String playlistId, String trackId) async {
    if (isConnected) {
      final updated = await api.removeTrackFromPlaylist(playlistId, trackId);
      libraryData = await api.getLibrary(type: libraryFilter, sort: librarySort);
      notifyListeners();
      return updated;
    }
    return null;
  }

  Future<DreamPlaylist?> downloadPlaylist(String playlistId) async {
    if (isConnected) {
      final updated = await api.downloadPlaylist(playlistId);
      libraryData = await api.getLibrary(type: libraryFilter, sort: librarySort);
      notifyListeners();
      return updated;
    }
    return null;
  }

  Future<void> deletePlaylist(String playlistId) async {
    if (isConnected) {
      await api.deletePlaylist(playlistId);
      libraryData = await api.getLibrary(type: libraryFilter, sort: librarySort);
      user = await api.getProfile();
      notifyListeners();
    }
  }

  Future<void> unfollowArtist(String artistId) async {
    if (isConnected) {
      await api.setArtistFollowed(artistId, false);
      libraryData = await api.getLibrary(type: libraryFilter, sort: librarySort);
      user = await api.getProfile();
      notifyListeners();
    }
  }

  Future<void> updateSearch(String query) async {
    searchQuery = query;
    if (query.trim().isEmpty) {
      searchTracks = const [];
      searchPlaylists = const [];
      notifyListeners();
      return;
    }
    notifyListeners();
    if (!isConnected) return;
    try {
      final res = await api.search(query);
      searchTracks = res.tracks;
      searchPlaylists = res.playlists;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> deleteRecentSearch(String historyId) async {
    recentSearches = recentSearches.where((e) => e.id != historyId).toList();
    notifyListeners();
    if (isConnected) {
      try {
        await api.deleteRecentSearchItem(historyId);
      } catch (_) {}
    }
  }

  Future<void> clearAllRecentSearch() async {
    recentSearches = const [];
    notifyListeners();
    if (isConnected) {
      try {
        await api.clearRecentSearch();
      } catch (_) {}
    }
  }

  Future<DreamTrack?> recognizeMelody({String? hint}) async {
    if (isConnected) {
      try {
        recognizedTrack = await api.recognizeMelody(hint: hint);
        notifyListeners();
        return recognizedTrack;
      } catch (_) {}
    }
    recognizedTrack = currentTrack;
    notifyListeners();
    return recognizedTrack;
  }

  Future<void> setLibraryFilter(String filter) async {
    libraryFilter = filter;
    notifyListeners();
    if (!isConnected) return;
    try {
      libraryData = await api.getLibrary(type: filter, sort: librarySort);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> cycleLibrarySort() async {
    librarySort = switch (librarySort) {
      'recent' => 'alpha',
      'alpha' => 'track_count',
      _ => 'recent',
    };
    notifyListeners();
    if (!isConnected) return;
    try {
      libraryData = await api.getLibrary(type: libraryFilter, sort: librarySort);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> createPlaylist(String title) async {
    if (title.trim().isEmpty) return;
    if (isConnected) {
      await api.createPlaylist(title.trim());
      libraryData = await api.getLibrary(type: libraryFilter, sort: librarySort);
      user = await api.getProfile();
      notifyListeners();
    } else if (libraryData != null) {
      final localPl = DreamPlaylist(
        id: 'pl_local_${DateTime.now().millisecondsSinceEpoch}',
        title: title.trim(),
        description: '',
        curator: 'Của bạn',
        badge: '',
        genreLabel: 'Của bạn',
        trackCount: 0,
        coverUrl: '',
        isDownloaded: false,
      );
      libraryData = DreamLibraryData(
        likedCount: libraryData!.likedCount,
        downloadedCount: libraryData!.downloadedCount,
        playlists: [localPl, ...libraryData!.playlists],
        likedTracks: libraryData!.likedTracks,
        downloadedTracks: libraryData!.downloadedTracks,
      );
      notifyListeners();
    }
  }

  Future<void> updateAudioQuality(String quality) async {
    if (isConnected) {
      user = await api.updateSettings(audioQuality: quality);
    } else if (user != null) {
      user = DreamUser(
        id: user!.id,
        email: user!.email,
        handle: user!.handle,
        displayName: user!.displayName,
        avatarUrl: user!.avatarUrl,
        playlistCount: user!.playlistCount,
        likedTrackCount: user!.likedTrackCount,
        followingCount: user!.followingCount,
        planTier: user!.planTier,
        audioQuality: quality,
        sleepTimerMinutes: user!.sleepTimerMinutes,
      );
    }
    notifyListeners();
  }

  Future<void> updateSleepTimer(int minutes) async {
    if (isConnected) {
      user = await api.updateSettings(sleepTimerMinutes: minutes);
    } else if (user != null) {
      user = DreamUser(
        id: user!.id,
        email: user!.email,
        handle: user!.handle,
        displayName: user!.displayName,
        avatarUrl: user!.avatarUrl,
        playlistCount: user!.playlistCount,
        likedTrackCount: user!.likedTrackCount,
        followingCount: user!.followingCount,
        planTier: user!.planTier,
        audioQuality: user!.audioQuality,
        sleepTimerMinutes: minutes,
      );
    }
    notifyListeners();
  }

  Future<void> updateProfileName(String displayName, String handle) async {
    if (isConnected) {
      user = await api.updateProfile(displayName: displayName, handle: handle);
      notifyListeners();
    }
  }

  Future<void> upgradeToDreamPlus() async {
    if (isConnected) {
      user = await api.upgradeToPlus();
      notifyListeners();
    }
  }

  Future<void> loadSubscriptionPlans() async {
    if (isConnected) {
      try {
        subscriptionPlans = await api.getSubscriptionPlans();
        notifyListeners();
        return;
      } catch (_) {}
    }
    subscriptionPlans = const [
      DreamSubscriptionPlan(
        code: 'dream_plus_monthly',
        name: 'Dream.plus Tháng',
        priceVnd: 59000,
        interval: 'month',
        badge: 'Phổ biến',
        features: ['Không quảng cáo', 'Nhạc Lossless FLAC', 'Tải ngoại tuyến'],
      ),
      DreamSubscriptionPlan(
        code: 'dream_plus_yearly',
        name: 'Dream.plus Năm',
        priceVnd: 590000,
        interval: 'year',
        badge: 'Tiết kiệm 17%',
        features: ['Tiết kiệm 2 tháng', 'Không quảng cáo', 'Nhạc Lossless FLAC'],
      ),
      DreamSubscriptionPlan(
        code: 'dream_plus_student',
        name: 'Dream.plus Sinh viên',
        priceVnd: 29000,
        interval: 'month',
        badge: 'Ưu đãi 50%',
        features: ['Không quảng cáo', 'Nhạc Lossless FLAC'],
      ),
    ];
    notifyListeners();
  }

  Future<void> createQrOrder(String planCode, {String paymentMethod = 'vietqr'}) async {
    isBillingBusy = true;
    notifyListeners();
    try {
      if (isConnected) {
        activeQrOrder = await api.createQrOrder(
          planCode: planCode,
          paymentMethod: paymentMethod,
        );
      } else {
        final plan = subscriptionPlans.firstWhere(
          (p) => p.code == planCode,
          orElse: () => const DreamSubscriptionPlan(
            code: 'dream_plus_monthly',
            name: 'Dream.plus Tháng',
            priceVnd: 59000,
            interval: 'month',
            badge: 'Phổ biến',
            features: [],
          ),
        );
        activeQrOrder = DreamPaymentOrder(
          id: 'ord_offline_demo',
          planCode: plan.code,
          planName: plan.name,
          amountVnd: plan.priceVnd,
          paymentMethod: paymentMethod,
          qrPayload: '00020101021238540010A0000007270124000697042201120888202699990208QRIBFTTA',
          bankName: 'MB Bank',
          accountNumber: '088820269999',
          accountName: 'DREAM MUSIC JSC',
          transferContent: 'DREAMPLUS ORDOFFLINEDEMO',
          status: 'pending',
          expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 15)).toIso8601String(),
        );
      }
    } finally {
      isBillingBusy = false;
      notifyListeners();
    }
  }

  Future<void> refreshQrOrderStatus() async {
    final order = activeQrOrder;
    if (order == null || !isConnected) return;
    activeQrOrder = await api.getQrOrder(order.id);
    if (activeQrOrder!.isPaid) {
      user = await api.getProfile();
      grantedQuality = 'lossless';
    }
    notifyListeners();
  }

  Future<void> confirmQrOrder() async {
    final order = activeQrOrder;
    if (order == null) return;
    isBillingBusy = true;
    notifyListeners();
    try {
      if (isConnected) {
        final res = await api.confirmQrOrder(order.id);
        activeQrOrder = res.order;
        user = res.user;
      } else if (user != null) {
        activeQrOrder = DreamPaymentOrder(
          id: order.id,
          planCode: order.planCode,
          planName: order.planName,
          amountVnd: order.amountVnd,
          paymentMethod: order.paymentMethod,
          qrPayload: order.qrPayload,
          bankName: order.bankName,
          accountNumber: order.accountNumber,
          accountName: order.accountName,
          transferContent: order.transferContent,
          status: 'paid',
          expiresAt: order.expiresAt,
          paidAt: DateTime.now().toUtc().toIso8601String(),
        );
        user = DreamUser(
          id: user!.id,
          email: user!.email,
          handle: user!.handle,
          displayName: user!.displayName,
          avatarUrl: user!.avatarUrl,
          playlistCount: user!.playlistCount,
          likedTrackCount: user!.likedTrackCount,
          followingCount: user!.followingCount,
          planTier: 'plus',
          audioQuality: user!.audioQuality,
          sleepTimerMinutes: user!.sleepTimerMinutes,
        );
      }
      grantedQuality = 'lossless';
    } finally {
      isBillingBusy = false;
      notifyListeners();
    }
  }

  Future<void> cancelQrOrder() async {
    final order = activeQrOrder;
    if (order == null) return;
    if (isConnected && order.isPending) {
      try {
        await api.cancelQrOrder(order.id);
      } catch (_) {}
    }
    activeQrOrder = null;
    notifyListeners();
  }

  void clearActiveQrOrder() {
    activeQrOrder = null;
    notifyListeners();
  }

  Future<void> _loadTrackStreamAndLyrics(DreamTrack track) async {
    if (!isConnected) return;
    try {
      final stream = await api.getTrackStream(
        track.id,
        quality: user?.audioQuality ?? 'auto',
      );
      currentStreamUrl = stream.streamUrl;
      grantedQuality = stream.grantedQuality;
      currentLyrics = await api.getTrackLyrics(track.id);
    } catch (_) {}
  }

  void _ensureTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!isPlaying || currentTrack == null) return;
      final duration = currentTrack!.durationMs;
      if (positionMs + 1000 >= duration) {
        positionMs = 0;
      } else {
        positionMs += 1000;
      }
      notifyListeners();
    });
  }

  void _applyOfflineSeed() {
    user = const DreamUser(
      id: 'usr_minhanh',
      email: 'minhanh@dreammusic.app',
      handle: 'minhanh.mo',
      displayName: 'Minh Anh',
      avatarUrl: '',
      playlistCount: 5,
      likedTrackCount: 128,
      followingCount: 12,
      planTier: 'free',
      audioQuality: 'auto',
      sleepTimerMinutes: 0,
    );
    const defaultTrack = DreamTrack(
      id: 'trk_buoc_qua_mua_co_don',
      title: 'Bước qua mùa cô đơn',
      artistName: 'Vũ.',
      albumTitle: 'Một Vạn Năm',
      durationMs: 278000,
      coverUrl: '',
      genreSlug: 'indie-viet',
      isLiked: true,
      isDownloaded: true,
    );
    currentTrack = defaultTrack;
    queue = const [defaultTrack];
    discoverData = const DreamDiscoverData(
      moods: [
        DreamMood(id: 'for_you', label: 'Dành cho bạn', active: true),
        DreamMood(id: 'relax', label: 'Thư giãn', active: false),
        DreamMood(id: 'focus', label: 'Tập trung', active: false),
        DreamMood(id: 'energy', label: 'Năng lượng', active: false),
      ],
      heroMix: DreamHeroMix(
        id: 'pl_daily_mood_01',
        tag: 'BẢN PHỐI MỖI NGÀY',
        title: 'Bật mood.\nChạm cảm xúc.',
        subtitle: 'Một chút indie, một trời tự do.',
        coverUrl: '',
      ),
      tasteMatches: [
        DreamPlaylist(
          id: 'pl_chieu_lo_dang',
          title: 'Một chiều lơ đãng',
          description: '',
          curator: 'mơ.',
          badge: 'INDIE VIỆT',
          genreLabel: 'Indie Việt',
          trackCount: 24,
          coverUrl: '',
          isDownloaded: true,
        ),
        DreamPlaylist(
          id: 'pl_troi_giua_thanh_pho',
          title: 'Trôi giữa thành phố',
          description: '',
          curator: 'mơ.',
          badge: 'LATE NIGHT',
          genreLabel: 'R&B, Soul',
          trackCount: 32,
          coverUrl: '',
          isDownloaded: true,
        ),
      ],
      featuredTracks: [defaultTrack],
    );
    genres = const [
      DreamGenre(
        slug: 'indie-viet',
        name: 'Indie Việt',
        subtitle: 'TỰ DO & MỘNG MƠ',
        accentColor: '#DDF2A9',
        indexLabel: '01',
      ),
      DreamGenre(
        slug: 'rnb-soul',
        name: 'R&B / Soul',
        subtitle: 'ÊM ÁI & SÂU LẮNG',
        accentColor: '#DCD3F8',
        indexLabel: '02',
      ),
      DreamGenre(
        slug: 'v-pop',
        name: 'V-Pop',
        subtitle: 'GIAI ĐIỆU QUEN THUỘC',
        accentColor: '#FAD7C8',
        indexLabel: '03',
      ),
      DreamGenre(
        slug: 'chill-lofi',
        name: 'Chill / Lo-fi',
        subtitle: 'THẢ LỎNG MỘT CHÚT',
        accentColor: '#D3ECFA',
        indexLabel: '04',
      ),
    ];
    recentSearches = const [
      DreamSearchHistory(
        id: 'sh_1',
        targetType: 'playlist',
        targetId: 'pl_chieu_lo_dang',
        title: 'Một chiều lơ đãng',
        subtitle: 'Playlist • mơ.',
        coverUrl: '',
      ),
      DreamSearchHistory(
        id: 'sh_2',
        targetType: 'playlist',
        targetId: 'pl_troi_giua_thanh_pho',
        title: 'Trôi giữa thành phố',
        subtitle: 'Playlist • mơ.',
        coverUrl: '',
      ),
    ];
    libraryData = DreamLibraryData(
      likedCount: 128,
      downloadedCount: 36,
      playlists: discoverData!.tasteMatches,
      likedTracks: const [defaultTrack],
      downloadedTracks: const [defaultTrack],
    );
  }

  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _ticker?.cancel();
    super.dispose();
  }
}
