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
    this.wifiOnlyDownload = true,
    this.normalizeVolume = true,
    this.role = 'user',
    this.emailVerified = false,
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
  final bool wifiOnlyDownload;
  final bool normalizeVolume;
  final String role;
  final bool emailVerified;

  bool get isAdmin => role == 'admin';

  Map<String, dynamic> toJson() => {
        'id': id,
        'email': email,
        'handle': handle,
        'displayName': displayName,
        'avatarUrl': avatarUrl,
        'role': role,
        'isAdmin': isAdmin,
        'emailVerified': emailVerified,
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
          'wifiOnlyDownload': wifiOnlyDownload,
          'normalizeVolume': normalizeVolume,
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

  /// Parses either `[mm:ss.xx] line` LRC format or plain line-by-line lyrics.
  static List<LyricLine> parseLyricsText(String raw, {int defaultStepMs = 4000}) {
    final lrcRegex = RegExp(r'^\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]\s*(.*)$');
    final lines = raw
        .split(RegExp(r'\r?\n'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty);
    final result = <LyricLine>[];
    var fallbackTime = 0;
    for (final rawLine in lines) {
      final match = lrcRegex.firstMatch(rawLine);
      if (match != null) {
        final min = int.tryParse(match.group(1) ?? '0') ?? 0;
        final sec = int.tryParse(match.group(2) ?? '0') ?? 0;
        final fracRaw = match.group(3) ?? '0';
        final millis = fracRaw.length == 3
            ? (int.tryParse(fracRaw) ?? 0)
            : (int.tryParse(fracRaw.padRight(2, '0')) ?? 0) * 10;
        final text = (match.group(4) ?? '').trim();
        if (text.isNotEmpty) {
          result.add(
            LyricLine(timeMs: min * 60000 + sec * 1000 + millis, line: text),
          );
        }
      } else {
        result.add(LyricLine(timeMs: fallbackTime, line: rawLine));
        fallbackTime += defaultStepMs;
      }
    }
    result.sort((a, b) => a.timeMs.compareTo(b.timeMs));
    return result;
  }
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
    this.albumId = '',
    this.ownerUserId = '',
    this.filePath = '',
    this.originalFilename = '',
    this.mimeType = 'audio/mpeg',
    this.fileSizeBytes = 0,
    this.visibility = 'private',
    this.createdAt = '',
    this.downloadCount = 0,
    this.skipCount = 0,
    this.sourceType = 'upload',
    this.externalStreamUrl = '',
    this.externalUrl = '',
  });

  final String id;
  final String ownerUserId;
  final String title;
  final String artistId;
  final String artistName;
  final String albumId;
  final String albumTitle;
  final int durationMs;
  final String filePath;
  final String originalFilename;
  final String mimeType;
  final int fileSizeBytes;
  final String visibility;
  final String createdAt;
  final String coverUrl;
  final String genreSlug;
  final List<String> moodTags;
  final int playCount;
  final int downloadCount;
  final int skipCount;
  final bool isLiked;
  final bool isDownloaded;
  final List<LyricLine> lyrics;
  final String sourceType;
  final String externalStreamUrl;
  final String externalUrl;

  TrackItem copyWith({
    String? title,
    String? artistName,
    String? albumTitle,
    String? genreSlug,
    List<String>? moodTags,
    String? visibility,
    bool? isLiked,
    bool? isDownloaded,
    int? playCount,
    int? downloadCount,
    int? skipCount,
    String? coverUrl,
    List<LyricLine>? lyrics,
  }) =>
      TrackItem(
        id: id,
        ownerUserId: ownerUserId,
        title: title ?? this.title,
        artistId: artistId,
        artistName: artistName ?? this.artistName,
        albumId: albumId,
        albumTitle: albumTitle ?? this.albumTitle,
        durationMs: durationMs,
        filePath: filePath,
        originalFilename: originalFilename,
        mimeType: mimeType,
        fileSizeBytes: fileSizeBytes,
        visibility: visibility ?? this.visibility,
        createdAt: createdAt,
        coverUrl: coverUrl ?? this.coverUrl,
        genreSlug: genreSlug ?? this.genreSlug,
        moodTags: moodTags ?? this.moodTags,
        playCount: playCount ?? this.playCount,
        downloadCount: downloadCount ?? this.downloadCount,
        skipCount: skipCount ?? this.skipCount,
        isLiked: isLiked ?? this.isLiked,
        isDownloaded: isDownloaded ?? this.isDownloaded,
        lyrics: lyrics ?? this.lyrics,
        sourceType: sourceType,
        externalStreamUrl: externalStreamUrl,
        externalUrl: externalUrl,
      );

  Map<String, dynamic> toJson({String? viewerUserId}) => {
        'id': id,
        'ownerUserId': ownerUserId,
        'isOwner': viewerUserId != null && ownerUserId == viewerUserId,
        'title': title,
        'artistId': artistId,
        'artistName': artistName,
        'albumId': albumId,
        'albumTitle': albumTitle,
        'durationMs': durationMs,
        'originalFilename': originalFilename,
        'mimeType': mimeType,
        'fileSizeBytes': fileSizeBytes,
        'visibility': visibility,
        'createdAt': createdAt,
        'coverUrl': coverUrl,
        'genreSlug': genreSlug,
        'moodTags': moodTags,
        'playCount': playCount,
        'downloadCount': downloadCount,
        'skipCount': skipCount,
        'isLiked': isLiked,
        'isDownloaded': isDownloaded,
        'sourceType': sourceType,
        'externalStreamUrl': externalStreamUrl,
        'externalUrl': externalUrl,
      };
}

