import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../models/dream_models.dart';
import '../services/dream_api_client.dart';
import '../services/dream_audio_player.dart';
import '../services/dream_file_downloader.dart';
import '../services/dream_offline_vault.dart';
import '../services/dream_room_socket.dart';
import '../services/dream_session_storage.dart';

enum DreamRepeatMode { off, all, one }

class DreamCustomWallpaper {
  DreamCustomWallpaper({
    required this.id,
    required this.name,
    this.base64Data = '',
    this.mediaUrl = '',
    this.isVideo = false,
    Uint8List? bytes,
  }) : _cachedBytes = bytes;

  final String id;
  final String name;
  final String base64Data;
  final String mediaUrl;
  final bool isVideo;
  Uint8List? _cachedBytes;

  bool get hasLocalBytes =>
      (_cachedBytes != null && _cachedBytes!.isNotEmpty) ||
      base64Data.isNotEmpty;
  bool get hasRemoteUrl => mediaUrl.isNotEmpty;

  Uint8List get bytes => _cachedBytes ??=
      base64Data.isEmpty ? Uint8List(0) : base64Decode(base64Data);

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'base64Data': base64Data,
        'mediaUrl': mediaUrl,
        'isVideo': isVideo,
      };

  static DreamCustomWallpaper? fromJson(Map<String, dynamic> json) {
    final id = json['id']?.toString() ?? '';
    final name = json['name']?.toString() ?? 'Ảnh nền';
    final b64 = json['base64Data']?.toString() ?? '';
    final url = json['mediaUrl']?.toString() ?? '';
    final isVideo = json['isVideo'] == true || json['mediaType'] == 'video';
    if (id.isEmpty || (b64.isEmpty && url.isEmpty)) return null;
    try {
      final decoded = b64.isNotEmpty ? base64Decode(b64) : null;
      return DreamCustomWallpaper(
        id: id,
        name: name,
        base64Data: b64,
        mediaUrl: url,
        isVideo: isVideo,
        bytes: decoded,
      );
    } catch (_) {
      if (url.isNotEmpty) {
        return DreamCustomWallpaper(
          id: id,
          name: name,
          mediaUrl: url,
          isVideo: isVideo,
        );
      }
      return null;
    }
  }
}

class DreamAppController extends ChangeNotifier {
  DreamAppController({
    required this.api,
    DreamAudioPlayer? audioPlayer,
    DreamSessionStorage? sessionStorage,
    DreamOfflineVault? offlineVault,
    this.fileSaver = saveDownloadedAudioFile,
    this.enableRoomWebSocket,
    this.autoLoginDemo = false,
    bool initialDarkMode = false,
  })  : audioPlayer = audioPlayer ?? RealDreamAudioPlayer(),
        sessionStorage = sessionStorage ?? PrefsDreamSessionStorage(),
        offlineVault = offlineVault ??
            (audioPlayer is NoopDreamAudioPlayer
                ? MemoryDreamOfflineVault()
                : DreamOfflineVault.createDefault()),
        isDarkMode = initialDarkMode {
    _bindAudioStreams();
  }

  final DreamApiClient api;
  final DreamAudioPlayer audioPlayer;
  final DreamSessionStorage sessionStorage;
  final DreamOfflineVault offlineVault;
  final Future<String> Function({
    required List<int> bytes,
    required String filename,
    required String mimeType,
  }) fileSaver;
  final bool? enableRoomWebSocket;
  final bool autoLoginDemo;

  @visibleForTesting
  Duration? sleepTimerDurationOverride;

  bool isDarkMode;
  int currentTabIndex = 0;

  // Personalization / Custom Wallpaper state (ATK Obsidian Glass + Live Video)
  static const String presetTipsyGoddessId = 'video_tipsy_goddess';

  String wallpaperId = 'none'; // 'none' | 'obsidian' | 'video_tipsy_goddess' | custom id
  String wallpaperTone = 'obsidian'; // 'obsidian' | 'warm' | 'violet'
  String wallpaperFit = 'cover'; // 'cover' (Fill tràn khung) | 'contain' (Vừa khung) | 'fill' (Ép khít)
  bool wallpaperMotionEnabled = true; // true = Nền động (Video), false = Ảnh tĩnh
  double wallpaperDim = 0.14;
  double wallpaperBlur = 0.0;
  double wallpaperGlass = 0.42;
  bool hideSearchCategories = false;
  List<DreamCustomWallpaper> customWallpapers = const [];

  DreamCustomWallpaper? get activeCustomWallpaper {
    for (final w in customWallpapers) {
      if (w.id == wallpaperId) return w;
    }
    return null;
  }

  bool get isVideoPresetActive => wallpaperId == presetTipsyGoddessId;

  bool get isCurrentWallpaperVideo =>
      isVideoPresetActive || (activeCustomWallpaper?.isVideo ?? false);

  bool get isWallpaperActive =>
      wallpaperId == 'obsidian' ||
      isVideoPresetActive ||
      activeCustomWallpaper != null;
  bool isLoading = false;
  bool isConnected = false;
  bool isUploading = false;
  final Set<String> downloadingTrackIds = <String>{};
  bool isDownloadingTrack(String trackId) => downloadingTrackIds.contains(trackId);
  bool _isLoadingTrack = false;
  bool _isRefreshing = false;
  bool _hasLoadedSecondary = false;
  final List<int> tabRefreshEpochs = [0, 0, 0, 0];
  String? errorMessage;

  String selectedMood = 'for_you';
  String libraryFilter = 'all';
  String librarySort = 'recent';
  bool libraryVinylGrid = true;

  DreamUser? user;
  DreamDiscoverData? discoverData;
  List<DreamGenre> genres = const [];
  List<DreamSearchHistory> recentSearches = const [];
  DreamLibraryData? libraryData;
  List<DreamTrack> myUploadedTracks = const [];
  List<DreamListeningRoom> availableRooms = const [];
  DreamListeningRoom? activeRoom;
  bool isRoomBusy = false;
  bool isSyncingWithRoom = false;
  String? _lastSyncedRoomTrackId;
  bool? _lastSyncedRoomPlaying;
  List<DreamSubscriptionPlan> subscriptionPlans = const [];
  DreamPaymentOrder? activeQrOrder;
  bool isBillingBusy = false;
  DreamPublicConfig publicConfig = const DreamPublicConfig();
  DreamMomoConfig? momoConfig;
  List<DreamPaymentOrder> myPaymentOrders = const [];
  List<DreamPaymentOrder> adminPaymentOrders = const [];
  DreamAdminDashboard? adminDashboard;
  bool isAdminBusy = false;

  // Offline Audio Vault state (Full CRUD + 15-track Free quota)
  List<DreamOfflineEntry> offlineEntries = const [];
  int get offlineTotalBytes =>
      offlineEntries.fold<int>(0, (sum, e) => sum + e.fileSizeBytes);
  bool isTrackStoredOffline(String trackId) =>
      offlineEntries.any((e) => e.trackId == trackId);

  // Real-time WebSocket Room Sync state
  final DreamRoomSocketClient _roomSocket = DreamRoomSocketClient();
  bool isRoomSocketConnected = false;

  String searchQuery = '';
  bool isSearching = false;
  List<DreamTrack> searchTracks = const [];
  List<DreamTrack> chartSearchTracks = const [];
  List<DreamTrack> audiusSearchTracks = const [];
  List<DreamTrack> spotifySearchTracks = const [];
  List<DreamTrack> globalSearchTracks = const [];
  List<DreamPlaylist> searchPlaylists = const [];
  DreamTrack? recognizedTrack;
  final Map<String, DreamTrack> _knownTracksCache = <String, DreamTrack>{};
  Timer? _searchDebounceTimer;
  int _searchRequestSeq = 0;

