import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/dream_models.dart';
import '../services/dream_api_client.dart';
import '../services/dream_audio_player.dart';
import '../services/dream_file_downloader.dart';
import '../services/dream_session_storage.dart';

class DreamAppController extends ChangeNotifier {
  DreamAppController({
    required this.api,
    DreamAudioPlayer? audioPlayer,
    DreamSessionStorage? sessionStorage,
    this.autoLoginDemo = false,
    bool initialDarkMode = false,
  })  : audioPlayer = audioPlayer ?? RealDreamAudioPlayer(),
        sessionStorage = sessionStorage ?? PrefsDreamSessionStorage(),
        isDarkMode = initialDarkMode {
    _bindAudioStreams();
  }

  final DreamApiClient api;
  final DreamAudioPlayer audioPlayer;
  final DreamSessionStorage sessionStorage;
  final bool autoLoginDemo;

  @visibleForTesting
  Duration? sleepTimerDurationOverride;

  bool isDarkMode;
  int currentTabIndex = 0;
  bool isLoading = false;
  bool isConnected = false;
  bool isUploading = false;
  bool _isRefreshing = false;
  bool _hasLoadedSecondary = false;
  final List<int> tabRefreshEpochs = [0, 0, 0, 0, 0];
  String? errorMessage;

  String selectedMood = 'for_you';
  String libraryFilter = 'all';
  String librarySort = 'recent';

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

  String searchQuery = '';
  List<DreamTrack> searchTracks = const [];
  List<DreamTrack> globalSearchTracks = const [];
  List<DreamPlaylist> searchPlaylists = const [];
  DreamTrack? recognizedTrack;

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

