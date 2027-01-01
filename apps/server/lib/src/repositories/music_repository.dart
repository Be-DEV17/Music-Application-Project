import '../models/music_models.dart';

class AuthRecord {
  const AuthRecord({
    required this.user,
    required this.passwordHash,
  });

  final UserProfile user;
  final String passwordHash;
}

enum MutationStatus { ok, notFound, forbidden, conflict }

class PlaylistMutationResult {
  const PlaylistMutationResult({
    required this.status,
    this.playlist,
  });

  final MutationStatus status;
  final PlaylistItem? playlist;
}

class TrackMutationResult {
  const TrackMutationResult({
    required this.status,
    this.track,
  });

  final MutationStatus status;
  final TrackItem? track;
}

class PaymentOrderMutationResult {
  const PaymentOrderMutationResult({
    required this.status,
    this.order,
    this.user,
  });

  final MutationStatus status;
  final PaymentOrder? order;
  final UserProfile? user;
}

class RoomMutationResult {
  const RoomMutationResult({
    required this.status,
    this.room,
    this.errorCode,
    this.errorMessage,
  });

  final MutationStatus status;
  final ListeningRoom? room;
  final String? errorCode;
  final String? errorMessage;
}

/// Data access contract implemented by both PostgreSQL and InMemory repositories.
abstract class MusicRepository {
  // --- Auth & Account ---
  Future<AuthRecord?> findAuthByEmail(String email);
  Future<bool> isHandleTaken(String handle, {String? excludeUserId});
  Future<UserProfile> createUser({
    required String email,
    required String displayName,
    required String handle,
    required String passwordHash,
  });
  Future<UserProfile?> getUserProfile(String userId);
  Future<UserProfile?> updateUserProfile({
    required String userId,
    String? displayName,
    String? handle,
    String? avatarUrl,
  });
  Future<bool> updateUserPassword({
    required String userId,
    required String currentPasswordHash,
    required String newPasswordHash,
  });
  /// Directly replaces stored password hash (used for transparent PBKDF2 re-hash & OTP reset).
  Future<bool> setUserPasswordHash({
    required String userId,
    required String newPasswordHash,
  });
  Future<UserProfile?> setUserRole({
    required String userId,
    required String role,
  });
  Future<UserProfile?> setUserEmailVerified({
    required String userId,
    required bool verified,
  });
  Future<void> createOtpChallenge({
    required String email,
    required String purpose,
    required String codeHash,
    required DateTime expiresAt,
  });
  Future<bool> consumeOtpChallenge({
    required String email,
    required String purpose,
    required String codeHash,
  });
  Future<UserProfile?> updateUserSettings({
    required String userId,
    String? audioQuality,
    int? sleepTimerMinutes,
    bool? wifiOnlyDownload,
    bool? normalizeVolume,
  });
  Future<UserProfile?> upgradeToPlus(String userId, {String planCode = 'dream_plus_monthly'});
  Future<UserProfile?> cancelSubscription(String userId);

  // --- Account Sessions (PostgreSQL user_sessions) ---
  Future<UserSessionItem> createUserSession({
    required String userId,
    required String refreshTokenHash,
    String deviceLabel = 'Dream Client',
    required DateTime expiresAt,
  });
  Future<bool> isUserSessionActive(String refreshTokenHash);
  Future<void> revokeUserSessionByHash(String refreshTokenHash);
  Future<void> revokeAllUserSessions(String userId);
  Future<List<UserSessionItem>> listUserSessions(String userId);
  Future<PaymentOrder?> createQrPaymentOrder({
    required String userId,
    required String planCode,
    String paymentMethod = 'vietqr',
  });
  Future<PaymentOrder?> getPaymentOrder(String userId, String orderId);
  Future<PaymentOrder?> getPaymentOrderById(String orderId);
  Future<List<PaymentOrder>> listUserPaymentOrders(String userId);
  Future<List<PaymentOrder>> listAdminPaymentOrders({String? status});
  Future<PaymentOrderMutationResult> submitPaymentOrderProof({
    required String userId,
    required String orderId,
    required String reference,
    String note = '',
    String? proofImagePath,
  });
  Future<PaymentOrderMutationResult> approvePaymentOrderByAdmin({
    required String orderId,
    required String reviewerId,
    String note = '',
  });
  Future<PaymentOrderMutationResult> rejectPaymentOrderByAdmin({
    required String orderId,
    required String reviewerId,
    String note = '',
  });
  Future<PaymentOrderMutationResult> confirmPaymentOrderByWebhook({
    required String orderId,
    required int amountVnd,
    required String transId,
  });
  Future<PaymentOrderMutationResult> confirmPaymentOrder(String userId, String orderId);
  Future<PaymentOrderMutationResult> cancelPaymentOrder(String userId, String orderId);
  Future<MomoPaymentConfig> getMomoPaymentConfig();
  Future<MomoPaymentConfig> updateMomoPaymentConfig({
    String? mode,
    String? walletName,
    String? walletPhone,
    String? instructions,
    bool? hasCustomQrImage,
  });