class UserSessionItem {
  const UserSessionItem({
    required this.id,
    required this.userId,
    required this.deviceLabel,
    required this.revoked,
    required this.expiresAt,
    required this.createdAt,
  });

  final String id;
  final String userId;
  final String deviceLabel;
  final bool revoked;
  final String expiresAt;
  final String createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'userId': userId,
        'deviceLabel': deviceLabel,
        'revoked': revoked,
        'expiresAt': expiresAt,
        'createdAt': createdAt,
      };
}

class ArtistItem {
  const ArtistItem({
    required this.id,
    required this.name,
    required this.slug,
    required this.avatarUrl,
    required this.verified,
    this.isFollowing = false,
    this.topTracks = const [],
    this.albums = const [],
  });

  final String id;
  final String name;
  final String slug;
  final String avatarUrl;
  final bool verified;
  final bool isFollowing;
  final List<TrackItem> topTracks;
  final List<AlbumItem> albums;

  Map<String, dynamic> toJson({bool includeDetails = false}) => {
        'id': id,
        'name': name,
        'slug': slug,
        'avatarUrl': avatarUrl,
        'verified': verified,
        'isFollowing': isFollowing,
        if (includeDetails) 'topTracks': topTracks.map((t) => t.toJson()).toList(),
        if (includeDetails) 'albums': albums.map((a) => a.toJson()).toList(),
      };
}

class AlbumItem {
  const AlbumItem({
    required this.id,
    required this.artistId,
    required this.artistName,
    required this.title,
    required this.coverUrl,
    required this.releaseDate,
    required this.albumType,
    this.tracks = const [],
  });

  final String id;
  final String artistId;
  final String artistName;
  final String title;
  final String coverUrl;
  final String releaseDate;
  final String albumType;
  final List<TrackItem> tracks;