  List<DreamTrack> get heroCollageTracks {
    final seen = <String>{};
    final out = <DreamTrack>[];
    final sources = [
      ...recentlyPlayedTracks,
      ...recommendedForUserTracks,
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
  bool isPlaying = false;
  final ValueNotifier<int> positionMsNotifier = ValueNotifier<int>(0);
  int get positionMs => positionMsNotifier.value;
  set positionMs(int value) => positionMsNotifier.value = value;
  int? realDurationMs;
  String? currentStreamUrl;
  String grantedQuality = 'high';
  List<DreamLyricLine> currentLyrics = const [];

  StreamSubscription<Duration>? _posSub;
  StreamSubscription<Duration?>? _durSub;
  StreamSubscription<bool>? _playingSub;
  Timer? _roomPollTimer;
  Timer? _sleepTimer;
  DateTime? sleepTimerEndsAt;
  int _playRequestSeq = 0;
  bool _isDisposed = false;

  bool get isAuthenticated => user != null;

  void _bindAudioStreams() {
    _posSub = audioPlayer.positionStream.listen((pos) {
      if (_isDisposed) return;
      positionMsNotifier.value = pos.inMilliseconds;
    });
    _durSub = audioPlayer.durationStream.listen((dur) {
      if (_isDisposed || dur == null) return;
      realDurationMs = dur.inMilliseconds;
      if (currentTrack != null && dur.inMilliseconds > 0) {
        currentTrack = DreamTrack(
          id: currentTrack!.id,
          ownerUserId: currentTrack!.ownerUserId,
          isOwner: currentTrack!.isOwner,
          title: currentTrack!.title,
          artistName: currentTrack!.artistName,
          albumTitle: currentTrack!.albumTitle,
          durationMs: dur.inMilliseconds,
          coverUrl: currentTrack!.coverUrl,
          genreSlug: currentTrack!.genreSlug,
          originalFilename: currentTrack!.originalFilename,
          mimeType: currentTrack!.mimeType,
          fileSizeBytes: currentTrack!.fileSizeBytes,
          visibility: currentTrack!.visibility,
          isLiked: currentTrack!.isLiked,
          isDownloaded: currentTrack!.isDownloaded,
        );
      }
      notifyListeners();
    });
    _playingSub = audioPlayer.playingStream.listen((playing) {
      if (_isDisposed) return;
      isPlaying = playing;
      notifyListeners();
    });
  }

  Future<void> setDarkMode(bool dark) async {
    if (isDarkMode == dark) return;
    isDarkMode = dark;
    notifyListeners();
    await sessionStorage.saveDarkMode(dark);
  }

  Future<void> toggleDarkMode() => setDarkMode(!isDarkMode);

  Future<void> setServerBaseUrl(String nextUrl) async {
    api.setBaseUrl(nextUrl);
    notifyListeners();
    await sessionStorage.saveBaseUrl(api.baseUrl);
  }

  Future<void> initialize() async {
    final savedDark = await sessionStorage.readDarkMode();
    if (savedDark != null && savedDark != isDarkMode) {
      isDarkMode = savedDark;
      if (!_isDisposed) notifyListeners();
    }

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
    isJamendoConfigured = false;
    jamendoMessage = null;
    activeQrOrder = null;
    currentTabIndex = 0;
    notifyListeners();
  }

  Future<void> logout() async {
    if (isConnected) {
      await api.logout();
    }
    await _resetLocalUserSession();
  }

  Future<void> _loadAuthenticatedWorkspace() async {
    final results = await Future.wait([
      api.getDiscover(mood: selectedMood),
      api.getGenres(),
      api.getRecentSearch(),
      api.getLibrary(type: libraryFilter, sort: librarySort),
      api.getMyUploadedTracks(),
    ]);
    discoverData = results[0] as DreamDiscoverData;
    genres = results[1] as List<DreamGenre>;
    recentSearches = results[2] as List<DreamSearchHistory>;
    libraryData = results[3] as DreamLibraryData;
    myUploadedTracks = results[4] as List<DreamTrack>;

    final tracks = discoverData?.featuredTracks ?? const [];
    if (tracks.isNotEmpty) {
      if (queue.isEmpty) {
        queue = tracks;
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
    try {
      final global = await api.getGlobalCatalog(tag: selectedGlobalTag);
      isJamendoConfigured = global.configured;
      globalTracks = global.items;
      jamendoMessage = global.message;
    } catch (_) {}
    if (!_isDisposed) notifyListeners();
  }

  Future<void> refreshAll() async {
    if (!isConnected || user == null || _isDisposed || _isRefreshing) return;
    _isRefreshing = true;
    try {
      await _loadAuthenticatedWorkspace();
      if (_isDisposed || user == null) return;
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
    final prevIndex = currentTabIndex;
    currentTabIndex = index;
    if (index != prevIndex) {
      if (prevIndex == 1 || index == 1) {
        searchQuery = '';
        searchTracks = const [];
        globalSearchTracks = const [];
        searchPlaylists = const [];
      }
      for (var i = 0; i < tabRefreshEpochs.length; i++) {
        tabRefreshEpochs[i]++;
      }
    }
    notifyListeners();
    if (isConnected && user != null && !_isDisposed) {
      Future.microtask(refreshAll);
    }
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
    _localRecentTracks = [
      track,
      ..._localRecentTracks.where((t) => t.id != track.id),
    ].take(12).toList();
    if (newQueue != null && newQueue.isNotEmpty) {
      queue = newQueue;
    } else if (!queue.any((t) => t.id == track.id)) {
      queue = [track, ...queue];
    }
    positionMs = 0;
    isPlaying = true;
    notifyListeners();

    if (isConnected && track.externalStreamUrl.isEmpty) {
      unawaited(
        api.recordPlayEvent(track.id, playedMs: 12000, source: 'discover').then((_) {}, onError: (_) {}),
      );
    }

    if (isConnected) {
      try {
        if (track.externalStreamUrl.isNotEmpty) {
          currentStreamUrl = track.externalStreamUrl;
          grantedQuality = 'MP3 • Jamendo CC';
          currentLyrics = const [];
          if (seq != _playRequestSeq || _isDisposed) return;
          await audioPlayer.setUrlAndPlay(
            track.externalStreamUrl,
            trackId: track.id,
            title: track.title,
            artist: track.artistName,
            album: track.albumTitle,
            artUri: track.coverUrl,
          );
        } else {
          final stream = await api.getTrackStream(
            track.id,
            quality: user?.audioQuality ?? 'auto',
          );
          if (seq != _playRequestSeq || _isDisposed) return;
          currentStreamUrl = stream.streamUrl;
          grantedQuality = stream.grantedQuality;
          currentLyrics = await api.getTrackLyrics(track.id);
          if (seq != _playRequestSeq || _isDisposed) return;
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
    if (!_isDisposed && seq == _playRequestSeq) notifyListeners();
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
      notifyListeners();
      await audioPlayer.pause();
    } else {
      isPlaying = true;
      notifyListeners();
      if (currentStreamUrl != null) {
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

  Future<DreamTrack> uploadTrackFile({
    required List<int> bytes,
    required String filename,
    required String title,
    required String artistName,
    required String albumTitle,
    required String genreSlug,
    required String visibility,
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
      );
      await refreshAll();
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
    await refreshAll();
    if (activeRoom != null) {
      await syncActiveRoom();
    }
  }

  Future<void> deleteUploadedTrack(String trackId) async {
    if (currentTrack?.id == trackId) {
      await audioPlayer.stop();
      currentTrack = null;
      isPlaying = false;
    }
    await api.deleteUploadedTrack(trackId);
    await refreshAll();
  }

  Future<String> downloadTrackToDevice(DreamTrack track) async {
    final bytes = await api.downloadTrackBytes(track.id);
    final filename = track.originalFilename.isNotEmpty
        ? track.originalFilename
        : '${track.title}.mp3';
    final savedPath = await saveDownloadedAudioFile(
      bytes: bytes,
      filename: filename,
      mimeType: track.mimeType,
    );
    await api.setTrackDownloaded(track.id, true);
    await refreshAll();
    return savedPath;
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
      await refreshAll();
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
      await refreshAll();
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
      await refreshAll();
    }
  }

  Future<void> unfollowArtist(String artistId) async {
    if (isConnected) {
      await api.setArtistFollowed(artistId, false);
      await refreshAll();
    }
  }

  Future<void> updateSearch(String query) async {
    searchQuery = query;
    if (query.trim().isEmpty) {
      searchTracks = const [];
      globalSearchTracks = const [];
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
      if (isJamendoConfigured) {
        try {
          final globalRes = await api.getGlobalCatalog(query: query);
          globalSearchTracks = globalRes.items;
        } catch (_) {}
      }
      notifyListeners();
    } catch (_) {}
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

  Future<void> createPlaylist(String title) async {
    if (title.trim().isEmpty) return;
    if (isConnected) {
      await api.createPlaylist(title.trim());
      await refreshAll();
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

  Future<DreamListeningRoom> createAndJoinRoom(String name) async {
    isRoomBusy = true;
    notifyListeners();
    try {
      final room = await api.createRoom(name);
      await _applySyncedRoomState(room, forceSync: true);
      availableRooms = await api.listRooms();
      _startRoomPolling();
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
      return room;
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
    _cancelSleepTimerCountdown();
    _posSub?.cancel();
    _durSub?.cancel();
    _playingSub?.cancel();
    positionMsNotifier.dispose();
    audioPlayer.dispose();
    super.dispose();
  }
}