  /// Folds Vietnamese diacritics & lowercases text for instant accent-insensitive live search.
  static String foldVietnamese(String input) {
    var s = input.toLowerCase();
    const map = <String, String>{
      'à': 'a', 'á': 'a', 'ạ': 'a', 'ả': 'a', 'ã': 'a',
      'â': 'a', 'ầ': 'a', 'ấ': 'a', 'ậ': 'a', 'ẩ': 'a', 'ẫ': 'a',
      'ă': 'a', 'ằ': 'a', 'ắ': 'a', 'ặ': 'a', 'ẳ': 'a', 'ẵ': 'a',
      'è': 'e', 'é': 'e', 'ẹ': 'e', 'ẻ': 'e', 'ẽ': 'e',
      'ê': 'e', 'ề': 'e', 'ế': 'e', 'ệ': 'e', 'ể': 'e', 'ễ': 'e',
      'ì': 'i', 'í': 'i', 'ị': 'i', 'ỉ': 'i', 'ĩ': 'i',
      'ò': 'o', 'ó': 'o', 'ọ': 'o', 'ỏ': 'o', 'õ': 'o',
      'ô': 'o', 'ồ': 'o', 'ố': 'o', 'ộ': 'o', 'ổ': 'o', 'ỗ': 'o',
      'ơ': 'o', 'ờ': 'o', 'ớ': 'o', 'ợ': 'o', 'ở': 'o', 'ỡ': 'o',
      'ù': 'u', 'ú': 'u', 'ụ': 'u', 'ủ': 'u', 'ũ': 'u',
      'ư': 'u', 'ừ': 'u', 'ứ': 'u', 'ự': 'u', 'ử': 'u', 'ữ': 'u',
      'ỳ': 'y', 'ý': 'y', 'ỵ': 'y', 'ỷ': 'y', 'ỹ': 'y',
      'đ': 'd',
    };
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final ch = s[i];
      buf.write(map[ch] ?? ch);
    }
    return buf.toString();
  }

  // Deezer + iTunes V-Pop / US-UK / K-Pop catalog (0 key, 0 premium, synced to DB)
  bool isChartsLoading = false;
  String selectedChartGenre = 'v-pop';
  List<DreamTrack> chartTracks = const [];

  // Audius Open API full-length tracks catalog (100% free full tracks, synced to DB)
  bool isAudiusLoading = false;
  String selectedAudiusGenre = 'all';
  List<DreamTrack> audiusTracks = const [];

  // Spotify Web API catalog state (configured strictly in backend source code / .env)
  bool isSpotifyConfigured = false;
  bool isSpotifyLoading = false;
  String spotifyMarket = 'VN';
  String selectedSpotifyGenre = 'v-pop';
  List<DreamTrack> spotifyTracks = const [];

  // Global Jamendo CC catalog state
  bool isJamendoConfigured = false;
  bool isGlobalLoading = false;
  String? jamendoMessage;
  String selectedGlobalTag = 'all';
  List<DreamTrack> globalTracks = const [];
  List<DreamTrack> _localRecentTracks = [];

  List<DreamTrack> get recentlyPlayedTracks {
    final seen = <String>{};
    final out = <DreamTrack>[];
    for (final t in [..._localRecentTracks, ...(discoverData?.recentlyPlayed ?? const <DreamTrack>[])]) {
      if (seen.add(t.id)) {
        out.add(t);
        if (out.length >= 12) break;
      }
    }
    return out;
  }

  List<DreamTrack> get recommendedForUserTracks {
    final seen = <String>{};
    final out = <DreamTrack>[];
    for (final t in discoverData?.recommendedTracks ?? const <DreamTrack>[]) {
      if (seen.add(t.id)) out.add(t);
    }
    if (out.length < 6 && globalTracks.isNotEmpty) {
      for (final t in globalTracks) {
        if (seen.add(t.id)) {
          out.add(t);
          if (out.length >= 10) break;
        }
      }
    }
    return out;
  }

  List<DreamTrack> get topDownloadedUserTracks {
    final serverTop = discoverData?.topDownloadedTracks ?? const <DreamTrack>[];
    if (serverTop.isNotEmpty) return serverTop;
    return libraryData?.downloadedTracks ?? const <DreamTrack>[];
  }

  List<DreamTrack> get trendingCommunityTracks {
    final serverTrending =
        discoverData?.trendingPublicTracks ?? const <DreamTrack>[];
    if (serverTrending.isNotEmpty) return serverTrending;
    return discoverData?.recommendedTracks
            .where((t) => t.visibility == 'public')
            .toList() ??
        const <DreamTrack>[];
  }

  List<DreamTrack> get heroCollageTracks {
    final seen = <String>{};
    final out = <DreamTrack>[];
    final sources = [
      ...recentlyPlayedTracks,
      ...recommendedForUserTracks,
      ...trendingCommunityTracks,
      ...(discoverData?.featuredTracks ?? const <DreamTrack>[]),
      ...globalTracks,
    ];
    for (final t in sources) {
      if (seen.add(t.id)) {
        out.add(t);
        if (out.length >= 12) break;
      }
    }
    return out;
  }

  // Real Audio Player state
  DreamTrack? currentTrack;
  List<DreamTrack> queue = const [];
  List<DreamTrack> _originalQueue = const [];
  bool isShuffleEnabled = false;
  DreamRepeatMode repeatMode = DreamRepeatMode.off;
  bool isPlaying = false;
  final ValueNotifier<int> positionMsNotifier = ValueNotifier<int>(0);
  int get positionMs => positionMsNotifier.value;
  set positionMs(int value) => positionMsNotifier.value = value;
  int? realDurationMs;
  String? currentStreamUrl;
  String grantedQuality = 'high';
  List<DreamLyricLine> currentLyrics = const [];
  bool isLyricsLoading = false;
  String currentLyricsSource = 'none';
  int lyricOffsetMs = 0;

  final Map<String, DreamDiscoverData> _discoverMoodCache = {};
  DateTime? _lastRefreshAt;
  static const Duration _refreshCooldown = Duration(seconds: 15);
  String? _preloadedTrackId;
  ({String streamUrl, String downloadUrl, String grantedQuality})? _preloadedStream;
  bool _preloadingNext = false;

  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration?>? _durSub;
  StreamSubscription<bool>? _playingSub;
  StreamSubscription<void>? _completedSub;
  Timer? _roomPollTimer;
  Timer? _sleepTimer;
  Timer? _wallpaperSettingsSyncTimer;
  DateTime? sleepTimerEndsAt;
  DateTime? _trackPlayStartedAt;
  bool _playMilestoneRecorded = false;
  int _playRequestSeq = 0;
  bool _isDisposed = false;

  bool get isAuthenticated => user != null;

  void _bindAudioStreams() {
    _posSub = audioPlayer.positionStream.listen((pos) {
      if (_isDisposed) return;
      final ms = pos.inMilliseconds;
      // Throttle slider/lyrics ticks to ~4Hz to avoid redundant 60fps widget rebuilds
      if (ms == 0 || (ms - positionMsNotifier.value).abs() >= 250) {
        positionMsNotifier.value = ms;
      }
      final track = currentTrack;
      if (!_playMilestoneRecorded &&
          track != null &&
          isConnected &&
          track.externalStreamUrl.isEmpty) {
        final durationMs = realDurationMs ?? track.durationMs;
        final threshold = durationMs > 0 ? (durationMs * 0.5).round().clamp(5000, 15000) : 15000;
        if (ms >= threshold) {
          _playMilestoneRecorded = true;
          unawaited(
            api
                .recordPlayEvent(track.id, playedMs: ms, source: 'discover')
                .then((_) {}, onError: (_) {}),
          );
        }
      }
      if (track != null && isConnected) {
        final durationMs = realDurationMs ?? track.durationMs;
        if (durationMs > 0 && ms >= (durationMs * 0.8).round()) {
          _maybePreloadNextTrack();
        }
      }
    });
    _durSub = audioPlayer.durationStream.listen((dur) {
      if (_isDisposed || dur == null) return;
      realDurationMs = dur.inMilliseconds;
      if (currentTrack != null && dur.inMilliseconds > 0) {
        currentTrack = currentTrack!.copyWith(durationMs: dur.inMilliseconds);
      }
      notifyListeners();
    });
    _playingSub = audioPlayer.playingStream.listen((playing) {
      if (_isDisposed || _isLoadingTrack) return;
      if (isPlaying != playing) {
        isPlaying = playing;
        notifyListeners();
      }
    });
    _completedSub = audioPlayer.completedStream.listen((_) {
      if (_isDisposed) return;
      unawaited(_handleTrackCompleted());
    });
  }

  void _maybePreloadNextTrack() {
    if (_preloadingNext || queue.length < 2 || currentTrack == null || !isConnected) {
      return;
    }
    if (repeatMode == DreamRepeatMode.one) return;
    final idx = queue.indexWhere((t) => t.id == currentTrack!.id);
    if (idx == -1) return;
    final nextIdx = idx + 1;
    if (nextIdx >= queue.length && repeatMode != DreamRepeatMode.all) return;
    final nextTrack = queue[nextIdx % queue.length];
    if (nextTrack.externalStreamUrl.isNotEmpty || _preloadedTrackId == nextTrack.id) {
      return;
    }
    _preloadingNext = true;
    unawaited(
      api
          .getTrackStream(nextTrack.id, quality: user?.audioQuality ?? 'auto')
          .then((info) {
        if (!_isDisposed) {
          _preloadedTrackId = nextTrack.id;
          _preloadedStream = info;
        }
      }).catchError((_) {}).whenComplete(() {
        _preloadingNext = false;
      }),
    );
  }

  Future<void> setDarkMode(bool dark) async {
    if (isDarkMode == dark) return;
    isDarkMode = dark;
    notifyListeners();
    await sessionStorage.saveDarkMode(dark);
  }

  Future<void> toggleDarkMode() => setDarkMode(!isDarkMode);

  String? get _activeWallpaperOwnerKey {
    final uid = user?.id.trim() ?? '';
    return uid.isEmpty ? null : uid;
  }

  void _clearInMemoryWallpaperState() {
    _wallpaperSettingsSyncTimer?.cancel();
    wallpaperId = 'none';
    wallpaperTone = 'obsidian';
    wallpaperFit = 'cover';
    wallpaperMotionEnabled = true;
    wallpaperDim = 0.14;
    wallpaperBlur = 0.0;
    wallpaperGlass = 0.42;
    hideSearchCategories = false;
    customWallpapers = const [];
  }

  Future<void> _persistWallpaperConfig() async {
    try {
      final persistableWallpapers = customWallpapers
          .where((w) => !w.isVideo || w.hasRemoteUrl)
          .map((w) => w.toJson())
          .toList();
      final persistedId =
          ((activeCustomWallpaper?.isVideo ?? false) &&
                  !(activeCustomWallpaper?.hasRemoteUrl ?? false))
              ? presetTipsyGoddessId
              : wallpaperId;
      final payload = jsonEncode({
        'wallpaperId': persistedId,
        'wallpaperTone': wallpaperTone,
        'wallpaperFit': wallpaperFit,
        'wallpaperMotionEnabled': wallpaperMotionEnabled,
        'wallpaperDim': wallpaperDim,
        'wallpaperBlur': wallpaperBlur,
        'wallpaperGlass': wallpaperGlass,
        'hideSearchCategories': hideSearchCategories,
        'customWallpapers': persistableWallpapers,
      });
      await sessionStorage.saveWallpaperConfigJson(
        payload,
        userId: _activeWallpaperOwnerKey,
      );
    } catch (_) {
      // Ignore storage quota errors gracefully
    }
  }

  void _applyServerWallpaperPayload(Map<String, dynamic> data) {
    final rawItems = data['items'];
    if (rawItems is List) {
      final remoteList = <DreamCustomWallpaper>[];
      for (final raw in rawItems) {
        if (raw is Map<String, dynamic>) {
          final rawUrl = raw['mediaUrl']?.toString() ?? '';
          final resolvedUrl = rawUrl.isNotEmpty ? api.resolveMediaUrl(rawUrl) : '';
          final parsed = DreamCustomWallpaper.fromJson({
            ...raw,
            'mediaUrl': resolvedUrl,
          });
          if (parsed != null) remoteList.add(parsed);
        }
      }
      customWallpapers = remoteList;
    }
    final s = data['settings'];
    if (s is Map<String, dynamic>) {
      final nextId = s['activeWallpaperId']?.toString() ?? 'none';
      if (nextId == 'none' ||
          nextId == 'obsidian' ||
          nextId == presetTipsyGoddessId ||
          customWallpapers.any((w) => w.id == nextId)) {
        wallpaperId = nextId;
      } else {
        wallpaperId = 'none';
      }
      final tone = s['tone']?.toString();
      if (tone == 'obsidian' || tone == 'warm' || tone == 'violet') {
        wallpaperTone = tone!;
      }
      final fit = s['fitMode']?.toString();
      if (fit == 'cover' || fit == 'contain' || fit == 'fill') {
        wallpaperFit = fit!;
      }
      if (s['motionEnabled'] is bool) {
        wallpaperMotionEnabled = s['motionEnabled'] as bool;
      }
      final dim = (s['dimOpacity'] as num?)?.toDouble();
      if (dim != null) wallpaperDim = dim.clamp(0.0, 0.75);
      final blur = (s['blurSigma'] as num?)?.toDouble();
      if (blur != null) wallpaperBlur = blur.clamp(0.0, 16.0);
      final glass = (s['glassOpacity'] as num?)?.toDouble();
      if (glass != null) wallpaperGlass = glass.clamp(0.10, 0.85);
    }
  }

  /// Syncs multi-device wallpapers & personalization settings from PostgreSQL server.
  Future<void> syncWallpapersFromServer() async {
    if (!isConnected || user == null || _isDisposed) return;
    final expectedOwner = _activeWallpaperOwnerKey;
    try {
      final data = await api.getWallpapers();
      if (_isDisposed || _activeWallpaperOwnerKey != expectedOwner) return;
      _applyServerWallpaperPayload(data);
      notifyListeners();
      await _persistWallpaperConfig();
    } catch (_) {
      // Keep local cached wallpaper seamlessly if offline or older server
    }
  }

  void _scheduleWallpaperSettingsSync() {
    if (!isConnected || user == null || _isDisposed) return;
    final expectedOwner = _activeWallpaperOwnerKey;
    _wallpaperSettingsSyncTimer?.cancel();
    _wallpaperSettingsSyncTimer = Timer(const Duration(milliseconds: 220), () {
      if (!isConnected ||
          user == null ||
          _isDisposed ||
          _activeWallpaperOwnerKey != expectedOwner) {
        return;
      }
      unawaited(
        api
            .updateWallpaperSettings(
              activeWallpaperId: wallpaperId,
              tone: wallpaperTone,
              fitMode: wallpaperFit,
              motionEnabled: wallpaperMotionEnabled,
              dimOpacity: wallpaperDim,
              blurSigma: wallpaperBlur,
              glassOpacity: wallpaperGlass,
            )
            .then((_) {}, onError: (_) {}),
      );
    });
  }

  Future<void> _restoreWallpaperConfig({String? userId}) async {
    _clearInMemoryWallpaperState();
    final raw = await sessionStorage.readWallpaperConfigJson(
      userId: userId ?? _activeWallpaperOwnerKey,
    );
    if (raw == null || raw.trim().isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      final list = <DreamCustomWallpaper>[];
      final rawItems = decoded['customWallpapers'];
      if (rawItems is List) {
        for (final item in rawItems) {
          if (item is Map<String, dynamic>) {
            final parsed = DreamCustomWallpaper.fromJson(item);
            if (parsed != null) list.add(parsed);
          }
        }
      }
      customWallpapers = list;
      final savedId = decoded['wallpaperId']?.toString() ?? 'none';
      if (savedId == 'none' ||
          savedId == 'obsidian' ||
          savedId == presetTipsyGoddessId ||
          list.any((w) => w.id == savedId)) {
        wallpaperId = savedId;
      } else {
        wallpaperId = 'none';
      }
      final savedTone = decoded['wallpaperTone']?.toString() ?? 'obsidian';
      if (savedTone == 'obsidian' ||
          savedTone == 'warm' ||
          savedTone == 'violet') {
        wallpaperTone = savedTone;
      }
      final savedFit = decoded['wallpaperFit']?.toString() ?? 'cover';
      if (savedFit == 'contain' || savedFit == 'cover' || savedFit == 'fill') {
        wallpaperFit = savedFit;
      }
      if (decoded['wallpaperMotionEnabled'] is bool) {
        wallpaperMotionEnabled = decoded['wallpaperMotionEnabled'] as bool;
      }
      final dim = (decoded['wallpaperDim'] as num?)?.toDouble();
      if (dim != null) wallpaperDim = dim.clamp(0.0, 0.75);
      final blur = (decoded['wallpaperBlur'] as num?)?.toDouble();
      if (blur != null) wallpaperBlur = blur.clamp(0.0, 16.0);
      final glass = (decoded['wallpaperGlass'] as num?)?.toDouble();
      if (glass != null) wallpaperGlass = glass.clamp(0.10, 0.85);
      if (decoded['hideSearchCategories'] is bool) {
        hideSearchCategories = decoded['hideSearchCategories'] as bool;
      }
    } catch (_) {}
  }

  static int _localWallpaperSeq = 0;

  /// Adds an uploaded photo (syncs to PostgreSQL server when signed in, or saves locally).
  Future<String?> addCustomWallpaper({
    required String name,
    required Uint8List bytes,
  }) async {
    if (bytes.isEmpty) return 'Ảnh trống hoặc không đọc được.';
    final maxBytes = isConnected ? 8 * 1024 * 1024 : 3 * 1024 * 1024;
    if (bytes.length > maxBytes) {
      final mb = (maxBytes / (1024 * 1024)).round();
      return 'Ảnh vượt quá $mb MB. Vui lòng chọn ảnh nhẹ hơn để hiển thị mượt.';
    }
    final cleanName = name.replaceAll(RegExp(r'\.[^.]+$'), '').trim();
    if (isConnected && user != null) {
      try {
        final data = await api.uploadWallpaper(
          bytes: bytes,
          filename: name.contains('.') ? name : '$cleanName.jpg',
          name: cleanName.isEmpty ? 'Ảnh nền của tôi' : cleanName,
        );
        _applyServerWallpaperPayload(data);
        notifyListeners();
        await _persistWallpaperConfig();
        return null;
      } on DreamApiException catch (e) {
        return e.message;
      } catch (_) {
        // Fallback to local storage if server unreachable
      }
    }
    final id = 'wp_${DateTime.now().millisecondsSinceEpoch}_${++_localWallpaperSeq}';
    final wp = DreamCustomWallpaper(
      id: id,
      name: cleanName.isEmpty ? 'Ảnh nền của tôi' : cleanName,
      base64Data: base64Encode(bytes),
      isVideo: false,
      bytes: bytes,
    );
    customWallpapers = [wp, ...customWallpapers].take(5).toList();
    wallpaperId = id;
    notifyListeners();
    await _persistWallpaperConfig();
    return null;
  }

  /// Adds an uploaded MP4/WebM video (syncs to PostgreSQL server when signed in).
  Future<String?> addCustomVideoWallpaper({
    required String name,
    required Uint8List bytes,
  }) async {
    if (bytes.isEmpty) return 'Video trống hoặc không đọc được.';
    if (bytes.length > 45 * 1024 * 1024) {
      return 'Video vượt quá 45 MB. Vui lòng chọn video nhẹ hơn để phát mượt.';
    }
    final cleanName = name.replaceAll(RegExp(r'\.[^.]+$'), '').trim();
    if (isConnected && user != null) {
      try {
        final data = await api.uploadWallpaper(
          bytes: bytes,
          filename: name.contains('.') ? name : '$cleanName.mp4',
          name: cleanName.isEmpty ? 'Video nền của tôi' : cleanName,
        );
        _applyServerWallpaperPayload(data);
        wallpaperMotionEnabled = true;
        notifyListeners();
        await _persistWallpaperConfig();
        return null;
      } on DreamApiException catch (e) {
        return e.message;
      } catch (_) {
        // Fallback to local in-session video if server unreachable
      }
    }
    final id = 'wpv_${DateTime.now().millisecondsSinceEpoch}_${++_localWallpaperSeq}';
    final wp = DreamCustomWallpaper(
      id: id,
      name: cleanName.isEmpty ? 'Video nền của tôi' : cleanName,
      base64Data: '',
      isVideo: true,
      bytes: bytes,
    );
    customWallpapers = [wp, ...customWallpapers].take(5).toList();
    wallpaperId = id;
    wallpaperMotionEnabled = true;
    notifyListeners();
    await _persistWallpaperConfig();
    return null;
  }

  Future<void> selectWallpaper(String id) async {
    if (wallpaperId == id) return;
    wallpaperId = id;
    if (id == presetTipsyGoddessId || (activeCustomWallpaper?.isVideo ?? false)) {
      wallpaperMotionEnabled = true;
    }
    notifyListeners();
    await _persistWallpaperConfig();
    _scheduleWallpaperSettingsSync();
  }

  Future<void> removeCustomWallpaper(String id) async {
    final target = customWallpapers.where((w) => w.id == id).firstOrNull;
    if (isConnected && user != null && (target?.hasRemoteUrl ?? false)) {
      try {
        final data = await api.deleteWallpaper(id);
        _applyServerWallpaperPayload(data);
        notifyListeners();
        await _persistWallpaperConfig();
        return;
      } catch (_) {}
    }
    customWallpapers = customWallpapers.where((w) => w.id != id).toList();
    if (wallpaperId == id) {
      wallpaperId = customWallpapers.isNotEmpty ? customWallpapers.first.id : 'none';
    }
    notifyListeners();
    await _persistWallpaperConfig();
    _scheduleWallpaperSettingsSync();
  }

  Future<void> renameCustomWallpaper(String id, String nextName) async {
    final trimmed = nextName.trim();
    if (trimmed.isEmpty) return;
    final target = customWallpapers.where((w) => w.id == id).firstOrNull;
    if (isConnected && user != null && (target?.hasRemoteUrl ?? false)) {
      try {
        await api.renameWallpaper(id, trimmed);
      } catch (_) {}
    }
    var changed = false;
    customWallpapers = customWallpapers.map((w) {
      if (w.id != id) return w;
      changed = true;
      return DreamCustomWallpaper(
        id: w.id,
        name: trimmed,
        base64Data: w.base64Data,
        mediaUrl: w.mediaUrl,
        isVideo: w.isVideo,
        bytes: w.hasLocalBytes ? w.bytes : null,
      );
    }).toList();
    if (!changed) return;
    notifyListeners();
    await _persistWallpaperConfig();
  }

  Future<void> clearAllCustomWallpapers() async {
    if (isConnected && user != null) {
      try {
        final data = await api.clearWallpapers();
        _applyServerWallpaperPayload(data);
        notifyListeners();
        await _persistWallpaperConfig();
        return;
      } catch (_) {}
    }
    final wasCustom = activeCustomWallpaper != null;
    customWallpapers = const [];
    if (wasCustom) {
      wallpaperId = 'none';
    }
    notifyListeners();
    await _persistWallpaperConfig();
    _scheduleWallpaperSettingsSync();
  }

  Future<void> setWallpaperTone(String tone) async {
    if (wallpaperTone == tone) return;
    wallpaperTone = tone;
    notifyListeners();
    await _persistWallpaperConfig();
    _scheduleWallpaperSettingsSync();
  }

  Future<void> setWallpaperFit(String fit) async {
    if (wallpaperFit == fit) return;
    wallpaperFit = fit;
    notifyListeners();
    await _persistWallpaperConfig();
    _scheduleWallpaperSettingsSync();
  }

  Future<void> setWallpaperDim(double value) async {
    final next = value.clamp(0.0, 0.75);
    if ((wallpaperDim - next).abs() < 0.001) return;
    wallpaperDim = next;
    notifyListeners();
    await _persistWallpaperConfig();
    _scheduleWallpaperSettingsSync();
  }

  Future<void> setWallpaperBlur(double value) async {
    final next = value.clamp(0.0, 16.0);
    if ((wallpaperBlur - next).abs() < 0.05) return;
    wallpaperBlur = next;
    notifyListeners();
    await _persistWallpaperConfig();
    _scheduleWallpaperSettingsSync();
  }

  Future<void> setWallpaperGlass(double value) async {
    final next = value.clamp(0.10, 0.85);
    if ((wallpaperGlass - next).abs() < 0.005) return;
    wallpaperGlass = next;
    notifyListeners();
    await _persistWallpaperConfig();
    _scheduleWallpaperSettingsSync();
  }

  Future<void> setHideSearchCategories(bool hide) async {
    if (hideSearchCategories == hide) return;
    hideSearchCategories = hide;
    notifyListeners();
    await _persistWallpaperConfig();
  }

  Future<void> toggleHideSearchCategories() =>
      setHideSearchCategories(!hideSearchCategories);

  Future<void> setWallpaperMotionEnabled(bool enabled) async {
    if (wallpaperMotionEnabled == enabled) return;
    wallpaperMotionEnabled = enabled;
    notifyListeners();
    await _persistWallpaperConfig();
    _scheduleWallpaperSettingsSync();
  }

  Future<void> resetWallpaperToDefault() async {
    wallpaperId = 'none';
    wallpaperTone = 'obsidian';
    wallpaperFit = 'cover';
    wallpaperMotionEnabled = true;
    wallpaperDim = 0.14;
    wallpaperBlur = 0.0;
    wallpaperGlass = 0.42;
    notifyListeners();
    await _persistWallpaperConfig();
    _scheduleWallpaperSettingsSync();
  }

  Future<void> setServerBaseUrl(String nextUrl) async {
    api.setBaseUrl(nextUrl);
    notifyListeners();
    await sessionStorage.saveBaseUrl(api.baseUrl);
  }

  Future<void> initialize() async {
    final savedDark = await sessionStorage.readDarkMode();
    if (savedDark != null && savedDark != isDarkMode) {
      isDarkMode = savedDark;
    }
    final savedShuffle = await sessionStorage.readShuffleEnabled();
    if (savedShuffle != null) {
      isShuffleEnabled = savedShuffle;
    }
    final savedRepeat = await sessionStorage.readRepeatMode();
    if (savedRepeat != null) {
      repeatMode = switch (savedRepeat) {
        'all' => DreamRepeatMode.all,
        'one' => DreamRepeatMode.one,
        _ => DreamRepeatMode.off,
      };
    }
    if (!isAuthenticated) {
      await _restoreWallpaperConfig(userId: null);
    }
    if (!_isDisposed) notifyListeners();

    final savedUrl = await sessionStorage.readBaseUrl();
    if (savedUrl != null && savedUrl.trim().isNotEmpty) {
      api.setBaseUrl(savedUrl);
    }

    final tokens = await sessionStorage.readTokens();
    final hasStoredToken =
        tokens.accessToken != null && tokens.accessToken!.isNotEmpty;
    if (hasStoredToken) {
      api.accessToken = tokens.accessToken;
      api.refreshToken = tokens.refreshToken;
      isLoading = true;
      if (!_isDisposed) notifyListeners();
      try {
        DreamUser restored;
        try {
          restored = await api.getProfile();
        } on DreamApiException catch (e) {
          if (e.statusCode == 401 &&
              api.refreshToken != null &&
              api.refreshToken!.isNotEmpty) {
            restored = await api.refreshSession();
            await sessionStorage.saveTokens(
              accessToken: api.accessToken,
              refreshToken: api.refreshToken,
            );
          } else {
            rethrow;
          }
        }
        user = restored;
        isConnected = true;
        await _loadAuthenticatedWorkspace();
        if (restored.sleepTimerMinutes > 0) {
          _startOrCancelSleepTimer(restored.sleepTimerMinutes);
        }
        return;
      } on DreamApiException catch (e) {
        if (e.statusCode == 401 || e.statusCode == 404) {
          api.accessToken = null;
          api.refreshToken = null;
          await sessionStorage.clearTokens();
        }
      } catch (_) {
        // Network unreachable: stay on AuthScreen without wiping valid tokens.
      } finally {
        isLoading = false;
        if (!_isDisposed) notifyListeners();
      }
    }

    if (!autoLoginDemo) {
      return;
    }
    await loginWithEmail('minhanh@dreammusic.app', 'dream2026');
  }

  Future<void> loginWithEmail(String email, String password) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      user = await api.login(email: email, password: password);
      isConnected = true;
      await sessionStorage.saveBaseUrl(api.baseUrl);
      await sessionStorage.saveTokens(
        accessToken: api.accessToken,
        refreshToken: api.refreshToken,
      );
      await _loadAuthenticatedWorkspace();
      if (user != null && user!.sleepTimerMinutes > 0) {
        _startOrCancelSleepTimer(user!.sleepTimerMinutes);
      }
    } catch (e) {
      isConnected = false;
      errorMessage = e is DreamApiException ? e.message : e.toString();
      rethrow;
    } finally {
      isLoading = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<void> registerAccount({
    required String email,
    required String password,
    required String displayName,
    required String handle,
  }) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      user = await api.register(
        email: email,
        password: password,
        displayName: displayName,
        handle: handle,
      );
      isConnected = true;
      await sessionStorage.saveBaseUrl(api.baseUrl);
      await sessionStorage.saveTokens(
        accessToken: api.accessToken,
        refreshToken: api.refreshToken,
      );
      await _loadAuthenticatedWorkspace();
    } catch (e) {
      isConnected = false;
      errorMessage = e is DreamApiException ? e.message : e.toString();
      rethrow;
    } finally {
      isLoading = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<void> _resetLocalUserSession() async {
    _roomPollTimer?.cancel();
    _roomPollTimer = null;
    _cancelSleepTimerCountdown();
    _hasLoadedSecondary = false;
    await sessionStorage.clearTokens();
    await audioPlayer.stop();
    user = null;
    currentTrack = null;
    currentStreamUrl = null;
    currentLyrics = const [];
    realDurationMs = null;
    recognizedTrack = null;
    queue = const [];
    isPlaying = false;
    positionMs = 0;
    discoverData = null;
    libraryData = null;
    myUploadedTracks = const [];
    availableRooms = const [];
    activeRoom = null;
    isSyncingWithRoom = false;
    _lastSyncedRoomTrackId = null;
    _lastSyncedRoomPlaying = null;
    recentSearches = const [];
    searchTracks = const [];
    globalSearchTracks = const [];
    searchPlaylists = const [];
    globalTracks = const [];
    _localRecentTracks = [];
    _discoverMoodCache.clear();
    _lastRefreshAt = null;
    _originalQueue = const [];
    _preloadedTrackId = null;
    _preloadedStream = null;
    isJamendoConfigured = false;
    jamendoMessage = null;
    activeQrOrder = null;
    currentTabIndex = 0;
    _clearInMemoryWallpaperState();
    notifyListeners();
  }

  Future<void> logout() async {
    if (isConnected) {
      await api.logout();
    }
    await _resetLocalUserSession();
  }

  Future<void> _loadAuthenticatedWorkspace() async {
    await _restoreWallpaperConfig(userId: user?.id);
    unawaited(loadPublicConfig());
    final results = await Future.wait([
      api.getDiscover(mood: selectedMood),
      api.getGenres(),
      api.getRecentSearch(),
      api.getLibrary(type: libraryFilter, sort: librarySort),
      api.getMyUploadedTracks(),
      syncWallpapersFromServer(),
    ]);
    discoverData = results[0] as DreamDiscoverData;
    _discoverMoodCache[selectedMood] = discoverData!;
    _lastRefreshAt = DateTime.now();
    genres = results[1] as List<DreamGenre>;
    recentSearches = results[2] as List<DreamSearchHistory>;
    libraryData = results[3] as DreamLibraryData;
    myUploadedTracks = results[4] as List<DreamTrack>;

    final tracks = discoverData?.featuredTracks ?? const [];
    if (tracks.isNotEmpty) {
      if (queue.isEmpty) {
        queue = List<DreamTrack>.from(tracks);
        _originalQueue = List<DreamTrack>.from(tracks);
      }
      if (currentTrack == null) {
        currentTrack = tracks.first;
      } else {
        final updatedCurrent = tracks.where((t) => t.id == currentTrack!.id);
        if (updatedCurrent.isNotEmpty) {
          currentTrack = updatedCurrent.first;
        }
      }
    }

    if (!_hasLoadedSecondary) {
      _hasLoadedSecondary = true;
      unawaited(_loadSecondaryWorkspace());
    }
  }

  Future<void> _loadSecondaryWorkspace() async {
    if (!isConnected || user == null || _isDisposed) return;
    try {
      availableRooms = await api.listRooms();
    } catch (_) {
      availableRooms = const [];
    }
    await Future.wait([
      () async {
        try {
          chartTracks = await api.getChartsCatalog(genre: selectedChartGenre);
        } catch (_) {}
      }(),
      () async {
        try {
          audiusTracks = await api.getAudiusCatalog(genre: selectedAudiusGenre);
        } catch (_) {}
      }(),
      () async {
        try {
          final sp = await api.getSpotifyCatalog(genre: selectedSpotifyGenre);
          isSpotifyConfigured = sp.configured;
          spotifyMarket = sp.market;
          spotifyTracks = sp.items;
        } catch (_) {}
      }(),
      () async {
        try {
          final global = await api.getGlobalCatalog(tag: selectedGlobalTag);
          isJamendoConfigured = global.configured;
          globalTracks = global.items;
          jamendoMessage = global.message;
        } catch (_) {}
      }(),
    ]);
    if (!_isDisposed) notifyListeners();
  }

  Future<void> refreshAll({bool force = false}) async {
    if (!isConnected || user == null || _isDisposed || _isRefreshing) return;
    if (!force &&
        _lastRefreshAt != null &&
        DateTime.now().difference(_lastRefreshAt!) < _refreshCooldown) {
      return;
    }
    _isRefreshing = true;
    try {
      await _loadAuthenticatedWorkspace();
      if (_isDisposed || user == null) return;
      if (discoverData != null) {
        _discoverMoodCache[selectedMood] = discoverData!;
      }
      _lastRefreshAt = DateTime.now();
      user = await api.getProfile();
      if (searchQuery.trim().isNotEmpty) {
        final searchRes = await api.search(searchQuery);
        searchTracks = searchRes.tracks;
        searchPlaylists = searchRes.playlists;
        if (isJamendoConfigured) {
          final globalRes = await api.getGlobalCatalog(query: searchQuery);
          globalSearchTracks = globalRes.items;
        }
      }
      if (activeRoom != null) {
        final latest = await api.getRoom(activeRoom!.id);
        await _applySyncedRoomState(latest, forceSync: false);
      }
      if (!_isDisposed) notifyListeners();
    } catch (_) {
      // Ignore transient network errors during background page-switch refresh
    } finally {
      _isRefreshing = false;
    }
  }

  void setTab(int index) {
    final safeIndex = index.clamp(0, 3);
    final prevIndex = currentTabIndex;
    currentTabIndex = safeIndex;
    if (safeIndex != prevIndex) {
      if (prevIndex == 1 || safeIndex == 1) {
        searchQuery = '';
        searchTracks = const [];
        globalSearchTracks = const [];
        searchPlaylists = const [];
      }
    }
    notifyListeners();
    if (isConnected && user != null && !_isDisposed) {
      Future.microtask(() => refreshAll(force: false));
    }
  }

  Future<void> selectMood(String moodId) async {
    selectedMood = moodId;
    final cached = _discoverMoodCache[moodId];
    if (cached != null) {
      discoverData = cached;
    }
    notifyListeners();
    if (!isConnected) return;
    try {
      final fresh = await api.getDiscover(mood: moodId);
      _discoverMoodCache[moodId] = fresh;
      if (selectedMood == moodId && !_isDisposed) {
        discoverData = fresh;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> playTrack(
    DreamTrack track, {
    List<DreamTrack>? newQueue,
    bool fromRoomSync = false,
  }) async {
    final seq = ++_playRequestSeq;
    if (!fromRoomSync) {
      isSyncingWithRoom = false;
    }
    currentTrack = track;
    _playMilestoneRecorded = false;
    _trackPlayStartedAt = DateTime.now();
    _localRecentTracks = [
      track,
      ..._localRecentTracks.where((t) => t.id != track.id),
    ].take(12).toList();
    if (newQueue != null && newQueue.isNotEmpty) {
      _originalQueue = List<DreamTrack>.from(newQueue);
      if (isShuffleEnabled && newQueue.length > 1) {
        final rest = newQueue.where((t) => t.id != track.id).toList()..shuffle();
        queue = [track, ...rest];
      } else {
        queue = List<DreamTrack>.from(newQueue);
      }
    } else if (!queue.any((t) => t.id == track.id)) {
      queue = [track, ...queue];
      _originalQueue = [track, ..._originalQueue.where((t) => t.id != track.id)];
    }
    positionMs = 0;
    isPlaying = true;
    notifyListeners();

    if (isConnected && track.externalStreamUrl.isEmpty) {
      unawaited(
        api
            .recordPlayEvent(track.id, playedMs: 0, source: 'discover')
            .then((_) {}, onError: (_) {}),
      );
    }

    // Kick off non-blocking synced lyrics lookup (DB cache -> free LRCLIB) for ALL tracks
    currentLyrics = const [];
    currentLyricsSource = 'none';
    lyricOffsetMs = 0;
    if (isConnected) {
      unawaited(_loadLyricsForTrack(track, seq));
    } else {
      isLyricsLoading = false;
    }

    // Offline-first playback: play local cached audio directly even with zero network!
    _isLoadingTrack = true;
    try {
      final localOfflinePath = await offlineVault.getPlayableLocalPath(track.id);
      if (localOfflinePath != null && localOfflinePath.isNotEmpty) {
        if (seq != _playRequestSeq || _isDisposed || !isPlaying) return;
        currentStreamUrl = localOfflinePath;
        grantedQuality = 'Offline (Lưu máy)';
        await audioPlayer.setUrlAndPlay(
          localOfflinePath,
          trackId: track.id,
          title: track.title,
          artist: track.artistName,
          album: track.albumTitle,
          artUri: track.coverUrl,
        );
        if (!_isDisposed && seq == _playRequestSeq) notifyListeners();
        return;
      }

      if (isConnected) {
        try {
          if (track.externalStreamUrl.isNotEmpty) {
            currentStreamUrl = track.externalStreamUrl;
            grantedQuality = switch (track.sourceType) {
              'deezer' || 'itunes' => 'MP3 • Chart Preview',
              'audius' => 'MP3 • Audius Full',
              _ => 'MP3 • Jamendo CC',
            };
            if (seq != _playRequestSeq || _isDisposed || !isPlaying) return;
            await audioPlayer.setUrlAndPlay(
              track.externalStreamUrl,
              trackId: track.id,
              title: track.title,
              artist: track.artistName,
              album: track.albumTitle,
              artUri: track.coverUrl,
            );
          } else {
            final ({String streamUrl, String downloadUrl, String grantedQuality}) stream;
            if (_preloadedTrackId == track.id && _preloadedStream != null) {
              stream = _preloadedStream!;
              _preloadedTrackId = null;
              _preloadedStream = null;
            } else {
              stream = await api.getTrackStream(
                track.id,
                quality: user?.audioQuality ?? 'auto',
              );
            }
            if (seq != _playRequestSeq || _isDisposed || !isPlaying) return;
            currentStreamUrl = stream.streamUrl;
            grantedQuality = stream.grantedQuality;
            if (stream.streamUrl.isNotEmpty) {
              await audioPlayer.setUrlAndPlay(
                stream.streamUrl,
                trackId: track.id,
                title: track.title,
                artist: track.artistName,
                album: track.albumTitle,
                artUri: track.coverUrl,
              );
            }
          }
        } catch (_) {}
      }
    } finally {
      if (seq == _playRequestSeq) {
        _isLoadingTrack = false;
      }
    }
    if (!_isDisposed && seq == _playRequestSeq) notifyListeners();
  }

  Future<void> _loadLyricsForTrack(
    DreamTrack track,
    int seq, {
    bool refresh = false,
  }) async {
    isLyricsLoading = true;
    if (!_isDisposed) notifyListeners();
    try {
      final res = await api.getTrackLyrics(
        track.id,
        title: track.title,
        artist: track.artistName,
        durationMs: track.durationMs,
        refresh: refresh,
      );
      if (_isDisposed || seq != _playRequestSeq) return;
      currentLyrics = res.lines;
      currentLyricsSource = res.source;
    } catch (_) {
      if (_isDisposed || seq != _playRequestSeq) return;
    } finally {
      if (!_isDisposed && seq == _playRequestSeq) {
        isLyricsLoading = false;
        notifyListeners();
      }
    }
  }

  Future<void> refetchCurrentTrackLyrics() async {
    final track = currentTrack;
    if (track == null || !isConnected) return;
    await _loadLyricsForTrack(track, _playRequestSeq, refresh: true);
  }

  void adjustLyricOffset(int deltaMs) {
    lyricOffsetMs = (lyricOffsetMs + deltaMs).clamp(-15000, 15000);
    notifyListeners();
  }

  void resetLyricOffset() {
    if (lyricOffsetMs == 0) return;
    lyricOffsetMs = 0;
    notifyListeners();
  }

  Future<List<DreamTrack>> fetchTracksForGenre(DreamGenre genre) async {
    if (!isConnected) return const [];
    try {
      return await api.getGenreTracks(genre.slug);
    } catch (_) {
      return const [];
    }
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
  }

  Future<void> togglePlayPause() async {
    isSyncingWithRoom = false;
    if (isPlaying) {
      isPlaying = false;
      if (_isLoadingTrack) {
        _playRequestSeq++;
        _isLoadingTrack = false;
      }
      notifyListeners();
      await audioPlayer.pause();
    } else {
      isPlaying = true;
      notifyListeners();
      if (currentStreamUrl != null && currentStreamUrl!.isNotEmpty) {
        await audioPlayer.play();
      } else if (currentTrack != null) {
        await playTrack(currentTrack!);
      }
    }
  }

  Future<void> seekTo(int ms) async {
    final maxMs = realDurationMs ?? currentTrack?.durationMs ?? 180000;
    positionMs = ms.clamp(0, maxMs);
    await audioPlayer.seek(Duration(milliseconds: positionMs));
  }

  Future<void> skipNext() async {
    if (queue.isEmpty || currentTrack == null) return;
    final prevTrack = currentTrack!;
    if (!_playMilestoneRecorded &&
        isConnected &&
        prevTrack.externalStreamUrl.isEmpty &&
        _trackPlayStartedAt != null &&
        DateTime.now().difference(_trackPlayStartedAt!).inMilliseconds < 5000) {
      unawaited(
        api
            .recordPlayEvent(
              prevTrack.id,
              playedMs: positionMs,
              source: 'discover',
              skipped: true,
            )
            .then((_) {}, onError: (_) {}),
      );
    }
    final idx = queue.indexWhere((t) => t.id == currentTrack!.id);
    final next = queue[(idx + 1) % queue.length];
    await playTrack(next);
  }

  void playNextInQueue(DreamTrack track) {
    final cleaned = queue.where((t) => t.id != track.id).toList();
    if (currentTrack == null) {
      queue = [track, ...cleaned];
    } else {
      final curIdx = cleaned.indexWhere((t) => t.id == currentTrack!.id);
      if (curIdx == -1) {
        queue = [track, ...cleaned];
      } else {
        cleaned.insert(curIdx + 1, track);
        queue = cleaned;
      }
    }
    notifyListeners();
  }

  void enqueueTrackInQueue(DreamTrack track) {
    if (!queue.any((t) => t.id == track.id)) {
      queue = [...queue, track];
      notifyListeners();
    }
  }

  Future<void> playRadioForTrack(DreamTrack seed) async {
    List<DreamTrack> radioTracks = const [];
    if (isConnected) {
      try {
        radioTracks = await api.getTrackRadio(seed.id);
      } catch (_) {}
    }
    if (radioTracks.isEmpty) {
      final pool = <DreamTrack>[
        seed,
        ...recommendedForUserTracks,
        ...trendingCommunityTracks,
        ...globalTracks,
      ];
      final seen = <String>{};
      radioTracks = pool.where((t) => seen.add(t.id)).toList();
    }
    if (radioTracks.isNotEmpty) {
      await playTrack(radioTracks.first, newQueue: radioTracks);
    }
  }

  Future<void> updateCurrentTrackLyrics(String lyricsText) async {
    final track = currentTrack;
    if (track == null || !isConnected) return;
    currentLyrics = await api.updateTrackLyrics(track.id, lyricsText);
    currentLyricsSource = currentLyrics.isNotEmpty ? 'custom' : 'none';
    notifyListeners();
  }

  Future<void> deleteCurrentTrackLyrics() async {
    final track = currentTrack;
    if (track == null || !isConnected) return;
    await api.deleteTrackLyrics(track.id);
    currentLyrics = const [];
    currentLyricsSource = 'none';
    lyricOffsetMs = 0;
    notifyListeners();
  }

  Future<void> reportTrack(String trackId, String reason) async {
    if (!isConnected) return;
    await api.reportTrack(trackId, reason);
  }

  Future<DreamListeningInsights?> fetchListeningInsights({int days = 30}) async {
    if (!isConnected) return null;
    try {
      return await api.getUserInsights(days: days);
    } catch (_) {
      return null;
    }
  }

  Future<void> toggleShuffle() async {
    isShuffleEnabled = !isShuffleEnabled;
    if (isShuffleEnabled) {
      if (_originalQueue.isEmpty && queue.isNotEmpty) {
        _originalQueue = List<DreamTrack>.from(queue);
      }
      if (queue.length > 1) {
        final cur = currentTrack;
        if (cur != null) {
          final rest = queue.where((t) => t.id != cur.id).toList()..shuffle();
          queue = [cur, ...rest];
        } else {
          final copy = List<DreamTrack>.from(queue)..shuffle();
          queue = copy;
        }
      }
    } else if (_originalQueue.isNotEmpty) {
      // Restore original order while preserving any tracks added mid-shuffle.
      final existingIds = _originalQueue.map((t) => t.id).toSet();
      final extras = queue.where((t) => !existingIds.contains(t.id)).toList();
      queue = [..._originalQueue, ...extras];
    }
    _preloadedTrackId = null;
    _preloadedStream = null;
    notifyListeners();
    await sessionStorage.saveShuffleEnabled(isShuffleEnabled);
  }

  Future<void> cycleRepeatMode() async {
    repeatMode = switch (repeatMode) {
      DreamRepeatMode.off => DreamRepeatMode.all,
      DreamRepeatMode.all => DreamRepeatMode.one,
      DreamRepeatMode.one => DreamRepeatMode.off,
    };
    notifyListeners();
    await sessionStorage.saveRepeatMode(repeatMode.name);
  }

  Future<void> _handleTrackCompleted() async {
    if (currentTrack == null) return;
    if (repeatMode == DreamRepeatMode.one) {
      positionMs = 0;
      isPlaying = true;
      notifyListeners();
      await audioPlayer.seek(Duration.zero);
      await audioPlayer.play();
      return;
    }
    if (queue.isEmpty) {
      isPlaying = false;
      notifyListeners();
      return;
    }
    final idx = queue.indexWhere((t) => t.id == currentTrack!.id);
    if (idx == -1) return;
    if (idx + 1 < queue.length) {
      await playTrack(queue[idx + 1]);
    } else if (repeatMode == DreamRepeatMode.all) {
      await playTrack(queue.first);
    } else {
      isPlaying = false;
      notifyListeners();
    }
  }

  void reorderQueue(int oldIndex, int newIndex) {
    if (oldIndex < 0 || oldIndex >= queue.length) return;
    final target = newIndex > oldIndex ? newIndex - 1 : newIndex;
    if (target < 0 || target >= queue.length || oldIndex == target) return;
    final updated = List<DreamTrack>.from(queue);
    final moved = updated.removeAt(oldIndex);
    updated.insert(target, moved);
    queue = updated;
    if (!isShuffleEnabled) {
      _originalQueue = List<DreamTrack>.from(updated);
    }
    _preloadedTrackId = null;
    _preloadedStream = null;
    notifyListeners();
  }

  void removeFromQueue(String trackId) {
    if (currentTrack?.id == trackId) return;
    queue = queue.where((t) => t.id != trackId).toList();
    _originalQueue = _originalQueue.where((t) => t.id != trackId).toList();
    if (_preloadedTrackId == trackId) {
      _preloadedTrackId = null;
      _preloadedStream = null;
    }
    notifyListeners();
  }

  Future<void> skipPrevious() async {
    if (queue.isEmpty || currentTrack == null) return;
    if (positionMs > 3000) {
      await seekTo(0);
      return;
    }
    final idx = queue.indexWhere((t) => t.id == currentTrack!.id);
    if (idx <= 0) {
      if (repeatMode == DreamRepeatMode.all && queue.length > 1) {
        await playTrack(queue.last);
      } else {
        await seekTo(0);
      }
      return;
    }
    await playTrack(queue[idx - 1]);
  }

  Future<DreamTrack> uploadTrackFile({
    required List<int> bytes,
    required String filename,
    required String title,
    required String artistName,
    required String albumTitle,
    required String genreSlug,
    required String visibility,
    List<int>? coverBytes,
    String? coverFilename,
    String? lyricsText,
  }) async {
    isUploading = true;
    notifyListeners();
    try {
      final created = await api.uploadTrack(
        bytes: bytes,
        filename: filename,
        title: title,
        artistName: artistName,
        albumTitle: albumTitle,
        genreSlug: genreSlug,
        visibility: visibility,
        coverBytes: coverBytes,
        coverFilename: coverFilename,
        lyricsText: lyricsText,
      );
      await refreshAll(force: true);
      return created;
    } finally {
      isUploading = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<void> toggleTrackVisibility(DreamTrack track) async {
    final nextVis = track.visibility == 'public' ? 'private' : 'public';
    await api.updateTrackMetadata(track.id, visibility: nextVis);
    if (activeRoom != null && nextVis == 'public') {
      try {
        final updated = await api.enqueueRoomTrack(activeRoom!.id, track.id);
        await _applySyncedRoomState(
          updated,
          forceSync: activeRoom!.currentTrack == null,
        );
      } catch (_) {}
    }
    await refreshAll(force: true);
    if (activeRoom != null) {
      await syncActiveRoom();
    }
  }

  Future<DreamTrack?> updateUploadedTrackDetails(
    String trackId, {
    String? title,
    String? artistName,
    String? albumTitle,
    String? genreSlug,
    String? visibility,
    List<int>? coverBytes,
    String? coverFilename,
  }) async {
    if (!isConnected) return null;
    var updated = await api.updateTrackMetadata(
      trackId,
      title: title,
      artistName: artistName,
      albumTitle: albumTitle,
      genreSlug: genreSlug,
      visibility: visibility,
    );
    if (coverBytes != null && coverBytes.isNotEmpty) {
      updated = await api.uploadTrackCover(
        trackId,
        bytes: coverBytes,
        filename: coverFilename ?? 'cover.jpg',
      );
    }
    if (currentTrack?.id == trackId) {
      currentTrack = updated;
    }
    await refreshAll(force: true);
    return updated;
  }

  Future<void> deleteUploadedTrack(String trackId) async {
    if (currentTrack?.id == trackId) {
      await audioPlayer.stop();
      currentTrack = null;
      isPlaying = false;
    }
    await api.deleteUploadedTrack(trackId);
    await offlineVault.deleteTrack(trackId);
    await loadOfflineEntries();
    await refreshAll(force: true);
  }

  Future<String> downloadTrackToDevice(DreamTrack track) async {
    if (downloadingTrackIds.contains(track.id)) {
      return track.title;
    }
    downloadingTrackIds.add(track.id);
    notifyListeners();
    try {
      final bytes = await api.downloadTrackBytes(
        track.id,
        externalUrl: track.externalStreamUrl,
        title: track.title,
      );
      final cleanTitle = track.title.replaceAll(RegExp(r'["\\/:*?<>|]'), '').trim();
      final filename = track.originalFilename.isNotEmpty
          ? track.originalFilename
          : '${cleanTitle.isEmpty ? track.id : cleanTitle}.mp3';
      final savedPath = await fileSaver(
        bytes: bytes,
        filename: filename,
        mimeType: track.mimeType,
      );
      try {
        await offlineVault.saveTrack(
          trackId: track.id,
          title: track.title,
          artistName: track.artistName,
          albumTitle: track.albumTitle,
          durationMs: track.durationMs,
          extension: filename.contains('.') ? filename.split('.').last : 'mp3',
          bytes: bytes,
        );
        await loadOfflineEntries();
      } catch (_) {}

      if (currentTrack?.id == track.id) {
        currentTrack = currentTrack!.copyWith(isDownloaded: true);
      }
      queue = queue
          .map((t) => t.id == track.id ? t.copyWith(isDownloaded: true) : t)
          .toList();
      if (isConnected) {
        try {
          await api.setTrackDownloaded(track.id, true);
          await refreshAll(force: true);
        } catch (_) {}
      }
      return savedPath;
    } finally {
      downloadingTrackIds.remove(track.id);
      if (!_isDisposed) notifyListeners();
    }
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
      await refreshAll(force: true);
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
      try {
        await api.setTrackDownloaded(track.id, nextDownloaded);
        await refreshAll(force: true);
      } catch (_) {}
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
    await loadOfflineEntries();
    if (isConnected) {
      final items = await api.getDownloads();
      libraryData = await api.getLibrary(type: libraryFilter, sort: librarySort);
      notifyListeners();
      return items;
    }
    return libraryData?.downloadedTracks ?? const [];
  }

  Future<List<DreamTrack>> fetchListeningHistoryTracks() async {
    if (isConnected) {
      try {
        final remote = await api.getListeningHistory(limit: 30);
        if (remote.isNotEmpty) {
          final seen = <String>{};
          final merged = <DreamTrack>[];
          for (final t in [..._localRecentTracks, ...remote]) {
            if (seen.add(t.id)) merged.add(t);
          }
          return merged;
        }
      } catch (_) {}
    }
    return recentlyPlayedTracks;
  }

  Future<DreamAlbum?> fetchAlbumDetail(String albumId) async {
    if (!isConnected) return null;
    try {
      return await api.getAlbumDetail(albumId);
    } catch (_) {
      return null;
    }
  }

  Future<DreamArtist?> fetchArtistDetail(String artistId) async {
    if (!isConnected) return null;
    try {
      return await api.getArtistDetail(artistId);
    } catch (_) {
      return null;
    }
  }

  Future<void> toggleFollowArtist(String artistId, bool follow) async {
    if (!isConnected) return;
    await api.setArtistFollowed(artistId, follow);
    await refreshAll(force: true);
  }

  Future<List<DreamTrack>> fetchCatalogTracks() async {
    final seen = <String>{};
    final out = <DreamTrack>[];
    if (isConnected) {
      try {
        final res = await api.search('');
        for (final t in res.tracks) {
          if (seen.add(t.id)) out.add(t);
        }
      } catch (_) {}
    }
    for (final t in [
      ...myUploadedTracks,
      ...(libraryData?.likedTracks ?? const <DreamTrack>[]),
      ...(discoverData?.featuredTracks ?? const <DreamTrack>[]),
      ...recentlyPlayedTracks,
      ...queue,
    ]) {
      if (seen.add(t.id)) out.add(t);
    }
    return out;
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
    bool? isPublic,
  }) async {
    if (isConnected) {
      final updated = await api.updatePlaylist(
        playlistId,
        title: title,
        description: description,
        isPublic: isPublic,
      );
      libraryData = await api.getLibrary(type: libraryFilter, sort: librarySort);
      notifyListeners();
      return updated;
    }
    return null;
  }

  Future<DreamPlaylist?> reorderPlaylistTracks(
    String playlistId,
    List<String> trackIds,
  ) async {
    if (isConnected) {
      final updated = await api.reorderPlaylistTracks(playlistId, trackIds);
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
      await refreshAll(force: true);
    }
  }

  Future<void> unfollowArtist(String artistId) async {
    if (isConnected) {
      await api.setArtistFollowed(artistId, false);
      await refreshAll(force: true);
    }
  }

  void _rememberSearchPool(Iterable<DreamTrack> items) {
    for (final t in items) {
      if (t.id.isNotEmpty) {
        _knownTracksCache[t.id] = t;
      }
    }
    if (_knownTracksCache.length > 400) {
      final excess = _knownTracksCache.length - 400;
      for (final k in _knownTracksCache.keys.take(excess).toList()) {
        _knownTracksCache.remove(k);
      }
    }
  }

  int _trackMatchScore(DreamTrack t, String foldedQuery) {
    final title = foldVietnamese(t.title);
    if (title.startsWith(foldedQuery)) return 4;
    if (title.split(RegExp(r'[\s\-_()\[\]]+')).any((w) => w.startsWith(foldedQuery))) {
      return 3;
    }
    if (title.contains(foldedQuery)) return 2;
    final artist = foldVietnamese(t.artistName);
    if (artist.startsWith(foldedQuery)) return 2;
    if (artist.contains(foldedQuery)) return 1;
    final album = foldVietnamese(t.albumTitle);
    if (album.contains(foldedQuery)) return 1;
    final genre = foldVietnamese(t.genreSlug);
    if (genre.contains(foldedQuery)) return 1;
    return 0;
  }

  List<DreamTrack> _filterAndRankTracks(
    Iterable<DreamTrack> source,
    String foldedQuery, {
    int limit = 15,
  }) {
    final seen = <String>{};
    final scored = <(DreamTrack, int)>[];
    for (final t in source) {
      if (!seen.add(t.id)) continue;
      final score = _trackMatchScore(t, foldedQuery);
      if (score > 0) scored.add((t, score));
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return scored.take(limit).map((e) => e.$1).toList();
  }

  List<DreamTrack> _mergeRankedTracks(
    List<DreamTrack> primary,
    List<DreamTrack> secondary,
    String foldedQuery, {
    int limit = 15,
  }) {
    final byId = <String, DreamTrack>{};
    for (final t in primary) {
      byId[t.id] = t;
    }
    for (final t in secondary) {
      byId.putIfAbsent(t.id, () => t);
    }
    final list = byId.values.toList();
    list.sort((a, b) =>
        _trackMatchScore(b, foldedQuery).compareTo(_trackMatchScore(a, foldedQuery)));
    return list.take(limit).toList();
  }

  void _applyInstantLocalSearch(String rawQuery) {
    final folded = foldVietnamese(rawQuery.trim());
    if (folded.isEmpty) return;

    // Collect every known track across active screens + cached results for 0ms live matches
    _rememberSearchPool(myUploadedTracks);
    _rememberSearchPool(chartTracks);
    _rememberSearchPool(audiusTracks);
    _rememberSearchPool(spotifyTracks);
    _rememberSearchPool(globalTracks);
    _rememberSearchPool(_localRecentTracks);
    if (discoverData != null) {
      _rememberSearchPool(discoverData!.featuredTracks);
      _rememberSearchPool(discoverData!.recentlyPlayed);
      _rememberSearchPool(discoverData!.recommendedTracks);
      _rememberSearchPool(discoverData!.topDownloadedTracks);
      _rememberSearchPool(discoverData!.trendingPublicTracks);
    }
    if (libraryData != null) {
      _rememberSearchPool(libraryData!.likedTracks);
      _rememberSearchPool(libraryData!.downloadedTracks);
    }

    final all = _knownTracksCache.values;
    searchTracks = _filterAndRankTracks(
      all.where((t) => t.sourceType == 'upload' || t.sourceType.isEmpty),
      folded,
    );
    chartSearchTracks = _filterAndRankTracks(
      all.where((t) => t.sourceType == 'deezer' || t.sourceType == 'itunes'),
      folded,
    );
    audiusSearchTracks = _filterAndRankTracks(
      all.where((t) => t.sourceType == 'audius'),
      folded,
    );
    spotifySearchTracks = _filterAndRankTracks(
      all.where((t) => t.sourceType == 'spotify'),
      folded,
    );
    globalSearchTracks = _filterAndRankTracks(
      all.where((t) => t.sourceType == 'jamendo'),
      folded,
    );

    final playlistPool = <String, DreamPlaylist>{};
    for (final pl in [
      ...(libraryData?.playlists ?? const <DreamPlaylist>[]),
      ...(discoverData?.tasteMatches ?? const <DreamPlaylist>[]),
    ]) {
      playlistPool[pl.id] = pl;
    }
    searchPlaylists = playlistPool.values
        .where(
          (pl) =>
              foldVietnamese(pl.title).contains(folded) ||
              foldVietnamese(pl.curator).contains(folded) ||
              foldVietnamese(pl.genreLabel).contains(folded),
        )
        .take(8)
        .toList();
  }

  Future<void> updateSearch(String query) async {
    searchQuery = query;
    _searchDebounceTimer?.cancel();
    final seq = ++_searchRequestSeq;

    if (query.trim().isEmpty) {
      isSearching = false;
      searchTracks = const [];
      chartSearchTracks = const [];
      audiusSearchTracks = const [];
      spotifySearchTracks = const [];
      globalSearchTracks = const [];
      searchPlaylists = const [];
      notifyListeners();
      return;
    }

    // 1. 0ms instant incremental filter across all loaded + cached tracks as user types every letter
    _applyInstantLocalSearch(query);
    isSearching = isConnected;
    notifyListeners();

    if (!isConnected) return;

    // 2. Crisp 180ms debounced remote enrichment from DB + Deezer/iTunes + Audius + Spotify + Jamendo
    _searchDebounceTimer = Timer(const Duration(milliseconds: 180), () {
      unawaited(_runRemoteSearch(query, seq));
    });
  }

  Future<void> _runRemoteSearch(String query, int seq) async {
    if (_isDisposed || seq != _searchRequestSeq || searchQuery != query) return;
    final folded = foldVietnamese(query.trim());
    try {
      final res = await api.search(query);
      if (_isDisposed || seq != _searchRequestSeq || searchQuery != query) return;

      _rememberSearchPool(res.tracks);
      _rememberSearchPool(res.chartTracks);
      _rememberSearchPool(res.audiusTracks);
      _rememberSearchPool(res.spotifyTracks);
      _rememberSearchPool(res.globalTracks);

      searchTracks = _mergeRankedTracks(res.tracks, searchTracks, folded);
      chartSearchTracks = _mergeRankedTracks(res.chartTracks, chartSearchTracks, folded);
      audiusSearchTracks = _mergeRankedTracks(res.audiusTracks, audiusSearchTracks, folded);
      spotifySearchTracks = _mergeRankedTracks(res.spotifyTracks, spotifySearchTracks, folded);

      var remoteGlobal = res.globalTracks;
      if (remoteGlobal.isEmpty && isJamendoConfigured) {
        try {
          final globalRes = await api.getGlobalCatalog(query: query);
          if (!_isDisposed && seq == _searchRequestSeq && searchQuery == query) {
            remoteGlobal = globalRes.items;
            _rememberSearchPool(remoteGlobal);
          }
        } catch (_) {}
      }
      globalSearchTracks = _mergeRankedTracks(remoteGlobal, globalSearchTracks, folded);

      final plById = <String, DreamPlaylist>{
        for (final pl in res.playlists) pl.id: pl,
        for (final pl in searchPlaylists) pl.id: pl,
      };
      searchPlaylists = plById.values.toList();

      if (spotifySearchTracks.isNotEmpty) {
        isSpotifyConfigured = true;
      }
    } catch (_) {
      // Keep 0ms instant matches visible smoothly if network hiccups
    } finally {
      if (!_isDisposed && seq == _searchRequestSeq) {
        isSearching = false;
        notifyListeners();
      }
    }
  }

  Future<void> loadChartsCatalog({String? genre}) async {
    if (genre != null) selectedChartGenre = genre;
    isChartsLoading = true;
    notifyListeners();
    try {
      chartTracks = await api.getChartsCatalog(genre: selectedChartGenre);
    } catch (_) {
    } finally {
      isChartsLoading = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<void> loadAudiusCatalog({String? genre}) async {
    if (genre != null) selectedAudiusGenre = genre;
    isAudiusLoading = true;
    notifyListeners();
    try {
      audiusTracks = await api.getAudiusCatalog(genre: selectedAudiusGenre);
    } catch (_) {
    } finally {
      isAudiusLoading = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<void> loadSpotifyCatalog({String? genre}) async {
    if (genre != null) selectedSpotifyGenre = genre;
    isSpotifyLoading = true;
    notifyListeners();
    try {
      final res = await api.getSpotifyCatalog(genre: selectedSpotifyGenre);
      isSpotifyConfigured = res.configured;
      spotifyMarket = res.market;
      spotifyTracks = res.items;
    } catch (_) {
      // Keep previous tracks smoothly on transient network errors
    } finally {
      isSpotifyLoading = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<void> loadGlobalCatalog({String? tag}) async {
    if (tag != null) selectedGlobalTag = tag;
    isGlobalLoading = true;
    notifyListeners();
    try {
      final res = await api.getGlobalCatalog(tag: selectedGlobalTag);
      isJamendoConfigured = res.configured;
      globalTracks = res.items;
      jamendoMessage = res.message;
    } catch (e) {
      jamendoMessage = e.toString();
    } finally {
      isGlobalLoading = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<void> configureJamendoClientId(String clientId) async {
    isGlobalLoading = true;
    jamendoMessage = null;
    notifyListeners();
    try {
      final res = await api.configureJamendoClientId(clientId);
      isJamendoConfigured = res.configured;
      globalTracks = res.items;
      selectedGlobalTag = 'all';
    } finally {
      isGlobalLoading = false;
      if (!_isDisposed) notifyListeners();
    }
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

  void toggleLibraryLayout() {
    libraryVinylGrid = !libraryVinylGrid;
    notifyListeners();
  }

  Future<void> createPlaylist(
    String title, {
    String description = '',
    bool isPublic = false,
  }) async {
    if (title.trim().isEmpty) return;
    if (isConnected) {
      await api.createPlaylist(
        title.trim(),
        description: description.trim(),
        isPublic: isPublic,
      );
      await refreshAll(force: true);
    }
  }

  Future<void> updateAudioQuality(String quality) async {
    if (isConnected) {
      user = await api.updateSettings(audioQuality: quality);
      notifyListeners();
    }
  }

  void _cancelSleepTimerCountdown() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    sleepTimerEndsAt = null;
  }

  void _startOrCancelSleepTimer(int minutes) {
    _cancelSleepTimerCountdown();
    if (minutes <= 0) return;
    final duration = sleepTimerDurationOverride ?? Duration(minutes: minutes);
    sleepTimerEndsAt = DateTime.now().add(duration);
    _sleepTimer = Timer(duration, () async {
      _sleepTimer = null;
      sleepTimerEndsAt = null;
      if (_isDisposed) return;
      isPlaying = false;
      await audioPlayer.pause();
      if (isConnected) {
        try {
          user = await api.updateSettings(sleepTimerMinutes: 0);
        } catch (_) {}
      }
      if (!_isDisposed) notifyListeners();
    });
  }

  Future<void> updateSleepTimer(int minutes) async {
    _startOrCancelSleepTimer(minutes);
    if (isConnected) {
      user = await api.updateSettings(sleepTimerMinutes: minutes);
    }
    if (!_isDisposed) notifyListeners();
  }

  Future<void> updateProfileName(
    String displayName,
    String handle, {
    String? avatarUrl,
  }) async {
    if (isConnected) {
      user = await api.updateProfile(
        displayName: displayName,
        handle: handle,
        avatarUrl: avatarUrl,
      );
      notifyListeners();
    }
  }

  Future<void> changeAccountPassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    if (isConnected) {
      await api.changePassword(
        currentPassword: currentPassword,
        newPassword: newPassword,
      );
    }
  }

  Future<List<DreamUserSession>> fetchActiveSessions() async {
    if (isConnected) {
      return api.getSessions();
    }
    return const [];
  }

  Future<void> revokeAllSessionsAndLogout() async {
    if (isConnected) {
      await api.revokeAllSessions();
    }
    await _resetLocalUserSession();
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
        features: ['Không quảng cáo', 'Nhạc Lossless FLAC', 'Upload tối đa 100 MB/file'],
      ),
      DreamSubscriptionPlan(
        code: 'dream_plus_yearly',
        name: 'Dream.plus Năm',
        priceVnd: 590000,
        interval: 'year',
        badge: 'Tiết kiệm 17%',
        features: ['Tiết kiệm 2 tháng', 'Không quảng cáo', 'Nhạc Lossless FLAC'],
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

  Future<void> loadPublicConfig() async {
    publicConfig = await api.getPublicConfig();
    notifyListeners();
  }

  Future<String> requestPasswordResetOtp(String email) {
    return api.forgotPassword(email);
  }

  Future<String> confirmPasswordResetOtp({
    required String email,
    required String otp,
    required String newPassword,
  }) {
    return api.resetPassword(email: email, otp: otp, newPassword: newPassword);
  }

  Future<void> loginWithGoogleIdToken(String idToken) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      user = await api.loginWithGoogle(idToken);
      isConnected = true;
      await sessionStorage.saveBaseUrl(api.baseUrl);
      await sessionStorage.saveTokens(
        accessToken: api.accessToken,
        refreshToken: api.refreshToken,
      );
      await _loadAuthenticatedWorkspace();
    } catch (e) {
      errorMessage = e.toString();
      rethrow;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  Future<void> loadMomoConfig() async {
    try {
      momoConfig = await api.getMomoConfig();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> loadMyPaymentOrders() async {
    if (!isConnected) return;
    try {
      myPaymentOrders = await api.listMyPaymentOrders();
      notifyListeners();
    } catch (_) {}
  }

  Future<void> submitQrOrderProof({
    required String reference,
    String note = '',
    List<int>? proofBytes,
    String? proofFilename,
  }) async {
    final order = activeQrOrder;
    if (order == null) return;
    isBillingBusy = true;
    notifyListeners();
    try {
      activeQrOrder = await api.submitQrOrderProof(
        orderId: order.id,
        reference: reference,
        note: note,
        proofBytes: proofBytes,
        proofFilename: proofFilename,
      );
      await loadMyPaymentOrders();
    } finally {
      isBillingBusy = false;
      notifyListeners();
    }
  }

  Future<void> completeGoogleOAuthTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    isLoading = true;
    errorMessage = null;
    notifyListeners();
    try {
      api.accessToken = accessToken;
      api.refreshToken = refreshToken;
      user = await api.getProfile();
      isConnected = true;
      await sessionStorage.saveBaseUrl(api.baseUrl);
      await sessionStorage.saveTokens(
        accessToken: accessToken,
        refreshToken: refreshToken,
      );
      await _loadAuthenticatedWorkspace();
    } catch (e) {
      isConnected = false;
      errorMessage = e.toString();
      rethrow;
    } finally {
      isLoading = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<void> loadOfflineEntries() async {
    offlineEntries = await offlineVault.listEntries();
    if (!_isDisposed) notifyListeners();
  }

  /// Downloads and stores a track into the persistent Offline Vault (enforces 15-track Free cap).
  Future<DreamOfflineEntry> downloadTrackToOfflineVault(
    DreamTrack track, {
    List<int>? preloadedBytes,
  }) async {
    await loadOfflineEntries();
    final alreadyStored = isTrackStoredOffline(track.id);
    final isUnlimited = !publicConfig.billingEnabled || (user?.isPlus ?? false);
    if (!alreadyStored &&
        !isUnlimited &&
        offlineEntries.length >= DreamOfflineVault.freeMaxOfflineTracks) {
      throw DreamApiException(
        'Tài khoản Free chỉ lưu tối đa ${DreamOfflineVault.freeMaxOfflineTracks} bài offline. Nâng cấp Dream.plus để tải không giới hạn!',
        statusCode: 403,
      );
    }

    List<int> bytes;
    String ext = 'mp3';
    if (preloadedBytes != null && preloadedBytes.isNotEmpty) {
      bytes = preloadedBytes;
    } else if (isConnected) {
      final downloaded = await api.downloadTrackAudioBytes(track.id);
      bytes = downloaded.bytes;
      if (downloaded.filename.contains('.')) {
        ext = downloaded.filename.split('.').last;
      }
      await api.setTrackDownloaded(track.id, true);
    } else {
      throw DreamApiException('Cần kết nối mạng để tải bài hát về máy.');
    }

    final saved = await offlineVault.saveTrack(
      trackId: track.id,
      title: track.title,
      artistName: track.artistName,
      albumTitle: track.albumTitle,
      durationMs: track.durationMs,
      extension: ext,
      bytes: bytes,
    );
    await loadOfflineEntries();
    return saved;
  }

  Future<void> removeOfflineTrack(String trackId) async {
    await offlineVault.deleteTrack(trackId);
    if (isConnected) {
      try {
        await api.setTrackDownloaded(trackId, false);
      } catch (_) {}
    }
    await loadOfflineEntries();
  }

  Future<void> clearOfflineVault() async {
    await offlineVault.clearAll();
    await loadOfflineEntries();
  }

  Future<void> loadAdminDashboard() async {
    if (!(user?.isAdmin ?? false)) return;
    isAdminBusy = true;
    notifyListeners();
    try {
      adminDashboard = await api.adminGetDashboard();
    } finally {
      isAdminBusy = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<void> loadAdminPaymentOrders({String? status}) async {
    if (!(user?.isAdmin ?? false)) return;
    isAdminBusy = true;
    notifyListeners();
    try {
      adminPaymentOrders = await api.adminListPaymentOrders(status: status);
      momoConfig = await api.getMomoConfig();
      adminDashboard = await api.adminGetDashboard();
    } finally {
      isAdminBusy = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<void> adminApproveOrder(String orderId, {String note = ''}) async {
    isAdminBusy = true;
    notifyListeners();
    try {
      await api.adminApprovePaymentOrder(orderId, note: note);
      await loadAdminPaymentOrders();
      if (isConnected) {
        user = await api.getProfile();
      }
    } finally {
      isAdminBusy = false;
      notifyListeners();
    }
  }

  Future<void> adminRejectOrder(String orderId, {String note = ''}) async {
    isAdminBusy = true;
    notifyListeners();
    try {
      await api.adminRejectPaymentOrder(orderId, note: note);
      await loadAdminPaymentOrders();
    } finally {
      isAdminBusy = false;
      notifyListeners();
    }
  }

  Future<void> adminSaveMomoConfig({
    required String mode,
    required String walletName,
    required String walletPhone,
    required String instructions,
  }) async {
    isAdminBusy = true;
    notifyListeners();
    try {
      momoConfig = await api.adminUpdateMomoConfig(
        mode: mode,
        walletName: walletName,
        walletPhone: walletPhone,
        instructions: instructions,
      );
    } finally {
      isAdminBusy = false;
      notifyListeners();
    }
  }

  Future<void> adminUploadMomoQr({
    required List<int> bytes,
    required String filename,
  }) async {
    isAdminBusy = true;
    notifyListeners();
    try {
      momoConfig = await api.adminUploadMomoQr(bytes: bytes, filename: filename);
    } finally {
      isAdminBusy = false;
      notifyListeners();
    }
  }

  Future<void> adminDeleteMomoQr() async {
    isAdminBusy = true;
    notifyListeners();
    try {
      momoConfig = await api.adminDeleteMomoQr();
    } finally {
      isAdminBusy = false;
      notifyListeners();
    }
  }

  // --- Listen Together Groups (Listening Rooms) ---
  void _startRoomPolling() {
    _roomPollTimer?.cancel();
    _roomPollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      syncActiveRoom();
    });
  }

  void _stopRoomPolling() {
    _roomPollTimer?.cancel();
    _roomPollTimer = null;
  }

  Future<void> _applySyncedRoomState(
    DreamListeningRoom room, {
    bool forceSync = false,
  }) async {
    activeRoom = room;
    if (forceSync) {
      isSyncingWithRoom = true;
    }

    final roomTrack = room.currentTrack;
    final roomTrackId = roomTrack?.id;
    final roomChanged = roomTrackId != _lastSyncedRoomTrackId ||
        room.isPlaying != _lastSyncedRoomPlaying;
    _lastSyncedRoomTrackId = roomTrackId;
    _lastSyncedRoomPlaying = room.isPlaying;

    // Only drive local audio playback if the user is currently synced with the room
    // (i.e. hasn't switched to another track outside the room) AND either forced or
    // the room's playback state changed on the server.
    if (isSyncingWithRoom && roomTrack != null && (forceSync || roomChanged)) {
      if (currentTrack?.id != roomTrack.id) {
        await playTrack(
          roomTrack,
          newQueue: room.queue.isNotEmpty ? room.queue : [roomTrack],
          fromRoomSync: true,
        );
        if (!room.isPlaying) {
          isPlaying = false;
          await audioPlayer.pause();
        }
      } else if (room.isPlaying != isPlaying) {
        if (room.isPlaying) {
          isPlaying = true;
          await audioPlayer.play();
        } else {
          isPlaying = false;
          await audioPlayer.pause();
        }
      }
    }
    if (!_isDisposed) notifyListeners();
  }

  Future<void> refreshRooms() async {
    if (!isConnected || user == null) return;
    availableRooms = await api.listRooms();
    notifyListeners();
  }

  void _connectRoomSocket(String roomId) {
    final allowWs = enableRoomWebSocket ?? (audioPlayer is! NoopDreamAudioPlayer);
    if (!allowWs) return;
    final token = api.accessToken;
    if (!isConnected || token == null || token.isEmpty) return;
    _roomSocket.connect(
      baseUrl: api.baseUrl,
      roomId: roomId,
      accessToken: token,
      onConnectionChanged: (connected) {
        isRoomSocketConnected = connected;
        if (!_isDisposed) notifyListeners();
      },
      onEvent: (event) async {
        if (_isDisposed) return;
        if (event.type == 'room.closed') {
          _stopRoomPolling();
          activeRoom = null;
          isSyncingWithRoom = false;
          errorMessage = event.reason ?? 'Phòng nghe chung đã được đóng.';
          if (!_isDisposed) notifyListeners();
          return;
        }
        if (event.roomJson != null) {
          final parsed = DreamListeningRoom.fromJson(event.roomJson!);
          await _applySyncedRoomState(parsed);
          // Clock-drift compensation: adjust seek when drift exceeds 600ms
          if (isSyncingWithRoom && parsed.isPlaying && event.type == 'room.playback_updated') {
            final elapsedMs =
                (DateTime.now().toUtc().millisecondsSinceEpoch - event.serverTimestampMs)
                    .clamp(0, 5000);
            final expectedMs = parsed.positionMs + elapsedMs;
            final driftMs = (positionMs - expectedMs).abs();
            if (driftMs > 600) {
              await audioPlayer.seek(Duration(milliseconds: expectedMs));
            }
          }
        }
      },
    );
  }

  Future<DreamListeningRoom> createAndJoinRoom(String name) async {
    isRoomBusy = true;
    notifyListeners();
    try {
      final room = await api.createRoom(name);
      await _applySyncedRoomState(room, forceSync: true);
      availableRooms = await api.listRooms();
      _startRoomPolling();
      _connectRoomSocket(room.id);
      return room;
    } finally {
      isRoomBusy = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<DreamListeningRoom> joinRoom({String? roomId, String? code}) async {
    isRoomBusy = true;
    notifyListeners();
    try {
      final room = await api.joinRoom(roomId: roomId, code: code);
      await _applySyncedRoomState(room, forceSync: true);
      availableRooms = await api.listRooms();
      _startRoomPolling();
      _connectRoomSocket(room.id);
      return room;
    } finally {
      isRoomBusy = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<DreamListeningRoom?> updateActiveRoom({
    String? name,
    bool? allowMemberControl,
    String? newHostUserId,
  }) async {
    final room = activeRoom;
    if (room == null || !isConnected) return null;
    isRoomBusy = true;
    notifyListeners();
    try {
      final updated = await api.updateRoom(
        room.id,
        name: name,
        allowMemberControl: allowMemberControl,
        newHostUserId: newHostUserId,
      );
      await _applySyncedRoomState(updated);
      availableRooms = await api.listRooms();
      return updated;
    } finally {
      isRoomBusy = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<void> deleteActiveRoom() async {
    final room = activeRoom;
    if (room == null || !isConnected) return;
    isRoomBusy = true;
    notifyListeners();
    try {
      await api.deleteRoom(room.id);
      _stopRoomPolling();
      _roomSocket.disconnect();
      isRoomSocketConnected = false;
      activeRoom = null;
      isSyncingWithRoom = false;
      availableRooms = await api.listRooms();
    } finally {
      isRoomBusy = false;
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<void> syncActiveRoom({bool forceSync = false}) async {
    final room = activeRoom;
    if (room == null || !isConnected || _isDisposed) return;
    try {
      final latest = await api.getRoom(room.id);
      await _applySyncedRoomState(latest, forceSync: forceSync);
    } catch (_) {}
  }

  Future<void> leaveActiveRoom() async {
    final room = activeRoom;
    _stopRoomPolling();
    _roomSocket.disconnect();
    isRoomSocketConnected = false;
    activeRoom = null;
    isSyncingWithRoom = false;
    _lastSyncedRoomTrackId = null;
    _lastSyncedRoomPlaying = null;
    notifyListeners();
    if (room != null && isConnected) {
      try {
        await api.leaveRoom(room.id);
        availableRooms = await api.listRooms();
      } catch (_) {}
      if (!_isDisposed) notifyListeners();
    }
  }

  Future<DreamPublicProfile> fetchMemberProfile(String targetUserId) async {
    return api.getPublicUserProfile(targetUserId);
  }

  Future<void> enqueueTrackInActiveRoom(DreamTrack track) async {
    final room = activeRoom;
    if (room == null) return;
    final wasIdle = room.currentTrack == null;
    final updated = await api.enqueueRoomTrack(room.id, track.id);
    await _applySyncedRoomState(updated, forceSync: wasIdle);
  }

  Future<void> playTrackInActiveRoom(DreamTrack track) async {
    final room = activeRoom;
    if (room == null) return;
    final updated = await api.updateRoomPlayback(
      room.id,
      trackId: track.id,
      isPlaying: true,
      positionMs: 0,
    );
    await _applySyncedRoomState(updated, forceSync: true);
  }

  Future<void> toggleActiveRoomPlayPause() async {
    final room = activeRoom;
    if (room == null || room.currentTrack == null) return;
    final updated = await api.updateRoomPlayback(
      room.id,
      isPlaying: !room.isPlaying,
      positionMs: positionMs,
    );
    await _applySyncedRoomState(updated, forceSync: true);
  }

  Future<void> nextTrackInActiveRoom() async {
    final room = activeRoom;
    if (room == null || room.queue.isEmpty) return;
    final idx = room.currentTrack == null
        ? -1
        : room.queue.indexWhere((t) => t.id == room.currentTrack!.id);
    final next = room.queue[(idx + 1) % room.queue.length];
    await playTrackInActiveRoom(next);
  }

  Future<void> sendActiveRoomMessage(String message) async {
    final room = activeRoom;
    if (room == null || message.trim().isEmpty) return;
    final updated = await api.sendRoomMessage(room.id, message.trim());
    activeRoom = updated;
    if (!_isDisposed) notifyListeners();
  }

  @override
  void dispose() {
    if (_isDisposed) return;
    _isDisposed = true;
    _stopRoomPolling();
    _roomSocket.disconnect();
    _cancelSleepTimerCountdown();
    _wallpaperSettingsSyncTimer?.cancel();
    _searchDebounceTimer?.cancel();
    _posSub?.cancel();
    _durSub?.cancel();
    _playingSub?.cancel();
    _completedSub?.cancel();
    positionMsNotifier.dispose();
    audioPlayer.dispose();
    super.dispose();
  }
}
