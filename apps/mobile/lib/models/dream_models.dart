class DreamUser {
  const DreamUser({
    required this.id,
    required this.email,
    required this.handle,
    required this.displayName,
    required this.avatarUrl,
    required this.playlistCount,
    required this.likedTrackCount,
    required this.followingCount,
    required this.planTier,
    required this.audioQuality,
    required this.sleepTimerMinutes,
    this.role = 'user',
    this.emailVerified = false,
  });

  final String id;
  final String email;
  final String handle;
  final String displayName;
  final String avatarUrl;
  final int playlistCount;
  final int likedTrackCount;
  final int followingCount;
  final String planTier;
  final String audioQuality;
  final int sleepTimerMinutes;
  final String role;
  final bool emailVerified;

  bool get isPlus => planTier == 'plus';
  bool get isAdmin => role == 'admin';

  factory DreamUser.fromJson(Map<String, dynamic> json) {
    final stats = json['stats'] as Map<String, dynamic>? ?? const {};
    final sub = json['subscription'] as Map<String, dynamic>? ?? const {};
    final settings = json['settings'] as Map<String, dynamic>? ?? const {};
    return DreamUser(
      id: json['id'] as String? ?? 'usr_minhanh',
      email: json['email'] as String? ?? 'minhanh@dreammusic.app',
      handle: json['handle'] as String? ?? 'minhanh.mo',
      displayName: json['displayName'] as String? ?? 'Minh Anh',
      avatarUrl: json['avatarUrl'] as String? ?? '',
      playlistCount: (stats['playlistCount'] as num? ?? 5).toInt(),
      likedTrackCount: (stats['likedTrackCount'] as num? ?? 128).toInt(),
      followingCount: (stats['followingCount'] as num? ?? 12).toInt(),
      planTier: sub['tier'] as String? ?? 'free',
      audioQuality: settings['audioQuality'] as String? ?? 'auto',
      sleepTimerMinutes: (settings['sleepTimerMinutes'] as num? ?? 0).toInt(),
      role: json['role'] as String? ??
          ((json['isAdmin'] as bool? ?? false) ? 'admin' : 'user'),
      emailVerified: json['emailVerified'] as bool? ?? false,
    );
  }
}

class DreamPublicConfig {
  const DreamPublicConfig({
    this.appEnv = 'development',
    this.demoLoginEnabled = true,
    this.googleAuthEnabled = false,
    this.googleOAuthRedirectEnabled = false,
    this.googleClientId = '',
    this.billingEnabled = false,
    this.adminDashboardEnabled = false,
    this.momoMode = 'personal_qr',
    this.mockPaymentEnabled = true,
  });

  final String appEnv;
  final bool demoLoginEnabled;
  final bool googleAuthEnabled;
  final bool googleOAuthRedirectEnabled;
  final String googleClientId;
  final bool billingEnabled;
  final bool adminDashboardEnabled;
  final String momoMode;
  final bool mockPaymentEnabled;

  factory DreamPublicConfig.fromJson(Map<String, dynamic> json) {
    return DreamPublicConfig(
      appEnv: json['appEnv'] as String? ?? 'development',
      demoLoginEnabled: json['demoLoginEnabled'] as bool? ?? true,
      googleAuthEnabled: json['googleAuthEnabled'] as bool? ?? false,
      googleOAuthRedirectEnabled: json['googleOAuthRedirectEnabled'] as bool? ?? false,
      googleClientId: json['googleClientId'] as String? ?? '',
      billingEnabled: json['billingEnabled'] as bool? ?? false,
      adminDashboardEnabled: json['adminDashboardEnabled'] as bool? ?? false,
      momoMode: json['momoMode'] as String? ?? 'personal_qr',
      mockPaymentEnabled: json['mockPaymentEnabled'] as bool? ?? true,
    );
  }
}