  Map<String, dynamic> toJson({bool includeTracks = false}) => {
        'id': id,
        'artistId': artistId,
        'artistName': artistName,
        'title': title,
        'coverUrl': coverUrl,
        'releaseDate': releaseDate,
        'albumType': albumType,
        if (includeTracks) 'tracks': tracks.map((t) => t.toJson()).toList(),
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
    this.isPublic = true,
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
  final bool isPublic;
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
        'isPublic': isPublic,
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

class NotificationItem {
  const NotificationItem({
    required this.id,
    required this.title,
    required this.body,
    required this.unread,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String body;
  final bool unread;
  final String createdAt;

  NotificationItem copyWith({bool? unread}) => NotificationItem(
        id: id,
        title: title,
        body: body,
        unread: unread ?? this.unread,
        createdAt: createdAt,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'body': body,
        'unread': unread,
        'createdAt': createdAt,
      };
}

class PlayerStateSnapshot {
  const PlayerStateSnapshot({
    required this.currentTrackId,
    required this.positionMs,
    required this.isPlaying,
    required this.queueTrackIds,
  });

  final String? currentTrackId;
  final int positionMs;
  final bool isPlaying;
  final List<String> queueTrackIds;

  Map<String, dynamic> toJson() => {
        'currentTrackId': currentTrackId,
        'positionMs': positionMs,
        'isPlaying': isPlaying,
        'queueTrackIds': queueTrackIds,
      };
}

class ListeningHistoryEntry {
  const ListeningHistoryEntry({
    required this.track,
    required this.playedMs,
    required this.source,
    required this.playedAt,
  });

  final TrackItem track;
  final int playedMs;
  final String source;
  final String playedAt;

  Map<String, dynamic> toJson() => {
        'track': track.toJson(),
        'playedMs': playedMs,
        'source': source,
        'playedAt': playedAt,
      };
}

class DiscoverPayload {
  const DiscoverPayload({
    required this.moods,
    this.heroMix,
    required this.tasteMatches,
    required this.featuredTracks,
    this.recentlyPlayed = const [],
    this.recommendedTracks = const [],
    this.topDownloadedTracks = const [],
    this.trendingPublicTracks = const [],
  });

  final List<MoodChip> moods;
  final PlaylistItem? heroMix;
  final List<PlaylistItem> tasteMatches;
  final List<TrackItem> featuredTracks;
  final List<TrackItem> recentlyPlayed;
  final List<TrackItem> recommendedTracks;
  final List<TrackItem> topDownloadedTracks;
  final List<TrackItem> trendingPublicTracks;

  Map<String, dynamic> toJson({String? viewerUserId}) => {
        'moods': moods.map((m) => m.toJson()).toList(),
        'heroMix': heroMix == null
            ? null
            : {
                'id': heroMix!.id,
                'tag': heroMix!.badgeLabel,
                'title': heroMix!.title,
                'subtitle': heroMix!.description,
                'coverUrl': heroMix!.coverUrl,
                'targetType': 'playlist',
                'targetId': heroMix!.id,
              },
        'tasteMatches': tasteMatches.map((p) => p.toJson()).toList(),
        'featuredTracks':
            featuredTracks.map((t) => t.toJson(viewerUserId: viewerUserId)).toList(),
        'recentlyPlayed':
            recentlyPlayed.map((t) => t.toJson(viewerUserId: viewerUserId)).toList(),
        'recommendedTracks':
            recommendedTracks.map((t) => t.toJson(viewerUserId: viewerUserId)).toList(),
        'topDownloadedTracks':
            topDownloadedTracks.map((t) => t.toJson(viewerUserId: viewerUserId)).toList(),
        'trendingPublicTracks':
            trendingPublicTracks.map((t) => t.toJson(viewerUserId: viewerUserId)).toList(),
      };
}

class LibraryOverview {
  const LibraryOverview({
    required this.likedCount,
    required this.downloadedCount,
    required this.playlists,
    required this.likedTracks,
    required this.downloadedTracks,
    this.followedArtists = const [],
    this.albums = const [],
  });

  final int likedCount;
  final int downloadedCount;
  final List<PlaylistItem> playlists;
  final List<TrackItem> likedTracks;
  final List<TrackItem> downloadedTracks;
  final List<ArtistItem> followedArtists;
  final List<AlbumItem> albums;

  Map<String, dynamic> toJson() => {
        'likedCount': likedCount,
        'downloadedCount': downloadedCount,
        'playlists': playlists.map((p) => p.toJson()).toList(),
        'likedTracks': likedTracks.map((t) => t.toJson()).toList(),
        'downloadedTracks': downloadedTracks.map((t) => t.toJson()).toList(),
        'artists': followedArtists.map((a) => a.toJson()).toList(),
        'albums': albums.map((a) => a.toJson()).toList(),
      };
}

class SubscriptionPlanItem {
  const SubscriptionPlanItem({
    required this.code,
    required this.name,
    required this.priceVnd,
    required this.interval,
    required this.badge,
    required this.features,
  });

  final String code;
  final String name;
  final int priceVnd;
  final String interval;
  final String badge;
  final List<String> features;

  Map<String, dynamic> toJson() => {
        'code': code,
        'name': name,
        'priceVnd': priceVnd,
        'interval': interval,
        'badge': badge,
        'features': features,
      };
}

class PaymentOrder {
  const PaymentOrder({
    required this.id,
    required this.userId,
    required this.planCode,
    required this.planName,
    required this.amountVnd,
    required this.paymentMethod,
    required this.qrPayload,
    required this.bankName,
    required this.accountNumber,
    required this.accountName,
    required this.transferContent,
    required this.status,
    required this.expiresAt,
    this.paidAt,
    this.proofReference = '',
    this.proofNote = '',
    this.proofImagePath = '',
    this.reviewedBy = '',
    this.reviewedAt,
    this.reviewNote = '',
    this.userEmail = '',
    this.userDisplayName = '',
  });

  final String id;
  final String userId;
  final String planCode;
  final String planName;
  final int amountVnd;
  final String paymentMethod;
  final String qrPayload;
  final String bankName;
  final String accountNumber;
  final String accountName;
  final String transferContent;
  final String status;
  final String expiresAt;
  final String? paidAt;
  final String proofReference;
  final String proofNote;
  final String proofImagePath;
  final String reviewedBy;
  final String? reviewedAt;
  final String reviewNote;
  final String userEmail;
  final String userDisplayName;

  PaymentOrder copyWith({
    String? status,
    String? paidAt,
    String? proofReference,
    String? proofNote,
    String? proofImagePath,
    String? reviewedBy,
    String? reviewedAt,
    String? reviewNote,
    String? userEmail,
    String? userDisplayName,
    String? qrPayload,
    String? bankName,
    String? accountNumber,
    String? accountName,
    String? transferContent,
  }) =>
      PaymentOrder(
        id: id,
        userId: userId,
        planCode: planCode,
        planName: planName,
        amountVnd: amountVnd,
        paymentMethod: paymentMethod,
        qrPayload: qrPayload ?? this.qrPayload,
        bankName: bankName ?? this.bankName,
        accountNumber: accountNumber ?? this.accountNumber,
        accountName: accountName ?? this.accountName,
        transferContent: transferContent ?? this.transferContent,
        status: status ?? this.status,
        expiresAt: expiresAt,
        paidAt: paidAt ?? this.paidAt,
        proofReference: proofReference ?? this.proofReference,
        proofNote: proofNote ?? this.proofNote,
        proofImagePath: proofImagePath ?? this.proofImagePath,
        reviewedBy: reviewedBy ?? this.reviewedBy,
        reviewedAt: reviewedAt ?? this.reviewedAt,
        reviewNote: reviewNote ?? this.reviewNote,
        userEmail: userEmail ?? this.userEmail,
        userDisplayName: userDisplayName ?? this.userDisplayName,
      );

  Map<String, dynamic> toJson({String? origin}) => {
        'id': id,
        'userId': userId,
        'planCode': planCode,
        'planName': planName,
        'amountVnd': amountVnd,
        'paymentMethod': paymentMethod,
        'qrPayload': qrPayload,
        'bankName': bankName,
        'accountNumber': accountNumber,
        'accountName': accountName,
        'transferContent': transferContent,
        'status': status,
        'expiresAt': expiresAt,
        'paidAt': paidAt,
        'proofReference': proofReference,
        'proofNote': proofNote,
        'hasProofImage': proofImagePath.isNotEmpty,
        'proofImageUrl': (proofImagePath.isNotEmpty && origin != null)
            ? '$origin/api/v1/subscriptions/qr-orders/$id/proof'
            : '',
        'reviewedBy': reviewedBy,
        'reviewedAt': reviewedAt,
        'reviewNote': reviewNote,
        if (userEmail.isNotEmpty) 'userEmail': userEmail,
        if (userDisplayName.isNotEmpty) 'userDisplayName': userDisplayName,
      };
}

class MomoPaymentConfig {
  const MomoPaymentConfig({
    this.mode = 'personal_qr',
    this.walletName = 'DREAM MUSIC',
    this.walletPhone = '0900000000',
    this.instructions =
        'Mở ứng dụng MoMo -> Quét mã QR -> Nhập đúng số tiền và nội dung chuyển khoản -> Bấm "Tôi đã chuyển khoản".',
    this.hasCustomQrImage = false,
    this.updatedAt = '',
  });

  final String mode; // 'personal_qr' | 'business_ipn'
  final String walletName;
  final String walletPhone;
  final String instructions;
  final bool hasCustomQrImage;
  final String updatedAt;

  MomoPaymentConfig copyWith({
    String? mode,
    String? walletName,
    String? walletPhone,
    String? instructions,
    bool? hasCustomQrImage,
    String? updatedAt,
  }) =>
      MomoPaymentConfig(
        mode: mode ?? this.mode,
        walletName: walletName ?? this.walletName,
        walletPhone: walletPhone ?? this.walletPhone,
        instructions: instructions ?? this.instructions,
        hasCustomQrImage: hasCustomQrImage ?? this.hasCustomQrImage,
        updatedAt: updatedAt ?? this.updatedAt,
      );

  Map<String, dynamic> toJson({required String origin, bool hasQrImage = false}) => {
        'mode': mode,
        'walletName': walletName,
        'walletPhone': walletPhone,
        'instructions': instructions,
        'hasCustomQrImage': hasCustomQrImage,
        'hasQrImage': hasCustomQrImage || hasQrImage,
        'qrImageUrl': (hasCustomQrImage || hasQrImage)
            ? '$origin/api/v1/subscriptions/momo-qr${updatedAt.isNotEmpty ? '?v=${Uri.encodeComponent(updatedAt)}' : ''}'
            : '',
        'updatedAt': updatedAt,
      };
}

class PublicUserProfileView {
  const PublicUserProfileView({
    required this.userId,
    required this.displayName,
    required this.handle,
    required this.avatarUrl,
    required this.planTier,
    required this.isSelf,
    required this.tracks,
  });

  final String userId;
  final String displayName;
  final String handle;
  final String avatarUrl;
  final String planTier;
  final bool isSelf;
  final List<TrackItem> tracks;

  Map<String, dynamic> toJson({String? viewerUserId}) => {
        'userId': userId,
        'displayName': displayName,
        'handle': handle,
        'avatarUrl': avatarUrl,
        'planTier': planTier,
        'isSelf': isSelf,
        'publicTrackCount': tracks.where((t) => t.visibility == 'public').length,
        'tracks': tracks.map((t) => t.toJson(viewerUserId: viewerUserId)).toList(),
      };
}

class ListeningRoomMember {
  const ListeningRoomMember({
    required this.userId,
    required this.displayName,
    required this.handle,
    required this.avatarUrl,
    required this.isHost,
    required this.publicTrackCount,
  });

  final String userId;
  final String displayName;
  final String handle;
  final String avatarUrl;
  final bool isHost;
  final int publicTrackCount;

  Map<String, dynamic> toJson() => {
        'userId': userId,
        'displayName': displayName,
        'handle': handle,
        'avatarUrl': avatarUrl,
        'isHost': isHost,
        'publicTrackCount': publicTrackCount,
      };
}

class ListeningRoomMessage {
  const ListeningRoomMessage({
    required this.id,
    required this.userId,
    required this.displayName,
    required this.message,
    required this.createdAt,
  });

  final String id;
  final String userId;
  final String displayName;
  final String message;
  final String createdAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'userId': userId,
        'displayName': displayName,
        'message': message,
        'createdAt': createdAt,
      };
}

class ListeningRoom {
  const ListeningRoom({
    required this.id,
    required this.code,
    required this.name,
    required this.hostUserId,
    required this.hostDisplayName,
    required this.isActive,
    required this.isPlaying,
    required this.positionMs,
    required this.updatedAt,
    required this.currentTrack,
    required this.queue,
    required this.members,
    required this.messages,
    this.availableTracks = const [],
    this.isJoined = false,
    this.allowMemberControl = false,
  });

  final String id;
  final String code;
  final String name;
  final String hostUserId;
  final String hostDisplayName;
  final bool isActive;
  final bool isPlaying;
  final int positionMs;
  final String updatedAt;
  final TrackItem? currentTrack;
  final List<TrackItem> queue;
  final List<ListeningRoomMember> members;
  final List<ListeningRoomMessage> messages;
  final List<TrackItem> availableTracks;
  final bool isJoined;
  final bool allowMemberControl;

  Map<String, dynamic> toJson({String? viewerUserId}) => {
        'id': id,
        'code': code,
        'name': name,
        'hostUserId': hostUserId,
        'hostDisplayName': hostDisplayName,
        'isActive': isActive,
        'isJoined': isJoined,
        'allowMemberControl': allowMemberControl,
        'isPlaying': isPlaying,
        'positionMs': positionMs,
        'updatedAt': updatedAt,
        'memberCount': members.length,
        'currentTrack': currentTrack?.toJson(viewerUserId: viewerUserId),
        'queue': queue.map((t) => t.toJson(viewerUserId: viewerUserId)).toList(),
        'availableTracks':
            availableTracks.map((t) => t.toJson(viewerUserId: viewerUserId)).toList(),
        'members': members.map((m) => m.toJson()).toList(),
        'messages': messages.map((m) => m.toJson()).toList(),
      };
}

class TopArtistStat {
  const TopArtistStat({
    required this.artistName,
    required this.playCount,
  });

  final String artistName;
  final int playCount;

  Map<String, dynamic> toJson() => {
        'artistName': artistName,
        'playCount': playCount,
      };
}

class UserListeningInsights {
  const UserListeningInsights({
    required this.periodDays,
    required this.totalPlays,
    required this.totalMinutes,
    required this.uniqueTracksCount,
    required this.topGenre,
    required this.peakHour,
    required this.peakHourLabel,
    required this.likedCount,
    required this.downloadedCount,
    required this.topArtists,
    required this.topTracks,
  });

  final int periodDays;
  final int totalPlays;
  final int totalMinutes;
  final int uniqueTracksCount;
  final String topGenre;
  final int peakHour;
  final String peakHourLabel;
  final int likedCount;
  final int downloadedCount;
  final List<TopArtistStat> topArtists;
  final List<TrackItem> topTracks;

  static String formatPeakHourLabel(int hour) {
    if (hour >= 5 && hour < 11) return 'Buổi sáng (${hour}h)';
    if (hour >= 11 && hour < 14) return 'Giờ trưa (${hour}h)';
    if (hour >= 14 && hour < 18) return 'Buổi chiều (${hour}h)';
    if (hour >= 18 && hour < 22) return 'Buổi tối (${hour}h)';
    return 'Đêm khuya (${hour}h)';
  }

  Map<String, dynamic> toJson({String? viewerUserId}) => {
        'periodDays': periodDays,
        'totalPlays': totalPlays,
        'totalMinutes': totalMinutes,
        'uniqueTracksCount': uniqueTracksCount,
        'topGenre': topGenre,
        'peakHour': peakHour,
        'peakHourLabel': peakHourLabel,
        'likedCount': likedCount,
        'downloadedCount': downloadedCount,
        'topArtists': topArtists.map((a) => a.toJson()).toList(),
        'topTracks': topTracks.map((t) => t.toJson(viewerUserId: viewerUserId)).toList(),
      };
}

class UserWallpaperItem {
  const UserWallpaperItem({
    required this.id,
    required this.userId,
    required this.name,
    required this.mediaType,
    required this.mimeType,
    required this.filePath,
    required this.fileSizeBytes,
    required this.createdAt,
  });

  final String id;
  final String userId;
  final String name;
  final String mediaType; // 'image' | 'video'
  final String mimeType;
  final String filePath;
  final int fileSizeBytes;
  final String createdAt;

  bool get isVideo => mediaType == 'video';

  Map<String, dynamic> toJson({required String origin}) => {
        'id': id,
        'name': name,
        'mediaType': mediaType,
        'isVideo': isVideo,
        'mimeType': mimeType,
        'fileSizeBytes': fileSizeBytes,
        'mediaUrl': '$origin/api/v1/wallpapers/$id/media',
        'createdAt': createdAt,
      };
}

class UserWallpaperSettings {
  const UserWallpaperSettings({
    this.activeWallpaperId = 'none',
    this.tone = 'obsidian',
    this.fitMode = 'cover',
    this.motionEnabled = true,
    this.dimOpacity = 0.14,
    this.blurSigma = 0.0,
    this.glassOpacity = 0.42,
  });

  final String activeWallpaperId;
  final String tone;
  final String fitMode;
  final bool motionEnabled;
  final double dimOpacity;
  final double blurSigma;
  final double glassOpacity;

  UserWallpaperSettings copyWith({
    String? activeWallpaperId,
    String? tone,
    String? fitMode,
    bool? motionEnabled,
    double? dimOpacity,
    double? blurSigma,
    double? glassOpacity,
  }) {
    return UserWallpaperSettings(
      activeWallpaperId: activeWallpaperId ?? this.activeWallpaperId,
      tone: tone ?? this.tone,
      fitMode: fitMode ?? this.fitMode,
      motionEnabled: motionEnabled ?? this.motionEnabled,
      dimOpacity: dimOpacity ?? this.dimOpacity,
      blurSigma: blurSigma ?? this.blurSigma,
      glassOpacity: glassOpacity ?? this.glassOpacity,
    );
  }

  Map<String, dynamic> toJson() => {
        'activeWallpaperId': activeWallpaperId,
        'tone': tone,
        'fitMode': fitMode,
        'motionEnabled': motionEnabled,
        'dimOpacity': dimOpacity,
        'blurSigma': blurSigma,
        'glassOpacity': glassOpacity,
      };
}

class UserWallpapersPayload {
  const UserWallpapersPayload({
    required this.settings,
    required this.items,
  });

  final UserWallpaperSettings settings;
  final List<UserWallpaperItem> items;

  Map<String, dynamic> toJson({required String origin}) => {
        'settings': settings.toJson(),
        'items': items.map((w) => w.toJson(origin: origin)).toList(),
      };
}

class AdminDashboardStats {
  const AdminDashboardStats({
    required this.totalTracks,
    required this.uploadedTracksCount,
    required this.publicUploadedTracksCount,
    required this.privateUploadedTracksCount,
    required this.externalTracksCount,
    required this.tracksBySource,
    required this.tracksByGenre,
    required this.totalUsers,
    required this.plusUsers,
    required this.verifiedUsers,
    required this.adminUsers,
    required this.totalPlaylists,
    required this.activeRoomsCount,
    required this.pendingPaymentOrdersCount,
    required this.paidOrdersCount,
    required this.totalRevenueVnd,
    required this.totalReportsCount,
    required this.totalAudioBytes,
    required this.totalWallpaperBytes,
    required this.totalPlays,
    required this.totalDownloads,
    required this.recentUploadedTracks,
    this.activeWsConnections = 0,
  });

  final int totalTracks;
  final int uploadedTracksCount;
  final int publicUploadedTracksCount;
  final int privateUploadedTracksCount;
  final int externalTracksCount;
  final Map<String, int> tracksBySource;
  final Map<String, int> tracksByGenre;
  final int totalUsers;
  final int plusUsers;
  final int verifiedUsers;
  final int adminUsers;
  final int totalPlaylists;
  final int activeRoomsCount;
  final int pendingPaymentOrdersCount;
  final int paidOrdersCount;
  final int totalRevenueVnd;
  final int totalReportsCount;
  final int totalAudioBytes;
  final int totalWallpaperBytes;
  final int totalPlays;
  final int totalDownloads;
  final List<TrackItem> recentUploadedTracks;
  final int activeWsConnections;

  Map<String, dynamic> toJson({int? activeWsConnectionsOverride}) => {
        'totalTracks': totalTracks,
        'uploadedTracksCount': uploadedTracksCount,
        'publicUploadedTracksCount': publicUploadedTracksCount,
        'privateUploadedTracksCount': privateUploadedTracksCount,
        'externalTracksCount': externalTracksCount,
        'tracksBySource': tracksBySource,
        'tracksByGenre': tracksByGenre,
        'totalUsers': totalUsers,
        'plusUsers': plusUsers,
        'verifiedUsers': verifiedUsers,
        'adminUsers': adminUsers,
        'totalPlaylists': totalPlaylists,
        'activeRoomsCount': activeRoomsCount,
        'activeWsConnections': activeWsConnectionsOverride ?? activeWsConnections,
        'pendingPaymentOrdersCount': pendingPaymentOrdersCount,
        'paidOrdersCount': paidOrdersCount,
        'totalRevenueVnd': totalRevenueVnd,
        'totalReportsCount': totalReportsCount,
        'totalAudioBytes': totalAudioBytes,
        'totalWallpaperBytes': totalWallpaperBytes,
        'totalPlays': totalPlays,
        'totalDownloads': totalDownloads,
        'recentUploadedTracks': recentUploadedTracks.map((t) => t.toJson()).toList(),
      };
}