  // --- Discover & Notifications ---
  Future<DiscoverPayload> getDiscover({
    required String userId,
    required String moodSlug,
  });
  Future<List<PlaylistItem>> getTasteMatches({
    required String userId,
    String moodSlug = 'for_you',
    int limit = 20,
    int offset = 0,
  });
  Future<List<NotificationItem>> getNotifications(String userId);
  Future<void> markNotificationsRead(String userId, {String? notificationId});

  // --- Search, Genres & Audio Recognition ---
  Future<List<GenreItem>> getGenres();
  Future<Map<String, dynamic>?> getGenreDetail(String userId, String slug);
  Future<Map<String, dynamic>> search({
    required String userId,
    required String query,
    String type = 'all',
  });
  Future<List<SearchHistoryItem>> getSearchHistory(String userId);
  Future<SearchHistoryItem> addSearchHistory({
    required String userId,
    required String targetType,
    required String targetId,
    required String title,
    required String subtitle,
    String coverUrl = '',
  });
  Future<void> deleteSearchHistoryItem(String userId, String historyId);
  Future<void> clearSearchHistory(String userId);
  Future<TrackItem?> recognizeAudioSample(String userId, {String? hint});

  // --- Catalog, Upload, Streaming, History & Player Sync ---
  Future<TrackItem?> getTrack(String? userId, String trackId);
  Future<List<TrackItem>> getUserUploadedTracks(String userId);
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
  });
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
  });
  Future<TrackMutationResult> deleteUploadedTrack(String userId, String trackId);
  Future<List<LyricLine>> getTrackLyrics(String trackId);
  Future<void> saveCachedTrackLyrics(String trackId, List<LyricLine> lyrics);
  Future<List<TrackItem>> getRadioTracks({
    required String userId,
    required String seedTrackId,
    int limit = 15,
  });
  Future<void> reportTrack({
    required String userId,
    required String trackId,
    required String reason,
  });
  Future<void> recordPlayEvent({
    required String userId,
    required String trackId,
    required int playedMs,
    required String source,
    bool skipped = false,
  });
  Future<List<ListeningHistoryEntry>> getListeningHistory(String userId, {int limit = 20});
  Future<ArtistItem?> getArtist(String userId, String artistId);
  Future<bool> setArtistFollowed(String userId, String artistId, bool followed);
  Future<AlbumItem?> getAlbum(String userId, String albumId);
  Future<PlayerStateSnapshot> getPlayerState(String userId);
  Future<PlayerStateSnapshot> savePlayerState(String userId, PlayerStateSnapshot state);

  // --- Library & Playlists ---
  Future<LibraryOverview> getLibrary({
    required String userId,
    String filterType = 'all',
    String sort = 'recent',
  });
  Future<List<TrackItem>> getLikedTracks(String userId);
  Future<bool> setTrackLiked(String userId, String trackId, bool liked);
  Future<List<TrackItem>> getDownloadedTracks(String userId);
  Future<bool> setTrackDownloaded(String userId, String trackId, bool downloaded);

  Future<PlaylistItem?> getPlaylist(String userId, String playlistId);
  Future<PlaylistItem> createPlaylist({
    required String userId,
    required String title,
    String description = '',
    bool isPublic = false,
  });
  Future<PlaylistMutationResult> updatePlaylist({
    required String userId,
    required String playlistId,
    String? title,
    String? description,
    bool? isPublic,
  });
  Future<PlaylistMutationResult> addTrackToPlaylist({
    required String userId,
    required String playlistId,
    required String trackId,
  });
  Future<PlaylistMutationResult> removeTrackFromPlaylist({
    required String userId,
    required String playlistId,
    required String trackId,
  });
  Future<PlaylistMutationResult> reorderPlaylistTracks({
    required String userId,
    required String playlistId,
    required List<String> trackIds,
  });
  Future<PlaylistMutationResult> downloadPlaylist({
    required String userId,
    required String playlistId,
  });
  Future<MutationStatus> deletePlaylist(String userId, String playlistId);

  // --- User Profiles & Listen Together Groups ---
  Future<PublicUserProfileView?> getPublicUserProfile(
    String viewerUserId,
    String targetUserId,
  );
  Future<List<ListeningRoom>> listListeningRooms(String userId);
  Future<ListeningRoom> createListeningRoom({
    required String userId,
    required String name,
  });
  Future<RoomMutationResult> joinListeningRoom({
    required String userId,
    String? roomId,
    String? code,
  });
  Future<RoomMutationResult> getListeningRoom({
    required String userId,
    required String roomId,
  });
  Future<RoomMutationResult> leaveListeningRoom({
    required String userId,
    required String roomId,
  });
  Future<RoomMutationResult> enqueueTrackInRoom({
    required String userId,
    required String roomId,
    required String trackId,
  });
  Future<RoomMutationResult> updateRoomPlayback({
    required String userId,
    required String roomId,
    String? trackId,
    bool? isPlaying,
    int? positionMs,
  });
  Future<RoomMutationResult> sendRoomMessage({
    required String userId,
    required String roomId,
    required String message,
  });
  Future<RoomMutationResult> updateListeningRoom({
    required String userId,
    required String roomId,
    String? name,
    bool? allowMemberControl,
    String? newHostUserId,
  });
  Future<RoomMutationResult> deleteListeningRoom({
    required String userId,
    required String roomId,
  });

  // --- Admin Analytics Dashboard ---
  Future<AdminDashboardStats> getAdminDashboardStats();

  // --- Dream Wrapped / User Listening Insights ---
  Future<UserListeningInsights> getUserListeningInsights(
    String userId, {
    int days = 30,
  });

  // --- User Wallpapers & Personalization Sync (Full CRUD) ---
  Future<UserWallpapersPayload> getUserWallpapers(String userId);
  Future<UserWallpaperItem?> getWallpaperById(String wallpaperId);
  Future<UserWallpaperItem> createUserWallpaper({
    required String wallpaperId,
    required String userId,
    required String name,
    required String mediaType,
    required String mimeType,
    required String filePath,
    required int fileSizeBytes,
  });
  Future<UserWallpaperItem?> renameUserWallpaper({
    required String userId,
    required String wallpaperId,
    required String name,
  });
  Future<UserWallpaperItem?> deleteUserWallpaper({
    required String userId,
    required String wallpaperId,
  });
  Future<List<UserWallpaperItem>> clearUserWallpapers(String userId);
  Future<UserWallpaperSettings> updateUserWallpaperSettings({
    required String userId,
    String? activeWallpaperId,
    String? tone,
    String? fitMode,
    bool? motionEnabled,
    double? dimOpacity,
    double? blurSigma,
    double? glassOpacity,
  });

  // External catalog database sync (Spotify / Jamendo)
  Future<void> upsertExternalTracks(List<TrackItem> tracks);
  Future<List<TrackItem>> searchExternalTracks({
    required String query,
    String? sourceType,
    String? genreSlug,
    int limit = 20,
  });
  Future<List<TrackItem>> getExternalTracks({
    String? sourceType,
    String? genreSlug,
    int limit = 20,
  });
}