class DreamAdminDashboard {
  const DreamAdminDashboard({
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
    required this.activeWsConnections,
    required this.pendingPaymentOrdersCount,
    required this.paidOrdersCount,
    required this.totalRevenueVnd,
    required this.totalReportsCount,
    required this.totalAudioBytes,
    required this.totalWallpaperBytes,
    required this.totalPlays,
    required this.totalDownloads,
    required this.recentUploadedTracks,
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
  final int activeWsConnections;
  final int pendingPaymentOrdersCount;
  final int paidOrdersCount;
  final int totalRevenueVnd;
  final int totalReportsCount;
  final int totalAudioBytes;
  final int totalWallpaperBytes;
  final int totalPlays;
  final int totalDownloads;
  final List<DreamTrack> recentUploadedTracks;

  factory DreamAdminDashboard.fromJson(Map<String, dynamic> json) {
    Map<String, int> parseIntMap(dynamic raw) {
      if (raw is! Map) return const {};
      return raw.map(
        (k, v) => MapEntry(k.toString(), (v as num? ?? 0).toInt()),
      );
    }

    return DreamAdminDashboard(
      totalTracks: (json['totalTracks'] as num? ?? 0).toInt(),
      uploadedTracksCount: (json['uploadedTracksCount'] as num? ?? 0).toInt(),
      publicUploadedTracksCount: (json['publicUploadedTracksCount'] as num? ?? 0).toInt(),
      privateUploadedTracksCount: (json['privateUploadedTracksCount'] as num? ?? 0).toInt(),
      externalTracksCount: (json['externalTracksCount'] as num? ?? 0).toInt(),
      tracksBySource: parseIntMap(json['tracksBySource']),
      tracksByGenre: parseIntMap(json['tracksByGenre']),
      totalUsers: (json['totalUsers'] as num? ?? 0).toInt(),
      plusUsers: (json['plusUsers'] as num? ?? 0).toInt(),
      verifiedUsers: (json['verifiedUsers'] as num? ?? 0).toInt(),
      adminUsers: (json['adminUsers'] as num? ?? 0).toInt(),
      totalPlaylists: (json['totalPlaylists'] as num? ?? 0).toInt(),
      activeRoomsCount: (json['activeRoomsCount'] as num? ?? 0).toInt(),
      activeWsConnections: (json['activeWsConnections'] as num? ?? 0).toInt(),
      pendingPaymentOrdersCount: (json['pendingPaymentOrdersCount'] as num? ?? 0).toInt(),
      paidOrdersCount: (json['paidOrdersCount'] as num? ?? 0).toInt(),
      totalRevenueVnd: (json['totalRevenueVnd'] as num? ?? 0).toInt(),
      totalReportsCount: (json['totalReportsCount'] as num? ?? 0).toInt(),
      totalAudioBytes: (json['totalAudioBytes'] as num? ?? 0).toInt(),
      totalWallpaperBytes: (json['totalWallpaperBytes'] as num? ?? 0).toInt(),
      totalPlays: (json['totalPlays'] as num? ?? 0).toInt(),
      totalDownloads: (json['totalDownloads'] as num? ?? 0).toInt(),
      recentUploadedTracks: (json['recentUploadedTracks'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamTrack.fromJson)
          .toList(),
    );
  }
}

class DreamMomoConfig {
  const DreamMomoConfig({
    this.mode = 'personal_qr',
    this.walletName = 'DREAM MUSIC',
    this.walletPhone = '0900000000',
    this.instructions =
        'Mở ứng dụng MoMo -> Quét mã QR -> Nhập đúng số tiền và nội dung chuyển khoản -> Bấm "Tôi đã chuyển khoản".',
    this.hasCustomQrImage = false,
    this.hasQrImage = false,
    this.qrImageUrl = '',
    this.updatedAt = '',
  });

  final String mode;
  final String walletName;
  final String walletPhone;
  final String instructions;
  final bool hasCustomQrImage;
  final bool hasQrImage;
  final String qrImageUrl;
  final String updatedAt;

  factory DreamMomoConfig.fromJson(Map<String, dynamic> json) {
    return DreamMomoConfig(
      mode: json['mode'] as String? ?? 'personal_qr',
      walletName: json['walletName'] as String? ?? 'DREAM MUSIC',
      walletPhone: json['walletPhone'] as String? ?? '0900000000',
      instructions: json['instructions'] as String? ?? '',
      hasCustomQrImage: json['hasCustomQrImage'] as bool? ?? false,
      hasQrImage: json['hasQrImage'] as bool? ?? false,
      qrImageUrl: json['qrImageUrl'] as String? ?? '',
      updatedAt: json['updatedAt'] as String? ?? '',
    );
  }
}

class DreamUserSession {
  const DreamUserSession({
    required this.id,
    required this.deviceLabel,
    required this.revoked,
    required this.expiresAt,
    required this.createdAt,
  });

  final String id;
  final String deviceLabel;
  final bool revoked;
  final String expiresAt;
  final String createdAt;

  factory DreamUserSession.fromJson(Map<String, dynamic> json) {
    return DreamUserSession(
      id: json['id'] as String? ?? '',
      deviceLabel: json['deviceLabel'] as String? ?? 'Dream Client',
      revoked: json['revoked'] as bool? ?? false,
      expiresAt: json['expiresAt'] as String? ?? '',
      createdAt: json['createdAt'] as String? ?? '',
    );
  }
}

class DreamMood {
  const DreamMood({
    required this.id,
    required this.label,
    required this.active,
  });

  final String id;
  final String label;
  final bool active;

  factory DreamMood.fromJson(Map<String, dynamic> json) {
    return DreamMood(
      id: json['id'] as String? ?? 'for_you',
      label: json['label'] as String? ?? 'Dành cho bạn',
      active: json['active'] as bool? ?? false,
    );
  }
}

class DreamGenre {
  const DreamGenre({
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

  factory DreamGenre.fromJson(Map<String, dynamic> json) {
    return DreamGenre(
      slug: json['slug'] as String? ?? '',
      name: json['name'] as String? ?? '',
      subtitle: json['subtitle'] as String? ?? '',
      accentColor: json['accentColor'] as String? ?? '#DDF2A9',
      indexLabel: json['indexLabel'] as String? ?? '01',
    );
  }
}

class DreamLyricLine {
  const DreamLyricLine({required this.timeMs, required this.line});

  final int timeMs;
  final String line;

  factory DreamLyricLine.fromJson(Map<String, dynamic> json) {
    return DreamLyricLine(
      timeMs: (json['timeMs'] as num? ?? 0).toInt(),
      line: json['line'] as String? ?? '',
    );
  }
}

class DreamTrack {
  const DreamTrack({
    required this.id,
    required this.title,
    required this.artistName,
    required this.albumTitle,
    required this.durationMs,
    required this.coverUrl,
    required this.genreSlug,
    required this.isLiked,
    required this.isDownloaded,
    this.ownerUserId = '',
    this.isOwner = false,
    this.originalFilename = '',
    this.mimeType = 'audio/mpeg',
    this.fileSizeBytes = 0,
    this.visibility = 'private',
    this.downloadCount = 0,
    this.sourceType = 'upload',
    this.externalStreamUrl = '',
    this.externalUrl = '',
  });

  final String id;
  final String ownerUserId;
  final bool isOwner;
  final String title;
  final String artistName;
  final String albumTitle;
  final int durationMs;
  final String coverUrl;
  final String genreSlug;
  final String originalFilename;
  final String mimeType;
  final int fileSizeBytes;
  final String visibility;
  final int downloadCount;
  final bool isLiked;
  final bool isDownloaded;
  final String sourceType;
  final String externalStreamUrl;
  final String externalUrl;

  bool get isSpotifyTrack => sourceType == 'spotify' || id.startsWith('sp_');

  String get spotifyTrackId {
    if (id.startsWith('sp_') && id.length > 3) return id.substring(3);
    final match = RegExp(r'open\.spotify\.com/track/([A-Za-z0-9]+)')
        .firstMatch(externalUrl);
    return match?.group(1) ?? '';
  }

  String get spotifyWebUrl {
    if (externalUrl.isNotEmpty) return externalUrl;
    final spId = spotifyTrackId;
    return spId.isNotEmpty ? 'https://open.spotify.com/track/$spId' : '';
  }

  String get spotifyEmbedUrl {
    final spId = spotifyTrackId;
    if (spId.isEmpty) return '';
    return 'https://open.spotify.com/embed/track/$spId?utm_source=generator&theme=0';
  }

  DreamTrack copyWith({
    bool? isLiked,
    bool? isDownloaded,
    String? visibility,
    int? downloadCount,
    String? title,
    String? artistName,
    int? durationMs,
  }) {
    return DreamTrack(
      id: id,
      ownerUserId: ownerUserId,
      isOwner: isOwner,
      title: title ?? this.title,
      artistName: artistName ?? this.artistName,
      albumTitle: albumTitle,
      durationMs: durationMs ?? this.durationMs,
      coverUrl: coverUrl,
      genreSlug: genreSlug,
      originalFilename: originalFilename,
      mimeType: mimeType,
      fileSizeBytes: fileSizeBytes,
      visibility: visibility ?? this.visibility,
      downloadCount: downloadCount ?? this.downloadCount,
      isLiked: isLiked ?? this.isLiked,
      isDownloaded: isDownloaded ?? this.isDownloaded,
      sourceType: sourceType,
      externalStreamUrl: externalStreamUrl,
      externalUrl: externalUrl,
    );
  }

  factory DreamTrack.fromJson(Map<String, dynamic> json) {
    return DreamTrack(
      id: json['id'] as String? ?? '',
      ownerUserId: json['ownerUserId'] as String? ?? '',
      isOwner: json['isOwner'] as bool? ?? false,
      title: json['title'] as String? ?? '',
      artistName: json['artistName'] as String? ?? 'Nghệ sĩ',
      albumTitle: json['albumTitle'] as String? ?? '',
      durationMs: (json['durationMs'] as num? ?? 180000).toInt(),
      coverUrl: json['coverUrl'] as String? ?? '',
      genreSlug: json['genreSlug'] as String? ?? 'indie-viet',
      originalFilename: json['originalFilename'] as String? ?? '',
      mimeType: json['mimeType'] as String? ?? 'audio/mpeg',
      fileSizeBytes: (json['fileSizeBytes'] as num? ?? 0).toInt(),
      visibility: json['visibility'] as String? ?? 'private',
      downloadCount: (json['downloadCount'] as num? ?? 0).toInt(),
      isLiked: json['isLiked'] as bool? ?? false,
      isDownloaded: json['isDownloaded'] as bool? ?? false,
      sourceType: json['sourceType'] as String? ?? 'upload',
      externalStreamUrl: json['externalStreamUrl'] as String? ?? '',
      externalUrl: json['externalUrl'] as String? ?? '',
    );
  }
}

class DreamPlaylist {
  const DreamPlaylist({
    required this.id,
    required this.title,
    required this.description,
    required this.curator,
    required this.badge,
    required this.genreLabel,
    required this.trackCount,
    required this.coverUrl,
    required this.isDownloaded,
    this.ownerId = '',
    this.isEditorial = false,
    this.isPublic = true,
    this.tracks = const [],
  });

  final String id;
  final String ownerId;
  final String title;
  final String description;
  final String curator;
  final String badge;
  final String genreLabel;
  final int trackCount;
  final String coverUrl;
  final bool isDownloaded;
  final bool isEditorial;
  final bool isPublic;
  final List<DreamTrack> tracks;

  factory DreamPlaylist.fromJson(Map<String, dynamic> json) {
    final rawTracks = json['tracks'] as List<dynamic>? ?? const [];
    return DreamPlaylist(
      id: json['id'] as String? ?? '',
      ownerId: json['ownerId'] as String? ?? '',
      title: json['title'] as String? ?? '',
      description: json['description'] as String? ?? '',
      curator: json['curator'] as String? ?? 'mơ.',
      badge: json['badge'] as String? ?? '',
      genreLabel: json['genreLabel'] as String? ?? '',
      trackCount: (json['trackCount'] as num? ?? 0).toInt(),
      coverUrl: json['coverUrl'] as String? ?? '',
      isDownloaded: json['isDownloaded'] as bool? ?? false,
      isEditorial: json['isEditorial'] as bool? ?? false,
      isPublic: json['isPublic'] as bool? ?? true,
      tracks: rawTracks
          .whereType<Map<String, dynamic>>()
          .map(DreamTrack.fromJson)
          .toList(),
    );
  }
}

class DreamHeroMix {
  const DreamHeroMix({
    required this.id,
    required this.tag,
    required this.title,
    required this.subtitle,
    required this.coverUrl,
  });

  final String id;
  final String tag;
  final String title;
  final String subtitle;
  final String coverUrl;

  factory DreamHeroMix.fromJson(Map<String, dynamic> json) {
    return DreamHeroMix(
      id: json['id'] as String? ?? 'pl_daily_mood_01',
      tag: json['tag'] as String? ?? 'BẢN PHỐI MỖI NGÀY',
      title: json['title'] as String? ?? 'Bật mood.\nChạm cảm xúc.',
      subtitle: json['subtitle'] as String? ?? 'Một chút indie, một trời tự do.',
      coverUrl: json['coverUrl'] as String? ?? '',
    );
  }
}

class DreamDiscoverData {
  const DreamDiscoverData({
    required this.moods,
    this.heroMix,
    required this.tasteMatches,
    required this.featuredTracks,
    this.recentlyPlayed = const [],
    this.recommendedTracks = const [],
    this.topDownloadedTracks = const [],
    this.trendingPublicTracks = const [],
  });

  final List<DreamMood> moods;
  final DreamHeroMix? heroMix;
  final List<DreamPlaylist> tasteMatches;
  final List<DreamTrack> featuredTracks;
  final List<DreamTrack> recentlyPlayed;
  final List<DreamTrack> recommendedTracks;
  final List<DreamTrack> topDownloadedTracks;
  final List<DreamTrack> trendingPublicTracks;

  factory DreamDiscoverData.fromJson(Map<String, dynamic> json) {
    final heroRaw = json['heroMix'] as Map<String, dynamic>?;
    return DreamDiscoverData(
      moods: (json['moods'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamMood.fromJson)
          .toList(),
      heroMix: heroRaw == null ? null : DreamHeroMix.fromJson(heroRaw),
      tasteMatches: (json['tasteMatches'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamPlaylist.fromJson)
          .toList(),
      featuredTracks: (json['featuredTracks'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamTrack.fromJson)
          .toList(),
      recentlyPlayed: (json['recentlyPlayed'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamTrack.fromJson)
          .toList(),
      recommendedTracks: (json['recommendedTracks'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamTrack.fromJson)
          .toList(),
      topDownloadedTracks: (json['topDownloadedTracks'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamTrack.fromJson)
          .toList(),
      trendingPublicTracks: (json['trendingPublicTracks'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamTrack.fromJson)
          .toList(),
    );
  }
}

class DreamSearchHistory {
  const DreamSearchHistory({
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

  factory DreamSearchHistory.fromJson(Map<String, dynamic> json) {
    return DreamSearchHistory(
      id: json['id'] as String? ?? '',
      targetType: json['targetType'] as String? ?? 'playlist',
      targetId: json['targetId'] as String? ?? '',
      title: json['title'] as String? ?? '',
      subtitle: json['subtitle'] as String? ?? '',
      coverUrl: json['coverUrl'] as String? ?? '',
    );
  }
}

class DreamArtist {
  const DreamArtist({
    required this.id,
    required this.name,
    required this.avatarUrl,
    required this.verified,
    required this.isFollowing,
    this.topTracks = const [],
    this.albums = const [],
  });

  final String id;
  final String name;
  final String avatarUrl;
  final bool verified;
  final bool isFollowing;
  final List<DreamTrack> topTracks;
  final List<DreamAlbum> albums;

  factory DreamArtist.fromJson(Map<String, dynamic> json) {
    return DreamArtist(
      id: json['id'] as String? ?? '',
      name: json['name'] as String? ?? '',
      avatarUrl: json['avatarUrl'] as String? ?? '',
      verified: json['verified'] as bool? ?? false,
      isFollowing: json['isFollowing'] as bool? ?? false,
      topTracks: (json['topTracks'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamTrack.fromJson)
          .toList(),
      albums: (json['albums'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamAlbum.fromJson)
          .toList(),
    );
  }
}

class DreamAlbum {
  const DreamAlbum({
    required this.id,
    required this.title,
    required this.artistName,
    required this.coverUrl,
    required this.albumType,
    this.releaseDate = '',
    this.tracks = const [],
  });

  final String id;
  final String title;
  final String artistName;
  final String coverUrl;
  final String albumType;
  final String releaseDate;
  final List<DreamTrack> tracks;

  factory DreamAlbum.fromJson(Map<String, dynamic> json) {
    return DreamAlbum(
      id: json['id'] as String? ?? '',
      title: json['title'] as String? ?? '',
      artistName: json['artistName'] as String? ?? '',
      coverUrl: json['coverUrl'] as String? ?? '',
      albumType: json['albumType'] as String? ?? 'album',
      releaseDate: json['releaseDate'] as String? ?? '',
      tracks: (json['tracks'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamTrack.fromJson)
          .toList(),
    );
  }
}

class DreamLibraryData {
  const DreamLibraryData({
    required this.likedCount,
    required this.downloadedCount,
    required this.playlists,
    required this.likedTracks,
    required this.downloadedTracks,
    this.artists = const [],
    this.albums = const [],
  });

  final int likedCount;
  final int downloadedCount;
  final List<DreamPlaylist> playlists;
  final List<DreamTrack> likedTracks;
  final List<DreamTrack> downloadedTracks;
  final List<DreamArtist> artists;
  final List<DreamAlbum> albums;

  factory DreamLibraryData.fromJson(Map<String, dynamic> json) {
    return DreamLibraryData(
      likedCount: (json['likedCount'] as num? ?? 0).toInt(),
      downloadedCount: (json['downloadedCount'] as num? ?? 0).toInt(),
      playlists: (json['playlists'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamPlaylist.fromJson)
          .toList(),
      likedTracks: (json['likedTracks'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamTrack.fromJson)
          .toList(),
      downloadedTracks: (json['downloadedTracks'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamTrack.fromJson)
          .toList(),
      artists: (json['artists'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamArtist.fromJson)
          .toList(),
      albums: (json['albums'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamAlbum.fromJson)
          .toList(),
    );
  }
}

class DreamSubscriptionPlan {
  const DreamSubscriptionPlan({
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

  factory DreamSubscriptionPlan.fromJson(Map<String, dynamic> json) {
    return DreamSubscriptionPlan(
      code: json['code'] as String? ?? '',
      name: json['name'] as String? ?? '',
      priceVnd: (json['priceVnd'] as num? ?? 0).toInt(),
      interval: json['interval'] as String? ?? 'month',
      badge: json['badge'] as String? ?? '',
      features: (json['features'] as List<dynamic>? ?? const [])
          .whereType<String>()
          .toList(),
    );
  }
}

class DreamPaymentOrder {
  const DreamPaymentOrder({
    required this.id,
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
    this.hasProofImage = false,
    this.proofImageUrl = '',
    this.reviewNote = '',
    this.userEmail = '',
    this.userDisplayName = '',
  });

  final String id;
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
  final bool hasProofImage;
  final String proofImageUrl;
  final String reviewNote;
  final String userEmail;
  final String userDisplayName;

  bool get isPending => status == 'pending';
  bool get isAwaitingReview => status == 'awaiting_review';
  bool get isPaid => status == 'paid';
  bool get isRejected => status == 'rejected';

  factory DreamPaymentOrder.fromJson(Map<String, dynamic> json) {
    return DreamPaymentOrder(
      id: json['id'] as String? ?? '',
      planCode: json['planCode'] as String? ?? '',
      planName: json['planName'] as String? ?? 'Dream.plus',
      amountVnd: (json['amountVnd'] as num? ?? 0).toInt(),
      paymentMethod: json['paymentMethod'] as String? ?? 'momo_qr',
      qrPayload: json['qrPayload'] as String? ?? '',
      bankName: json['bankName'] as String? ?? 'Ví MoMo',
      accountNumber: json['accountNumber'] as String? ?? '0900000000',
      accountName: json['accountName'] as String? ?? 'DREAM MUSIC',
      transferContent: json['transferContent'] as String? ?? '',
      status: json['status'] as String? ?? 'pending',
      expiresAt: json['expiresAt'] as String? ?? '',
      paidAt: json['paidAt'] as String?,
      proofReference: json['proofReference'] as String? ?? '',
      proofNote: json['proofNote'] as String? ?? '',
      hasProofImage: json['hasProofImage'] as bool? ?? false,
      proofImageUrl: json['proofImageUrl'] as String? ?? '',
      reviewNote: json['reviewNote'] as String? ?? '',
      userEmail: json['userEmail'] as String? ?? '',
      userDisplayName: json['userDisplayName'] as String? ?? '',
    );
  }
}

class DreamPublicProfile {
  const DreamPublicProfile({
    required this.userId,
    required this.displayName,
    required this.handle,
    required this.avatarUrl,
    required this.planTier,
    required this.isSelf,
    required this.publicTrackCount,
    required this.tracks,
  });

  final String userId;
  final String displayName;
  final String handle;
  final String avatarUrl;
  final String planTier;
  final bool isSelf;
  final int publicTrackCount;
  final List<DreamTrack> tracks;

  factory DreamPublicProfile.fromJson(Map<String, dynamic> json) {
    return DreamPublicProfile(
      userId: json['userId'] as String? ?? '',
      displayName: json['displayName'] as String? ?? '',
      handle: json['handle'] as String? ?? '',
      avatarUrl: json['avatarUrl'] as String? ?? '',
      planTier: json['planTier'] as String? ?? 'free',
      isSelf: json['isSelf'] as bool? ?? false,
      publicTrackCount: (json['publicTrackCount'] as num? ?? 0).toInt(),
      tracks: (json['tracks'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamTrack.fromJson)
          .toList(),
    );
  }
}

class DreamRoomMember {
  const DreamRoomMember({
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

  factory DreamRoomMember.fromJson(Map<String, dynamic> json) {
    return DreamRoomMember(
      userId: json['userId'] as String? ?? '',
      displayName: json['displayName'] as String? ?? '',
      handle: json['handle'] as String? ?? '',
      avatarUrl: json['avatarUrl'] as String? ?? '',
      isHost: json['isHost'] as bool? ?? false,
      publicTrackCount: (json['publicTrackCount'] as num? ?? 0).toInt(),
    );
  }
}

class DreamRoomMessage {
  const DreamRoomMessage({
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

  factory DreamRoomMessage.fromJson(Map<String, dynamic> json) {
    return DreamRoomMessage(
      id: json['id'] as String? ?? '',
      userId: json['userId'] as String? ?? '',
      displayName: json['displayName'] as String? ?? '',
      message: json['message'] as String? ?? '',
      createdAt: json['createdAt'] as String? ?? '',
    );
  }
}

class DreamListeningRoom {
  const DreamListeningRoom({
    required this.id,
    required this.code,
    required this.name,
    required this.hostUserId,
    required this.hostDisplayName,
    required this.isActive,
    required this.isJoined,
    required this.isPlaying,
    required this.positionMs,
    required this.updatedAt,
    required this.memberCount,
    required this.currentTrack,
    required this.queue,
    required this.members,
    required this.messages,
    this.availableTracks = const [],
    this.allowMemberControl = false,
  });

  final String id;
  final String code;
  final String name;
  final String hostUserId;
  final String hostDisplayName;
  final bool isActive;
  final bool isJoined;
  final bool allowMemberControl;
  final bool isPlaying;
  final int positionMs;
  final String updatedAt;
  final int memberCount;
  final DreamTrack? currentTrack;
  final List<DreamTrack> queue;
  final List<DreamTrack> availableTracks;
  final List<DreamRoomMember> members;
  final List<DreamRoomMessage> messages;

  factory DreamListeningRoom.fromJson(Map<String, dynamic> json) {
    final currentRaw = json['currentTrack'];
    final membersList = (json['members'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamRoomMember.fromJson)
        .toList();
    return DreamListeningRoom(
      id: json['id'] as String? ?? '',
      code: json['code'] as String? ?? '',
      name: json['name'] as String? ?? '',
      hostUserId: json['hostUserId'] as String? ?? '',
      hostDisplayName: json['hostDisplayName'] as String? ?? 'Host',
      isActive: json['isActive'] as bool? ?? true,
      isJoined: json['isJoined'] as bool? ?? false,
      allowMemberControl: json['allowMemberControl'] as bool? ?? false,
      isPlaying: json['isPlaying'] as bool? ?? false,
      positionMs: (json['positionMs'] as num? ?? 0).toInt(),
      updatedAt: json['updatedAt'] as String? ?? '',
      memberCount: (json['memberCount'] as num? ?? membersList.length).toInt(),
      currentTrack: currentRaw is Map<String, dynamic>
          ? DreamTrack.fromJson(currentRaw)
          : null,
      queue: (json['queue'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamTrack.fromJson)
          .toList(),
      availableTracks: (json['availableTracks'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamTrack.fromJson)
          .toList(),
      members: membersList,
      messages: (json['messages'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamRoomMessage.fromJson)
          .toList(),
    );
  }
}

class DreamTopArtistStat {
  const DreamTopArtistStat({
    required this.artistName,
    required this.playCount,
  });

  final String artistName;
  final int playCount;

  factory DreamTopArtistStat.fromJson(Map<String, dynamic> json) {
    return DreamTopArtistStat(
      artistName: json['artistName'] as String? ?? 'Nghệ sĩ',
      playCount: (json['playCount'] as num? ?? 0).toInt(),
    );
  }
}

class DreamListeningInsights {
  const DreamListeningInsights({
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
  final List<DreamTopArtistStat> topArtists;
  final List<DreamTrack> topTracks;

  factory DreamListeningInsights.fromJson(Map<String, dynamic> json) {
    return DreamListeningInsights(
      periodDays: (json['periodDays'] as num? ?? 30).toInt(),
      totalPlays: (json['totalPlays'] as num? ?? 0).toInt(),
      totalMinutes: (json['totalMinutes'] as num? ?? 0).toInt(),
      uniqueTracksCount: (json['uniqueTracksCount'] as num? ?? 0).toInt(),
      topGenre: json['topGenre'] as String? ?? 'indie-viet',
      peakHour: (json['peakHour'] as num? ?? 21).toInt(),
      peakHourLabel: json['peakHourLabel'] as String? ?? 'Buổi tối (21h)',
      likedCount: (json['likedCount'] as num? ?? 0).toInt(),
      downloadedCount: (json['downloadedCount'] as num? ?? 0).toInt(),
      topArtists: (json['topArtists'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamTopArtistStat.fromJson)
          .toList(),
      topTracks: (json['topTracks'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamTrack.fromJson)
          .toList(),
    );
  }
}
