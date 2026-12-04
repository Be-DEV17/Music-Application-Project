import '../models/music_models.dart';

class AuthRecord {
  const AuthRecord({
    required this.user,
    required this.passwordHash,
  });

  final UserProfile user;
  final String passwordHash;
}

/// Data access contract implemented by both PostgreSQL and InMemory repositories.
abstract class MusicRepository {
  Future<AuthRecord?> findAuthByEmail(String email);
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
  Future<UserProfile?> updateUserSettings({
    required String userId,
    String? audioQuality,
    int? sleepTimerMinutes,
  });
  Future<UserProfile?> upgradeToPlus(String userId);

  Future<DiscoverPayload> getDiscover({
    required String userId,
    required String moodSlug,
  });
  Future<List<GenreItem>> getGenres();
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

  Future<TrackItem?> getTrack(String userId, String trackId);
  Future<List<LyricLine>> getTrackLyrics(String trackId);
  Future<void> recordPlayEvent({
    required String userId,
    required String trackId,
    required int playedMs,
    required String source,
  });

  Future<LibraryOverview> getLibrary({
    required String userId,
    String filterType = 'all',
    String sort = 'recent',
  });
  Future<List<TrackItem>> getLikedTracks(String userId);
  Future<void> setTrackLiked(String userId, String trackId, bool liked);
  Future<List<TrackItem>> getDownloadedTracks(String userId);
  Future<void> setTrackDownloaded(String userId, String trackId, bool downloaded);

  Future<PlaylistItem?> getPlaylist(String userId, String playlistId);
  Future<PlaylistItem> createPlaylist({
    required String userId,
    required String title,
    String description = '',
  });
  Future<PlaylistItem?> addTrackToPlaylist({
    required String userId,
    required String playlistId,
    required String trackId,
  });
  Future<bool> deletePlaylist(String userId, String playlistId);
}
