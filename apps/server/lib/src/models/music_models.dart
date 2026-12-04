/// Domain models and JSON serializers for the Dream Music API server.
class UserProfile {
  const UserProfile({
    required this.id,
    required this.email,
    required this.handle,
    required this.displayName,
    required this.avatarUrl,
    required this.planTier,
    required this.playlistCount,
    required this.likedTrackCount,
    required this.followingCount,
    required this.audioQuality,
    required this.sleepTimerMinutes,
  });

  final String id;
  final String email;
  final String handle;
  final String displayName;
  final String avatarUrl;
  final String planTier;
  final int playlistCount;
  final int likedTrackCount;
  final int followingCount;
  final String audioQuality;
  final int sleepTimerMinutes;

  Map<String, dynamic> toJson() => {
        'id': id,
        'email': email,
        'handle': handle,
        'displayName': displayName,
        'avatarUrl': avatarUrl,
        'stats': {
          'playlistCount': playlistCount,
          'likedTrackCount': likedTrackCount,
          'followingCount': followingCount,
        },
        'subscription': {
          'tier': planTier,
          'badge': 'Dream.plus',
          'isAdFree': planTier == 'plus',
          'maxQuality': planTier == 'plus' ? 'lossless' : 'high',
        },
        'settings': {
          'audioQuality': audioQuality,
          'sleepTimerMinutes': sleepTimerMinutes,
          'sleepTimerActive': sleepTimerMinutes > 0,
        },
      };
}

class MoodChip {
  const MoodChip({
    required this.id,
    required this.slug,
    required this.label,
    required this.active,
  });

  final String id;
  final String slug;
  final String label;
  final bool active;

  Map<String, dynamic> toJson() => {
        'id': slug,
        'label': label,
        'active': active,
      };
}

class GenreItem {
  const GenreItem({
    required this.slug,
    required this.name,
    required this.subtitle,
    required this.accentColor,
    required this.indexLabel,
  });

  final String slug;
  final String name;
  final String subtitle;
  final String accentColor;
  final String indexLabel;

  Map<String, dynamic> toJson() => {
        'slug': slug,
        'name': name,
        'subtitle': subtitle,
        'accentColor': accentColor,
        'indexLabel': indexLabel,
      };
}

class LyricLine {
  const LyricLine({required this.timeMs, required this.line});

  final int timeMs;
  final String line;

  Map<String, dynamic> toJson() => {'timeMs': timeMs, 'line': line};
}

class TrackItem {
  const TrackItem({
    required this.id,
    required this.title,
    required this.artistId,
    required this.artistName,
    required this.albumTitle,
    required this.durationMs,
    required this.coverUrl,
    required this.genreSlug,
    required this.moodTags,
    required this.playCount,
    required this.isLiked,
    required this.isDownloaded,
    required this.lyrics,
  });

  final String id;
  final String title;
  final String artistId;
  final String artistName;
  final String albumTitle;
  final int durationMs;
  final String coverUrl;
  final String genreSlug;
  final List<String> moodTags;
  final int playCount;
  final bool isLiked;
  final bool isDownloaded;
  final List<LyricLine> lyrics;

  TrackItem copyWith({
    bool? isLiked,
    bool? isDownloaded,
    int? playCount,
  }) =>
      TrackItem(
        id: id,
        title: title,
        artistId: artistId,
        artistName: artistName,
        albumTitle: albumTitle,
        durationMs: durationMs,
        coverUrl: coverUrl,
        genreSlug: genreSlug,
        moodTags: moodTags,
        playCount: playCount ?? this.playCount,
        isLiked: isLiked ?? this.isLiked,
        isDownloaded: isDownloaded ?? this.isDownloaded,
        lyrics: lyrics,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'artistId': artistId,
        'artistName': artistName,
        'albumTitle': albumTitle,
        'durationMs': durationMs,
        'coverUrl': coverUrl,
        'genreSlug': genreSlug,
        'moodTags': moodTags,
        'playCount': playCount,
        'isLiked': isLiked,
        'isDownloaded': isDownloaded,
      };
}

class PlaylistItem {
  const PlaylistItem({
    required this.id,
    required this.ownerId,
    required this.curatorName,
    required this.title,
    required this.description,
    required this.coverUrl,
    required this.badgeLabel,
    required this.genreLabel,
    required this.trackCount,
    required this.isEditorial,
    required this.isDownloaded,
    required this.moodSlug,
    this.tracks = const [],
  });

  final String id;
  final String ownerId;
  final String curatorName;
  final String title;
  final String description;
  final String coverUrl;
  final String badgeLabel;
  final String genreLabel;
  final int trackCount;
  final bool isEditorial;
  final bool isDownloaded;
  final String moodSlug;
  final List<TrackItem> tracks;

  Map<String, dynamic> toJson({bool includeTracks = false}) => {
        'id': id,
        'ownerId': ownerId,
        'curator': curatorName,
        'title': title,
        'description': description,
        'coverUrl': coverUrl,
        'badge': badgeLabel,
        'genreLabel': genreLabel,
        'trackCount': trackCount,
        'isEditorial': isEditorial,
        'isDownloaded': isDownloaded,
        'moodSlug': moodSlug,
        if (includeTracks) 'tracks': tracks.map((t) => t.toJson()).toList(),
      };
}

class SearchHistoryItem {
  const SearchHistoryItem({
    required this.id,
    required this.targetType,
    required this.targetId,
    required this.title,
    required this.subtitle,
    required this.coverUrl,
  });

  final String id;
  final String targetType;
  final String targetId;
  final String title;
  final String subtitle;
  final String coverUrl;

  Map<String, dynamic> toJson() => {
        'id': id,
        'targetType': targetType,
        'targetId': targetId,
        'title': title,
        'subtitle': subtitle,
        'coverUrl': coverUrl,
      };
}

class DiscoverPayload {
  const DiscoverPayload({
    required this.moods,
    required this.heroMix,
    required this.tasteMatches,
    required this.featuredTracks,
  });

  final List<MoodChip> moods;
  final PlaylistItem heroMix;
  final List<PlaylistItem> tasteMatches;
  final List<TrackItem> featuredTracks;

  Map<String, dynamic> toJson() => {
        'moods': moods.map((m) => m.toJson()).toList(),
        'heroMix': {
          'id': heroMix.id,
          'tag': heroMix.badgeLabel,
          'title': heroMix.title,
          'subtitle': heroMix.description,
          'coverUrl': heroMix.coverUrl,
          'targetType': 'playlist',
          'targetId': heroMix.id,
        },
        'tasteMatches': tasteMatches.map((p) => p.toJson()).toList(),
        'featuredTracks': featuredTracks.map((t) => t.toJson()).toList(),
      };
}

class LibraryOverview {
  const LibraryOverview({
    required this.likedCount,
    required this.downloadedCount,
    required this.playlists,
    required this.likedTracks,
    required this.downloadedTracks,
  });

  final int likedCount;
  final int downloadedCount;
  final List<PlaylistItem> playlists;
  final List<TrackItem> likedTracks;
  final List<TrackItem> downloadedTracks;

  Map<String, dynamic> toJson() => {
        'likedCount': likedCount,
        'downloadedCount': downloadedCount,
        'playlists': playlists.map((p) => p.toJson()).toList(),
        'likedTracks': likedTracks.map((t) => t.toJson()).toList(),
        'downloadedTracks': downloadedTracks.map((t) => t.toJson()).toList(),
      };
}
