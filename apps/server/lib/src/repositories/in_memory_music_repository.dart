import '../auth/jwt_service.dart';
import '../billing/dream_plans.dart';
import '../billing/momo_payment_service.dart';
import '../models/music_models.dart';
import 'music_repository.dart';

class _OtpRecord {
  _OtpRecord({
    required this.email,
    required this.purpose,
    required this.codeHash,
    required this.expiresAt,
  });

  final String email;
  final String purpose;
  final String codeHash;
  final DateTime expiresAt;
  bool consumed = false;
}

/// Clean in-memory repository with zero sample/mock tracks.
/// Only keeps reference moods/genres and demo account; tracks come from real user uploads.
class InMemoryMusicRepository implements MusicRepository {
  InMemoryMusicRepository({
    MomoPaymentConfig? initialMomoConfig,
  }) : _momoConfig = initialMomoConfig ?? const MomoPaymentConfig() {
    _seed();
  }

  final Map<String, _UserState> _users = {};
  final Map<String, _SessionState> _sessions = {};
  final List<_OtpRecord> _otpChallenges = [];
  MomoPaymentConfig _momoConfig;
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
  final Map<String, _ListeningRoomState> _rooms = {};
  final List<Map<String, dynamic>> _trackReports = [];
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
      likedTrackIds: <String>{},
      downloadedTrackIds: <String>{},
      followedArtistIds: <String>{},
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

    _notifications['usr_minhanh'] = [
      const NotificationItem(
        id: 'ntf_welcome',
        title: 'Chào mừng đến với Dream',
        body: 'Hãy tải lên bài hát đầu tiên của bạn để bắt đầu nghe nhạc.',
        unread: true,
        createdAt: '2026-12-05T07:00:00Z',
      ),
    ];
  }

  bool _canViewTrack(String? userId, TrackItem track) {
    return track.visibility == 'public' ||
        (userId != null && track.ownerUserId == userId);
  }

  TrackItem _hydrateTrack(String? userId, TrackItem track) {
    final user = userId == null ? null : _users[userId];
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
            .where((t) => t.artistId == artist.id && _canViewTrack(userId, t))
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
    final visibleTrackIds = state.trackIds.where((id) {
      final t = _tracks[id];
      return t != null && _canViewTrack(userId, t);
    }).toList();

    final downloaded = user != null &&
        visibleTrackIds.isNotEmpty &&
        visibleTrackIds.any((tid) => user.downloadedTrackIds.contains(tid));
    final hydratedTracks = withTracks
        ? visibleTrackIds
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
      trackCount: visibleTrackIds.length,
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
      role: u.role,
      emailVerified: u.emailVerified,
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
        body: 'Hãy tải lên file nhạc của riêng bạn để bắt đầu trải nghiệm.',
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
  Future<bool> setUserPasswordHash({
    required String userId,
    required String newPasswordHash,
  }) async {
    final u = _users[userId];
    if (u == null) return false;
    u.passwordHash = newPasswordHash;
    return true;
  }

  @override
  Future<UserProfile?> setUserRole({
    required String userId,
    required String role,
  }) async {
    final u = _users[userId];
    if (u == null) return null;
    u.role = role == 'admin' ? 'admin' : 'user';
    return _buildUserProfile(u);
  }

  @override
  Future<UserProfile?> setUserEmailVerified({
    required String userId,
    required bool verified,
  }) async {
    final u = _users[userId];
    if (u == null) return null;
    u.emailVerified = verified;
    return _buildUserProfile(u);
  }

  @override
  Future<void> createOtpChallenge({
    required String email,
    required String purpose,
    required String codeHash,
    required DateTime expiresAt,
  }) async {
    final normalized = email.trim().toLowerCase();
    for (final existing in _otpChallenges) {
      if (existing.email == normalized && existing.purpose == purpose) {
        existing.consumed = true;
      }
    }
    _otpChallenges.add(
      _OtpRecord(
        email: normalized,
        purpose: purpose,
        codeHash: codeHash,
        expiresAt: expiresAt.toUtc(),
      ),
    );
  }

  @override
  Future<bool> consumeOtpChallenge({
    required String email,
    required String purpose,
    required String codeHash,
  }) async {
    final normalized = email.trim().toLowerCase();
    final now = DateTime.now().toUtc();
    for (final otp in _otpChallenges.reversed) {
      if (otp.email == normalized &&
          otp.purpose == purpose &&
          !otp.consumed &&
          now.isBefore(otp.expiresAt) &&
          JwtService.constantTimeEquals(otp.codeHash, codeHash)) {
        otp.consumed = true;
        return true;
      }
    }
    return false;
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
  Future<UserSessionItem> createUserSession({
    required String userId,
    required String refreshTokenHash,
    String deviceLabel = 'Dream Client',
    required DateTime expiresAt,
  }) async {
    final id = 'ses_${++_idSeq}';
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final state = _SessionState(
      id: id,
      userId: userId,
      refreshTokenHash: refreshTokenHash,
      deviceLabel: deviceLabel,
      revoked: false,
      expiresAt: expiresAt.toUtc(),
      createdAt: nowIso,
    );
    _sessions[refreshTokenHash] = state;
    return state.toItem();
  }

  @override
  Future<bool> isUserSessionActive(String refreshTokenHash) async {
    final s = _sessions[refreshTokenHash];
    if (s == null || s.revoked) return false;
    return DateTime.now().toUtc().isBefore(s.expiresAt);
  }

  @override
  Future<void> revokeUserSessionByHash(String refreshTokenHash) async {
    final s = _sessions[refreshTokenHash];
    if (s != null) s.revoked = true;
  }

  @override
  Future<void> revokeAllUserSessions(String userId) async {
    for (final s in _sessions.values) {
      if (s.userId == userId) s.revoked = true;
    }
  }

  @override
  Future<List<UserSessionItem>> listUserSessions(String userId) async {
    return _sessions.values
        .where((s) => s.userId == userId && !s.revoked)
        .map((s) => s.toItem())
        .toList();
  }

  @override
  Future<PaymentOrder?> createQrPaymentOrder({
    required String userId,
    required String planCode,
    String paymentMethod = 'vietqr',
  }) async {
    final u = _users[userId];
    if (u == null) return null;
    final plan = DreamSubscriptionCatalog.findPurchasablePlan(planCode);
    if (plan == null) return null;

    final orderId = 'ord_${++_idSeq}';
    final expiresAt = DateTime.now().toUtc().add(const Duration(minutes: 15)).toIso8601String();
    final isMomo = paymentMethod == 'momo_qr' || paymentMethod == 'momo';
    final transferContent = isMomo
        ? 'DREAM ${orderId.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '')}'
        : DreamSubscriptionCatalog.buildTransferContent(orderId);
    final order = PaymentOrder(
      id: orderId,
      userId: userId,
      planCode: plan.code,
      planName: plan.name,
      amountVnd: plan.priceVnd,
      paymentMethod: paymentMethod,
      qrPayload: isMomo
          ? MomoPaymentService.buildFallbackMomoQrPayload(
              walletPhone: _momoConfig.walletPhone,
              amountVnd: plan.priceVnd,
              transferContent: transferContent,
            )
          : DreamSubscriptionCatalog.buildVietQrPayload(
              orderId: orderId,
              amountVnd: plan.priceVnd,
            ),
      bankName: isMomo ? 'Ví MoMo' : DreamSubscriptionCatalog.bankName,
      accountNumber: isMomo ? _momoConfig.walletPhone : DreamSubscriptionCatalog.accountNumber,
      accountName: isMomo ? _momoConfig.walletName : DreamSubscriptionCatalog.accountName,
      transferContent: transferContent,
      status: 'pending',
      expiresAt: expiresAt,
      userEmail: u.email,
      userDisplayName: u.displayName,
    );
    _paymentOrders[orderId] = order;
    return order;
  }

  @override
  Future<PaymentOrder?> getPaymentOrder(String userId, String orderId) async {
    final order = await getPaymentOrderById(orderId);
    if (order == null || order.userId != userId) return null;
    return order;
  }

  @override
  Future<PaymentOrder?> getPaymentOrderById(String orderId) async {
    final order = _paymentOrders[orderId];
    if (order == null) return null;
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
  Future<List<PaymentOrder>> listUserPaymentOrders(String userId) async {
    final list = <PaymentOrder>[];
    for (final id in _paymentOrders.keys.toList().reversed) {
      final o = await getPaymentOrder(userId, id);
      if (o != null) list.add(o);
    }
    return list;
  }

  @override
  Future<List<PaymentOrder>> listAdminPaymentOrders({String? status}) async {
    final list = <PaymentOrder>[];
    for (final id in _paymentOrders.keys.toList().reversed) {
      final o = await getPaymentOrderById(id);
      if (o == null) continue;
      if (status != null && status.isNotEmpty && status != 'all' && o.status != status) {
        continue;
      }
      final u = _users[o.userId];
      list.add(
        o.copyWith(
          userEmail: u?.email ?? o.userEmail,
          userDisplayName: u?.displayName ?? o.userDisplayName,
        ),
      );
    }
    return list;
  }

  @override
  Future<PaymentOrderMutationResult> submitPaymentOrderProof({
    required String userId,
    required String orderId,
    required String reference,
    String note = '',
    String? proofImagePath,
  }) async {
    final order = await getPaymentOrder(userId, orderId);
    if (order == null) {
      return const PaymentOrderMutationResult(status: MutationStatus.notFound);
    }
    if (order.status != 'pending' && order.status != 'awaiting_review') {
      return PaymentOrderMutationResult(status: MutationStatus.conflict, order: order);
    }
    final updated = order.copyWith(
      status: 'awaiting_review',
      proofReference: reference.trim(),
      proofNote: note.trim(),
      proofImagePath: proofImagePath ?? order.proofImagePath,
    );
    _paymentOrders[orderId] = updated;
    return PaymentOrderMutationResult(status: MutationStatus.ok, order: updated);
  }

  @override
  Future<PaymentOrderMutationResult> approvePaymentOrderByAdmin({
    required String orderId,
    required String reviewerId,
    String note = '',
  }) async {
    final order = await getPaymentOrderById(orderId);
    if (order == null) {
      return const PaymentOrderMutationResult(status: MutationStatus.notFound);
    }
    if (order.status == 'cancelled') {
      return PaymentOrderMutationResult(status: MutationStatus.conflict, order: order);
    }
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final paid = order.copyWith(
      status: 'paid',
      paidAt: order.paidAt ?? nowIso,
      reviewedBy: reviewerId,
      reviewedAt: nowIso,
      reviewNote: note.trim(),
    );
    _paymentOrders[orderId] = paid;
    final user = await upgradeToPlus(order.userId, planCode: order.planCode);
    _pushNotification(
      order.userId,
      title: 'Dream.plus đã được kích hoạt!',
      body: 'Đơn thanh toán ${order.transferContent} đã được duyệt. Chúc bạn nghe nhạc vui vẻ.',
    );
    return PaymentOrderMutationResult(status: MutationStatus.ok, order: paid, user: user);
  }

  @override
  Future<PaymentOrderMutationResult> rejectPaymentOrderByAdmin({
    required String orderId,
    required String reviewerId,
    String note = '',
  }) async {
    final order = await getPaymentOrderById(orderId);
    if (order == null) {
      return const PaymentOrderMutationResult(status: MutationStatus.notFound);
    }
    if (order.status == 'paid') {
      return PaymentOrderMutationResult(status: MutationStatus.conflict, order: order);
    }
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final rejected = order.copyWith(
      status: 'rejected',
      reviewedBy: reviewerId,
      reviewedAt: nowIso,
      reviewNote: note.trim().isEmpty ? 'Chưa xác minh được giao dịch MoMo.' : note.trim(),
    );
    _paymentOrders[orderId] = rejected;
    _pushNotification(
      order.userId,
      title: 'Đơn nâng cấp chưa được duyệt',
      body: 'Đơn ${order.transferContent} bị từ chối: ${rejected.reviewNote}',
    );
    return PaymentOrderMutationResult(status: MutationStatus.ok, order: rejected);
  }

  @override
  Future<PaymentOrderMutationResult> confirmPaymentOrderByWebhook({
    required String orderId,
    required int amountVnd,
    required String transId,
  }) async {
    final order = await getPaymentOrderById(orderId);
    if (order == null) {
      return const PaymentOrderMutationResult(status: MutationStatus.notFound);
    }
    if (order.amountVnd != amountVnd) {
      return PaymentOrderMutationResult(status: MutationStatus.conflict, order: order);
    }
    if (order.status == 'paid') {
      final user = await getUserProfile(order.userId);
      return PaymentOrderMutationResult(status: MutationStatus.ok, order: order, user: user);
    }
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final paid = order.copyWith(
      status: 'paid',
      paidAt: nowIso,
      proofReference: transId,
      reviewedBy: 'momo_ipn',
      reviewedAt: nowIso,
      reviewNote: 'Xác nhận tự động qua MoMo IPN',
    );
    _paymentOrders[orderId] = paid;
    final user = await upgradeToPlus(order.userId, planCode: order.planCode);
    _pushNotification(
      order.userId,
      title: 'Thanh toán MoMo thành công!',
      body: 'Gói ${order.planName} đã được kích hoạt tự động.',
    );
    return PaymentOrderMutationResult(status: MutationStatus.ok, order: paid, user: user);
  }

  @override
  Future<MomoPaymentConfig> getMomoPaymentConfig() async => _momoConfig;

  @override
  Future<MomoPaymentConfig> updateMomoPaymentConfig({
    String? mode,
    String? walletName,
    String? walletPhone,
    String? instructions,
    bool? hasCustomQrImage,
  }) async {
    _momoConfig = _momoConfig.copyWith(
      mode: mode,
      walletName: walletName,
      walletPhone: walletPhone,
      instructions: instructions,
      hasCustomQrImage: hasCustomQrImage,
      updatedAt: DateTime.now().toUtc().toIso8601String(),
    );
    return _momoConfig;
  }

  void _pushNotification(
    String userId, {
    required String title,
    required String body,
  }) {
    final list = _notifications.putIfAbsent(userId, () => <NotificationItem>[]);
    list.insert(
      0,
      NotificationItem(
        id: 'ntf_${++_idSeq}',
        title: title,
        body: body,
        unread: true,
        createdAt: DateTime.now().toUtc().toIso8601String(),
      ),
    );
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

    final matches = await getTasteMatches(userId: userId, moodSlug: moodSlug);
    final featuredTracks = userId.isEmpty
        ? const <TrackItem>[]
        : _tracks.values
            .where((t) => t.ownerUserId == userId)
            .where((t) => moodSlug == 'for_you' || t.moodTags.contains(moodSlug))
            .map((t) => _hydrateTrack(userId, t))
            .toList();

    final visibleTracks = userId.isEmpty
        ? const <TrackItem>[]
        : _tracks.values
            .where((t) => _canViewTrack(userId, t))
            .where((t) => moodSlug == 'for_you' || t.moodTags.contains(moodSlug))
            .map((t) => _hydrateTrack(userId, t))
            .toList();

    final user = _users[userId];
    final seenRecent = <String>{};
    final recentlyPlayed = <TrackItem>[];
    for (final entry in (_listeningHistory[userId] ?? const <ListeningHistoryEntry>[])) {
      if (seenRecent.add(entry.track.id)) {
        final raw = _tracks[entry.track.id];
        if (raw != null && _canViewTrack(userId, raw)) {
          recentlyPlayed.add(_hydrateTrack(userId, raw));
          if (recentlyPlayed.length >= 12) break;
        }
      }
    }

    final genreWeights = <String, int>{};
    final artistWeights = <String, int>{};
    if (user != null) {
      for (final tid in user.likedTrackIds) {
        final t = _tracks[tid];
        if (t != null) {
          genreWeights[t.genreSlug] = (genreWeights[t.genreSlug] ?? 0) + 5;
          artistWeights[t.artistName] = (artistWeights[t.artistName] ?? 0) + 4;
        }
      }
      for (final tid in user.downloadedTrackIds) {
        final t = _tracks[tid];
        if (t != null) {
          genreWeights[t.genreSlug] = (genreWeights[t.genreSlug] ?? 0) + 4;
          artistWeights[t.artistName] = (artistWeights[t.artistName] ?? 0) + 3;
        }
      }
      for (final entry in (_listeningHistory[userId] ?? const <ListeningHistoryEntry>[]).take(30)) {
        genreWeights[entry.track.genreSlug] = (genreWeights[entry.track.genreSlug] ?? 0) + 2;
        artistWeights[entry.track.artistName] = (artistWeights[entry.track.artistName] ?? 0) + 2;
      }
    }

    final nowUtc = DateTime.now().toUtc();
    final sortedRecommended = [...visibleTracks]
      ..sort((a, b) {
        int freshness(TrackItem t) {
          final dt = DateTime.tryParse(t.createdAt);
          if (dt == null) return 0;
          final ageDays = nowUtc.difference(dt.toUtc()).inDays;
          return ageDays <= 7 ? 4 : (ageDays <= 30 ? 2 : 0);
        }

        int score(TrackItem t) =>
            (genreWeights[t.genreSlug] ?? 0) +
            (artistWeights[t.artistName] ?? 0) +
            (t.isLiked ? 3 : 0) +
            (t.isDownloaded ? 2 : 0) +
            t.downloadCount +
            t.playCount +
            freshness(t) -
            (t.skipCount * 3);
        return score(b).compareTo(score(a));
      });
    final recommendedTracks = _diversifyByArtist(sortedRecommended);

    final topDownloadedTracks = visibleTracks
        .where((t) => (user?.downloadCounts[t.id] ?? 0) > 0 || t.downloadCount > 0)
        .toList()
      ..sort((a, b) {
        final aScore = (user?.downloadCounts[a.id] ?? 0) * 10 + a.downloadCount;
        final bScore = (user?.downloadCounts[b.id] ?? 0) * 10 + b.downloadCount;
        return bScore.compareTo(aScore);
      });

    final trendingPublicTracks = _tracks.values
        .where((t) => t.visibility == 'public')
        .map((t) => _hydrateTrack(userId, t))
        .toList()
      ..sort((a, b) => (b.playCount + b.downloadCount * 2 - b.skipCount)
          .compareTo(a.playCount + a.downloadCount * 2 - a.skipCount));

    return DiscoverPayload(
      moods: moods,
      heroMix: matches.isNotEmpty ? matches.first : null,
      tasteMatches: matches,
      featuredTracks: featuredTracks,
      recentlyPlayed: recentlyPlayed,
      recommendedTracks: recommendedTracks.take(12).toList(),
      topDownloadedTracks: topDownloadedTracks.take(12).toList(),
      trendingPublicTracks: trendingPublicTracks.take(12).toList(),
    );
  }

  List<TrackItem> _diversifyByArtist(List<TrackItem> ranked) {
    if (ranked.length <= 2) return ranked;
    final remaining = [...ranked];
    final result = <TrackItem>[];
    String? lastArtist;
    while (remaining.isNotEmpty) {
      var pickIdx = 0;
      if (lastArtist != null) {
        final altIdx = remaining.indexWhere((t) => t.artistName != lastArtist);
        if (altIdx != -1) {
          pickIdx = altIdx;
        }
      }
      final picked = remaining.removeAt(pickIdx);
      result.add(picked);
      lastArtist = picked.artistName;
    }
    return result;
  }

  @override
  Future<List<PlaylistItem>> getTasteMatches({
    required String userId,
    String moodSlug = 'for_you',
    int limit = 20,
    int offset = 0,
  }) async {
    final filtered = _playlists.values
        .where((p) => p.isPublic || p.ownerId == userId)
        .where((p) => moodSlug == 'for_you' || p.moodSlug == moodSlug)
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
        .where((t) => _canViewTrack(userId, t) && t.genreSlug == slug)
        .map((t) => _hydrateTrack(userId, t))
        .toList();
    final playlists = _playlists.values
        .where((p) => p.isPublic || p.ownerId == userId)
        .where((p) => p.genreLabel.toLowerCase().contains(genre!.name.split(' ').first.toLowerCase()))
        .map((p) => _hydratePlaylist(userId, p))
        .toList();

    return {
      'genre': genre.toJson(),
      'tracks': tracks.map((t) => t.toJson(viewerUserId: userId)).toList(),
      'playlists': playlists.map((p) => p.toJson()).toList(),
    };
  }

  static String _foldVi(String input) {
    final s = input.toLowerCase();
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

  @override
  Future<Map<String, dynamic>> search({
    required String userId,
    required String query,
    String type = 'all',
  }) async {
    final q = _foldVi(query.trim());
    final matchedTracks = (type == 'all' || type == 'track')
        ? _tracks.values
            .where((t) => _canViewTrack(userId, t))
            .where((t) =>
                q.isEmpty ||
                _foldVi(t.title).contains(q) ||
                _foldVi(t.artistName).contains(q) ||
                _foldVi(t.genreSlug).contains(q))
            .map((t) => _hydrateTrack(userId, t))
            .toList()
        : const <TrackItem>[];

    final matchedPlaylists = (type == 'all' || type == 'playlist')
        ? _playlists.values
            .where((p) => p.isPublic || p.ownerId == userId)
            .where((p) =>
                q.isEmpty ||
                _foldVi(p.title).contains(q) ||
                _foldVi(p.curatorName).contains(q) ||
                _foldVi(p.genreLabel).contains(q))
            .map((p) => _hydratePlaylist(userId, p))
            .toList()
        : const <PlaylistItem>[];

    final matchedArtists = (type == 'all' || type == 'artist')
        ? _artists.values
            .where((a) => q.isEmpty || _foldVi(a.name).contains(q))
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
      'tracks': matchedTracks.map((t) => t.toJson(viewerUserId: userId)).toList(),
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
    final visible = _tracks.values.where((t) => _canViewTrack(userId, t)).toList();
    if (visible.isEmpty) return null;
    if (hint != null && hint.trim().isNotEmpty) {
      final h = hint.toLowerCase();
      for (final t in visible) {
        if (t.title.toLowerCase().contains(h) || t.artistName.toLowerCase().contains(h)) {
          return _hydrateTrack(userId, t);
        }
      }
    }
    return _hydrateTrack(userId, visible.first);
  }

  @override
  Future<TrackItem?> getTrack(String? userId, String trackId) async {
    final t = _tracks[trackId];
    if (t == null || !_canViewTrack(userId, t)) return null;
    return _hydrateTrack(userId, t);
  }

  @override
  Future<List<TrackItem>> getUserUploadedTracks(String userId) async {
    return _tracks.values
        .where((t) => t.ownerUserId == userId)
        .map((t) => _hydrateTrack(userId, t))
        .toList();
  }

  @override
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
  }) async {
    final item = TrackItem(
      id: trackId,
      ownerUserId: ownerUserId,
      title: title,
      artistId: 'art_user_$ownerUserId',
      artistName: artistName,
      albumTitle: albumTitle,
      durationMs: durationMs,
      filePath: filePath,
      originalFilename: originalFilename,
      mimeType: mimeType,
      fileSizeBytes: fileSizeBytes,
      visibility: visibility,
      createdAt: DateTime.now().toUtc().toIso8601String(),
      coverUrl: (coverUrl != null && coverUrl.trim().isNotEmpty)
          ? coverUrl.trim()
          : 'https://picsum.photos/seed/$trackId/400/400',
      genreSlug: genreSlug,
      moodTags: moodTags,
      playCount: 0,
      isLiked: false,
      isDownloaded: false,
      lyrics: lyrics,
    );
    _tracks[trackId] = item;
    return _hydrateTrack(ownerUserId, item);
  }

  @override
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
  }) async {
    final existing = _tracks[trackId];
    if (existing == null) return const TrackMutationResult(status: MutationStatus.notFound);
    if (existing.ownerUserId != userId) {
      return const TrackMutationResult(status: MutationStatus.forbidden);
    }
    final updated = existing.copyWith(
      title: title?.trim(),
      artistName: artistName?.trim(),
      albumTitle: albumTitle?.trim(),
      visibility: visibility,
      genreSlug: genreSlug,
      coverUrl: coverUrl?.trim(),
      lyrics: lyrics,
    );
    _tracks[trackId] = updated;
    return TrackMutationResult(
      status: MutationStatus.ok,
      track: _hydrateTrack(userId, updated),
    );
  }

  @override
  Future<TrackMutationResult> deleteUploadedTrack(String userId, String trackId) async {
    final existing = _tracks[trackId];
    if (existing == null) return const TrackMutationResult(status: MutationStatus.notFound);
    if (existing.ownerUserId != userId) {
      return const TrackMutationResult(status: MutationStatus.forbidden);
    }
    _tracks.remove(trackId);
    for (final u in _users.values) {
      u.likedTrackIds.remove(trackId);
      u.downloadedTrackIds.remove(trackId);
    }
    for (final pl in _playlists.values) {
      pl.trackIds.remove(trackId);
      pl.displayTrackCount = pl.trackIds.length;
    }
    return TrackMutationResult(status: MutationStatus.ok, track: existing);
  }

  final Map<String, List<LyricLine>> _cachedLyricsByTrackId = {};

  @override
  Future<List<LyricLine>> getTrackLyrics(String trackId) async {
    final trackLyrics = _tracks[trackId]?.lyrics;
    if (trackLyrics != null && trackLyrics.isNotEmpty) return trackLyrics;
    return _cachedLyricsByTrackId[trackId] ?? const [];
  }

  @override
  Future<void> saveCachedTrackLyrics(String trackId, List<LyricLine> lyrics) async {
    final existing = _tracks[trackId];
    if (existing != null) {
      _tracks[trackId] = TrackItem(
        id: existing.id,
        ownerUserId: existing.ownerUserId,
        title: existing.title,
        artistId: existing.artistId,
        artistName: existing.artistName,
        albumId: existing.albumId,
        albumTitle: existing.albumTitle,
        durationMs: existing.durationMs,
        coverUrl: existing.coverUrl,
        genreSlug: existing.genreSlug,
        moodTags: existing.moodTags,
        filePath: existing.filePath,
        originalFilename: existing.originalFilename,
        mimeType: existing.mimeType,
        fileSizeBytes: existing.fileSizeBytes,
        visibility: existing.visibility,
        sourceType: existing.sourceType,
        externalStreamUrl: existing.externalStreamUrl,
        externalUrl: existing.externalUrl,
        isLiked: existing.isLiked,
        isDownloaded: existing.isDownloaded,
        lyrics: lyrics,
        playCount: existing.playCount,
        downloadCount: existing.downloadCount,
        createdAt: existing.createdAt,
      );
    }
    if (lyrics.isEmpty) {
      _cachedLyricsByTrackId.remove(trackId);
    } else {
      _cachedLyricsByTrackId[trackId] = List<LyricLine>.from(lyrics);
    }
  }

  @override
  Future<List<TrackItem>> getRadioTracks({
    required String userId,
    required String seedTrackId,
    int limit = 15,
  }) async {
    final seed = _tracks[seedTrackId];
    final visible = _tracks.values.where((t) => _canViewTrack(userId, t)).toList();
    if (visible.isEmpty) return const [];
    visible.sort((a, b) {
      int score(TrackItem t) {
        if (t.id == seedTrackId) return 1000;
        var s = t.playCount + t.downloadCount;
        if (seed != null) {
          if (t.genreSlug == seed.genreSlug) s += 20;
          if (t.artistName == seed.artistName) s += 15;
        }
        return s;
      }
      return score(b).compareTo(score(a));
    });
    return visible.take(limit).map((t) => _hydrateTrack(userId, t)).toList();
  }

  @override
  Future<void> reportTrack({
    required String userId,
    required String trackId,
    required String reason,
  }) async {
    _trackReports.add({
      'id': 'rpt_${++_idSeq}',
      'userId': userId,
      'trackId': trackId,
      'reason': reason,
      'createdAt': DateTime.now().toUtc().toIso8601String(),
    });
  }

  @override
  Future<void> recordPlayEvent({
    required String userId,
    required String trackId,
    required int playedMs,
    required String source,
    bool skipped = false,
  }) async {
    final t = _tracks[trackId];
    if (t == null || !_canViewTrack(userId, t)) return;
    if (skipped) {
      _tracks[trackId] = t.copyWith(skipCount: t.skipCount + 1);
      return;
    }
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
        .where((t) => t.albumId == albumId && _canViewTrack(userId, t))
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
          currentTrackId: null,
          positionMs: 0,
          isPlaying: false,
          queueTrackIds: [],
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
        .where((p) => p.ownerId == userId)
        .where((p) {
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

    return LibraryOverview(
      likedCount: liked.length,
      downloadedCount: downloaded.length,
      playlists: playlists,
      likedTracks: liked,
      downloadedTracks: downloaded,
      followedArtists: followedArtists,
      albums: _albums.values.toList(),
    );
  }

  @override
  Future<List<TrackItem>> getLikedTracks(String userId) async {
    final u = _users[userId];
    if (u == null) return const [];
    return u.likedTrackIds
        .map((id) => _tracks[id])
        .whereType<TrackItem>()
        .where((t) => _canViewTrack(userId, t))
        .map((t) => _hydrateTrack(userId, t))
        .toList();
  }

  @override
  Future<bool> setTrackLiked(String userId, String trackId, bool liked) async {
    final u = _users[userId];
    final t = _tracks[trackId];
    if (u == null || t == null || !_canViewTrack(userId, t)) return false;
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
        .where((t) => _canViewTrack(userId, t))
        .map((t) => _hydrateTrack(userId, t))
        .toList();
  }

  @override
  Future<bool> setTrackDownloaded(String userId, String trackId, bool downloaded) async {
    final u = _users[userId];
    final t = _tracks[trackId];
    if (u == null || t == null || !_canViewTrack(userId, t)) return false;
    if (downloaded) {
      u.downloadedTrackIds.add(trackId);
      u.downloadCounts[trackId] = (u.downloadCounts[trackId] ?? 0) + 1;
      _tracks[trackId] = t.copyWith(downloadCount: t.downloadCount + 1);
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
    bool isPublic = false,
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
    final track = _tracks[trackId];
    if (state == null || track == null || !_canViewTrack(userId, track)) {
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
  Future<PlaylistMutationResult> reorderPlaylistTracks({
    required String userId,
    required String playlistId,
    required List<String> trackIds,
  }) async {
    final state = _playlists[playlistId];
    if (state == null) {
      return const PlaylistMutationResult(status: MutationStatus.notFound);
    }
    if (state.ownerId != userId || state.isEditorial) {
      return const PlaylistMutationResult(status: MutationStatus.forbidden);
    }
    final existingSet = state.trackIds.toSet();
    final reordered = <String>[];
    final seen = <String>{};
    for (final id in trackIds) {
      if (existingSet.contains(id) && seen.add(id)) {
        reordered.add(id);
      }
    }
    for (final id in state.trackIds) {
      if (seen.add(id)) {
        reordered.add(id);
      }
    }
    state.trackIds
      ..clear()
      ..addAll(reordered);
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
      final t = _tracks[trackId];
      if (t != null && _canViewTrack(userId, t)) {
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

  @override
  Future<PublicUserProfileView?> getPublicUserProfile(
    String viewerUserId,
    String targetUserId,
  ) async {
    final target = _users[targetUserId];
    if (target == null) return null;
    final isSelf = viewerUserId == targetUserId;
    final visibleTracks = _tracks.values
        .where((t) => t.ownerUserId == targetUserId && (isSelf || t.visibility == 'public'))
        .map((t) => _hydrateTrack(viewerUserId, t))
        .toList();
    return PublicUserProfileView(
      userId: target.id,
      displayName: target.displayName,
      handle: target.handle,
      avatarUrl: target.avatarUrl,
      planTier: target.planTier,
      isSelf: isSelf,
      tracks: visibleTracks,
    );
  }

  ListeningRoom _hydrateRoom(String viewerUserId, _ListeningRoomState state) {
    final host = _users[state.hostUserId];
    TrackItem? current;
    if (state.currentTrackId != null) {
      final candidate = _tracks[state.currentTrackId!];
      if (candidate != null && candidate.visibility == 'public') {
        current = _hydrateTrack(viewerUserId, candidate);
      }
    }
    final hydratedQueue = state.queueTrackIds
        .map((id) => _tracks[id])
        .whereType<TrackItem>()
        .where((t) => t.visibility == 'public')
        .map((t) => _hydrateTrack(viewerUserId, t))
        .toList();
    final members = state.memberIds
        .map((uid) => _users[uid])
        .whereType<_UserState>()
        .map((u) {
          final pubCount = _tracks.values
              .where((t) => t.ownerUserId == u.id && t.visibility == 'public')
              .length;
          return ListeningRoomMember(
            userId: u.id,
            displayName: u.displayName,
            handle: u.handle,
            avatarUrl: u.avatarUrl,
            isHost: u.id == state.hostUserId,
            publicTrackCount: pubCount,
          );
        })
        .toList();

    final availableTracks = _tracks.values
        .where((t) => t.visibility == 'public' && state.memberIds.contains(t.ownerUserId))
        .map((t) => _hydrateTrack(viewerUserId, t))
        .toList();

    return ListeningRoom(
      id: state.id,
      code: state.code,
      name: state.name,
      hostUserId: state.hostUserId,
      hostDisplayName: host?.displayName ?? 'Host',
      isActive: state.isActive,
      isJoined: state.memberIds.contains(viewerUserId),
      allowMemberControl: state.allowMemberControl,
      isPlaying: current != null && state.isPlaying,
      positionMs: state.positionMs,
      updatedAt: state.updatedAt.toUtc().toIso8601String(),
      currentTrack: current,
      queue: hydratedQueue,
      availableTracks: availableTracks,
      members: members,
      messages: List.unmodifiable(state.messages),
    );
  }

  @override
  Future<List<ListeningRoom>> listListeningRooms(String userId) async {
    return _rooms.values
        .where((r) => r.isActive)
        .toList()
        .reversed
        .map((r) => _hydrateRoom(userId, r))
        .toList();
  }

  @override
  Future<ListeningRoom> createListeningRoom({
    required String userId,
    required String name,
  }) async {
    final seq = ++_idSeq;
    final id = 'room_$seq';
    final code = 'DRM${(100 + seq).toString()}';
    final state = _ListeningRoomState(
      id: id,
      code: code,
      name: name.trim().isEmpty ? 'Phòng nghe Dream #$seq' : name.trim(),
      hostUserId: userId,
      memberIds: {userId},
    );
    _rooms[id] = state;
    return _hydrateRoom(userId, state);
  }

  @override
  Future<RoomMutationResult> joinListeningRoom({
    required String userId,
    String? roomId,
    String? code,
  }) async {
    _ListeningRoomState? target;
    if (roomId != null && roomId.trim().isNotEmpty) {
      target = _rooms[roomId.trim()];
    } else if (code != null && code.trim().isNotEmpty) {
      final norm = code.trim().toUpperCase();
      for (final r in _rooms.values) {
        if (r.isActive && r.code.toUpperCase() == norm) {
          target = r;
          break;
        }
      }
    }
    if (target == null || !target.isActive) {
      return const RoomMutationResult(
        status: MutationStatus.notFound,
        errorCode: 'ROOM_NOT_FOUND',
        errorMessage: 'Không tìm thấy phòng nghe nhạc.',
      );
    }
    target.memberIds.add(userId);
    target.updatedAt = DateTime.now().toUtc();
    return RoomMutationResult(
      status: MutationStatus.ok,
      room: _hydrateRoom(userId, target),
    );
  }

  @override
  Future<RoomMutationResult> getListeningRoom({
    required String userId,
    required String roomId,
  }) async {
    final room = _rooms[roomId];
    if (room == null || !room.isActive) {
      return const RoomMutationResult(
        status: MutationStatus.notFound,
        errorCode: 'ROOM_NOT_FOUND',
        errorMessage: 'Không tìm thấy phòng nghe nhạc.',
      );
    }
    if (!room.memberIds.contains(userId)) {
      return const RoomMutationResult(
        status: MutationStatus.forbidden,
        errorCode: 'NOT_A_MEMBER',
        errorMessage: 'Bạn chưa tham gia phòng nghe này.',
      );
    }
    return RoomMutationResult(
      status: MutationStatus.ok,
      room: _hydrateRoom(userId, room),
    );
  }

  @override
  Future<RoomMutationResult> leaveListeningRoom({
    required String userId,
    required String roomId,
  }) async {
    final room = _rooms[roomId];
    if (room == null) {
      return const RoomMutationResult(status: MutationStatus.notFound);
    }
    room.memberIds.remove(userId);
    if (room.memberIds.isEmpty) {
      room.isActive = false;
      room.isPlaying = false;
    } else if (room.hostUserId == userId) {
      room.hostUserId = room.memberIds.first;
    }
    room.updatedAt = DateTime.now().toUtc();
    return RoomMutationResult(
      status: MutationStatus.ok,
      room: _hydrateRoom(userId, room),
    );
  }

  @override
  Future<RoomMutationResult> enqueueTrackInRoom({
    required String userId,
    required String roomId,
    required String trackId,
  }) async {
    final room = _rooms[roomId];
    if (room == null || !room.isActive) {
      return const RoomMutationResult(status: MutationStatus.notFound);
    }
    if (!room.memberIds.contains(userId)) {
      return const RoomMutationResult(status: MutationStatus.forbidden);
    }
    final track = _tracks[trackId];
    if (track == null) {
      return const RoomMutationResult(
        status: MutationStatus.notFound,
        errorCode: 'TRACK_NOT_FOUND',
        errorMessage: 'Không tìm thấy bài hát.',
      );
    }
    if (track.visibility != 'public') {
      return const RoomMutationResult(
        status: MutationStatus.forbidden,
        errorCode: 'TRACK_PRIVATE',
        errorMessage: 'Chỉ có thể chia sẻ bài hát đang ở chế độ Công khai (Public).',
      );
    }
    if (!room.queueTrackIds.contains(trackId)) {
      room.queueTrackIds.add(trackId);
    }
    if (room.currentTrackId == null || _tracks[room.currentTrackId!]?.visibility != 'public') {
      room.currentTrackId = trackId;
      room.positionMs = 0;
      room.isPlaying = true;
    }
    room.updatedAt = DateTime.now().toUtc();
    return RoomMutationResult(
      status: MutationStatus.ok,
      room: _hydrateRoom(userId, room),
    );
  }

  @override
  Future<RoomMutationResult> updateRoomPlayback({
    required String userId,
    required String roomId,
    String? trackId,
    bool? isPlaying,
    int? positionMs,
  }) async {
    final room = _rooms[roomId];
    if (room == null || !room.isActive) {
      return const RoomMutationResult(status: MutationStatus.notFound);
    }
    if (!room.memberIds.contains(userId)) {
      return const RoomMutationResult(status: MutationStatus.forbidden);
    }
    if (!room.allowMemberControl && room.hostUserId != userId) {
      return const RoomMutationResult(
        status: MutationStatus.forbidden,
        errorCode: 'HOST_ONLY_CONTROL',
        errorMessage: 'Chỉ chủ phòng mới được điều khiển phát nhạc (trừ khi bật chế độ mọi người cùng điều khiển).',
      );
    }
    if (trackId != null) {
      final track = _tracks[trackId];
      if (track == null) {
        return const RoomMutationResult(status: MutationStatus.notFound);
      }
      if (track.visibility != 'public') {
        return const RoomMutationResult(
          status: MutationStatus.forbidden,
          errorCode: 'TRACK_PRIVATE',
          errorMessage: 'Bài hát phải ở chế độ Công khai (Public) để phát trong nhóm.',
        );
      }
      room.currentTrackId = trackId;
      if (!room.queueTrackIds.contains(trackId)) {
        room.queueTrackIds.add(trackId);
      }
    }
    if (isPlaying != null) room.isPlaying = isPlaying;
    if (positionMs != null) room.positionMs = positionMs < 0 ? 0 : positionMs;
    room.updatedAt = DateTime.now().toUtc();
    return RoomMutationResult(
      status: MutationStatus.ok,
      room: _hydrateRoom(userId, room),
    );
  }

  @override
  Future<RoomMutationResult> sendRoomMessage({
    required String userId,
    required String roomId,
    required String message,
  }) async {
    final room = _rooms[roomId];
    final user = _users[userId];
    if (room == null || !room.isActive || user == null) {
      return const RoomMutationResult(status: MutationStatus.notFound);
    }
    if (!room.memberIds.contains(userId)) {
      return const RoomMutationResult(status: MutationStatus.forbidden);
    }
    final clean = message.trim();
    if (clean.isNotEmpty) {
      room.messages.add(
        ListeningRoomMessage(
          id: 'rmsg_${++_idSeq}',
          userId: userId,
          displayName: user.displayName,
          message: clean,
          createdAt: DateTime.now().toUtc().toIso8601String(),
        ),
      );
      if (room.messages.length > 50) {
        room.messages.removeAt(0);
      }
      room.updatedAt = DateTime.now().toUtc();
    }
    return RoomMutationResult(
      status: MutationStatus.ok,
      room: _hydrateRoom(userId, room),
    );
  }

  @override
  Future<RoomMutationResult> updateListeningRoom({
    required String userId,
    required String roomId,
    String? name,
    bool? allowMemberControl,
    String? newHostUserId,
  }) async {
    final room = _rooms[roomId];
    if (room == null || !room.isActive) {
      return const RoomMutationResult(
        status: MutationStatus.notFound,
        errorCode: 'ROOM_NOT_FOUND',
        errorMessage: 'Không tìm thấy phòng nghe nhạc.',
      );
    }
    if (room.hostUserId != userId) {
      return const RoomMutationResult(
        status: MutationStatus.forbidden,
        errorCode: 'HOST_REQUIRED',
        errorMessage: 'Chỉ chủ phòng mới được chỉnh sửa cài đặt phòng.',
      );
    }
    if (name != null && name.trim().isNotEmpty) {
      room.name = name.trim();
    }
    if (allowMemberControl != null) {
      room.allowMemberControl = allowMemberControl;
    }
    if (newHostUserId != null && newHostUserId.trim().isNotEmpty) {
      final candidate = newHostUserId.trim();
      if (!room.memberIds.contains(candidate)) {
        return const RoomMutationResult(
          status: MutationStatus.conflict,
          errorCode: 'TARGET_NOT_MEMBER',
          errorMessage: 'Người nhận quyền chủ phòng phải đang ở trong phòng.',
        );
      }
      room.hostUserId = candidate;
    }
    room.updatedAt = DateTime.now().toUtc();
    return RoomMutationResult(
      status: MutationStatus.ok,
      room: _hydrateRoom(userId, room),
    );
  }

  @override
  Future<RoomMutationResult> deleteListeningRoom({
    required String userId,
    required String roomId,
  }) async {
    final room = _rooms[roomId];
    if (room == null || !room.isActive) {
      return const RoomMutationResult(
        status: MutationStatus.notFound,
        errorCode: 'ROOM_NOT_FOUND',
        errorMessage: 'Không tìm thấy phòng nghe nhạc.',
      );
    }
    if (room.hostUserId != userId) {
      return const RoomMutationResult(
        status: MutationStatus.forbidden,
        errorCode: 'HOST_REQUIRED',
        errorMessage: 'Chỉ chủ phòng mới được xóa/đóng phòng.',
      );
    }
    room.isActive = false;
    room.isPlaying = false;
    room.memberIds.clear();
    room.updatedAt = DateTime.now().toUtc();
    return RoomMutationResult(
      status: MutationStatus.ok,
      room: _hydrateRoom(userId, room),
    );
  }

  @override
  Future<AdminDashboardStats> getAdminDashboardStats() async {
    final uploaded = _tracks.values.toList();
    final external = _externalTracksCache.values.toList();
    final publicUploaded = uploaded.where((t) => t.visibility == 'public').length;
    final privateUploaded = uploaded.length - publicUploaded;

    final bySource = <String, int>{'upload': uploaded.length};
    final byGenre = <String, int>{};

    var totalAudioBytes = 0;
    var totalPlays = 0;
    var totalDownloads = 0;
    for (final t in uploaded) {
      totalAudioBytes += t.fileSizeBytes;
      totalPlays += t.playCount;
      totalDownloads += t.downloadCount;
      final g = t.genreSlug.isEmpty ? 'other' : t.genreSlug;
      byGenre[g] = (byGenre[g] ?? 0) + 1;
    }
    for (final t in external) {
      final src = t.sourceType.isEmpty ? 'external' : t.sourceType;
      bySource[src] = (bySource[src] ?? 0) + 1;
      final g = t.genreSlug.isEmpty ? 'other' : t.genreSlug;
      byGenre[g] = (byGenre[g] ?? 0) + 1;
    }

    var totalWallpaperBytes = 0;
    for (final list in _userWallpapers.values) {
      for (final w in list) {
        totalWallpaperBytes += w.fileSizeBytes;
      }
    }

    var plusUsers = 0;
    var verifiedUsers = 0;
    var adminUsers = 0;
    for (final u in _users.values) {
      if (u.planTier == 'plus') plusUsers++;
      if (u.emailVerified) verifiedUsers++;
      if (u.role == 'admin') adminUsers++;
    }

    var pendingOrders = 0;
    var paidOrders = 0;
    var totalRevenueVnd = 0;
    for (final o in _paymentOrders.values) {
      if (o.status == 'awaiting_review' || o.status == 'pending') pendingOrders++;
      if (o.status == 'paid') {
        paidOrders++;
        totalRevenueVnd += o.amountVnd;
      }
    }

    final recentUploaded = [...uploaded]
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return AdminDashboardStats(
      totalTracks: uploaded.length + external.length,
      uploadedTracksCount: uploaded.length,
      publicUploadedTracksCount: publicUploaded,
      privateUploadedTracksCount: privateUploaded,
      externalTracksCount: external.length,
      tracksBySource: bySource,
      tracksByGenre: byGenre,
      totalUsers: _users.length,
      plusUsers: plusUsers,
      verifiedUsers: verifiedUsers,
      adminUsers: adminUsers,
      totalPlaylists: _playlists.length,
      activeRoomsCount: _rooms.values.where((r) => r.isActive).length,
      pendingPaymentOrdersCount: pendingOrders,
      paidOrdersCount: paidOrders,
      totalRevenueVnd: totalRevenueVnd,
      totalReportsCount: _trackReports.length,
      totalAudioBytes: totalAudioBytes,
      totalWallpaperBytes: totalWallpaperBytes,
      totalPlays: totalPlays,
      totalDownloads: totalDownloads,
      recentUploadedTracks: recentUploaded.take(6).toList(),
    );
  }

  @override
  Future<UserListeningInsights> getUserListeningInsights(
    String userId, {
    int days = 30,
  }) async {
    final user = _users[userId];
    final cutoff = days > 0 ? DateTime.now().toUtc().subtract(Duration(days: days)) : null;
    final entries = (_listeningHistory[userId] ?? const <ListeningHistoryEntry>[])
        .where((e) {
          if (cutoff == null) return true;
          final dt = DateTime.tryParse(e.playedAt);
          return dt == null || !dt.toUtc().isBefore(cutoff);
        })
        .toList();

    final trackCounts = <String, int>{};
    final artistCounts = <String, int>{};
    final genreCounts = <String, int>{};
    final hourCounts = <int, int>{};
    var totalMs = 0;

    for (final e in entries) {
      final tid = e.track.id;
      trackCounts[tid] = (trackCounts[tid] ?? 0) + 1;
      artistCounts[e.track.artistName] = (artistCounts[e.track.artistName] ?? 0) + 1;
      genreCounts[e.track.genreSlug] = (genreCounts[e.track.genreSlug] ?? 0) + 1;
      totalMs += e.playedMs > 0 ? e.playedMs : 30000;
      final dt = DateTime.tryParse(e.playedAt)?.toLocal();
      if (dt != null) {
        hourCounts[dt.hour] = (hourCounts[dt.hour] ?? 0) + 1;
      }
    }

    final sortedArtists = artistCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final sortedGenres = genreCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final sortedHours = hourCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final sortedTrackIds = trackCounts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final topTracks = <TrackItem>[];
    for (final kv in sortedTrackIds.take(5)) {
      final raw = _tracks[kv.key];
      if (raw != null && _canViewTrack(userId, raw)) {
        topTracks.add(_hydrateTrack(userId, raw));
      }
    }

    final peakHour = sortedHours.isNotEmpty ? sortedHours.first.key : 21;
    final totalMinutes = totalMs > 0 ? (totalMs / 60000).ceil() : 0;

    return UserListeningInsights(
      periodDays: days,
      totalPlays: entries.length,
      totalMinutes: totalMinutes,
      uniqueTracksCount: trackCounts.length,
      topGenre: sortedGenres.isNotEmpty ? sortedGenres.first.key : 'indie-viet',
      peakHour: peakHour,
      peakHourLabel: UserListeningInsights.formatPeakHourLabel(peakHour),
      likedCount: user?.likedTrackIds.length ?? 0,
      downloadedCount: user?.downloadedTrackIds.length ?? 0,
      topArtists: sortedArtists
          .take(5)
          .map((e) => TopArtistStat(artistName: e.key, playCount: e.value))
          .toList(),
      topTracks: topTracks,
    );
  }

  final Map<String, List<UserWallpaperItem>> _userWallpapers = {};
  final Map<String, UserWallpaperSettings> _userWallpaperSettings = {};
  final Map<String, TrackItem> _externalTracksCache = {};

  @override
  Future<UserWallpapersPayload> getUserWallpapers(String userId) async {
    final items = List<UserWallpaperItem>.from(_userWallpapers[userId] ?? const []);
    final settings =
        _userWallpaperSettings[userId] ?? const UserWallpaperSettings();
    return UserWallpapersPayload(settings: settings, items: items);
  }

  @override
  Future<UserWallpaperItem?> getWallpaperById(String wallpaperId) async {
    for (final list in _userWallpapers.values) {
      for (final item in list) {
        if (item.id == wallpaperId) return item;
      }
    }
    return null;
  }

  @override
  Future<UserWallpaperItem> createUserWallpaper({
    required String wallpaperId,
    required String userId,
    required String name,
    required String mediaType,
    required String mimeType,
    required String filePath,
    required int fileSizeBytes,
  }) async {
    final created = UserWallpaperItem(
      id: wallpaperId,
      userId: userId,
      name: name,
      mediaType: mediaType,
      mimeType: mimeType,
      filePath: filePath,
      fileSizeBytes: fileSizeBytes,
      createdAt: DateTime.now().toUtc().toIso8601String(),
    );
    final list = _userWallpapers.putIfAbsent(userId, () => <UserWallpaperItem>[]);
    list.insert(0, created);
    final prev = _userWallpaperSettings[userId] ?? const UserWallpaperSettings();
    _userWallpaperSettings[userId] = prev.copyWith(
      activeWallpaperId: wallpaperId,
      motionEnabled: mediaType == 'video' ? true : prev.motionEnabled,
    );
    return created;
  }

  @override
  Future<UserWallpaperItem?> renameUserWallpaper({
    required String userId,
    required String wallpaperId,
    required String name,
  }) async {
    final list = _userWallpapers[userId];
    if (list == null) return null;
    final idx = list.indexWhere((w) => w.id == wallpaperId);
    if (idx == -1) return null;
    final old = list[idx];
    final updated = UserWallpaperItem(
      id: old.id,
      userId: old.userId,
      name: name,
      mediaType: old.mediaType,
      mimeType: old.mimeType,
      filePath: old.filePath,
      fileSizeBytes: old.fileSizeBytes,
      createdAt: old.createdAt,
    );
    list[idx] = updated;
    return updated;
  }

  @override
  Future<UserWallpaperItem?> deleteUserWallpaper({
    required String userId,
    required String wallpaperId,
  }) async {
    final list = _userWallpapers[userId];
    if (list == null) return null;
    final idx = list.indexWhere((w) => w.id == wallpaperId);
    if (idx == -1) return null;
    final removed = list.removeAt(idx);
    final prev = _userWallpaperSettings[userId] ?? const UserWallpaperSettings();
    if (prev.activeWallpaperId == wallpaperId) {
      _userWallpaperSettings[userId] = prev.copyWith(
        activeWallpaperId: list.isNotEmpty ? list.first.id : 'none',
      );
    }
    return removed;
  }

  @override
  Future<List<UserWallpaperItem>> clearUserWallpapers(String userId) async {
    final removed = List<UserWallpaperItem>.from(_userWallpapers[userId] ?? const []);
    _userWallpapers[userId] = <UserWallpaperItem>[];
    final prev = _userWallpaperSettings[userId] ?? const UserWallpaperSettings();
    if (removed.any((w) => w.id == prev.activeWallpaperId)) {
      _userWallpaperSettings[userId] = prev.copyWith(activeWallpaperId: 'none');
    }
    return removed;
  }

  @override
  Future<UserWallpaperSettings> updateUserWallpaperSettings({
    required String userId,
    String? activeWallpaperId,
    String? tone,
    String? fitMode,
    bool? motionEnabled,
    double? dimOpacity,
    double? blurSigma,
    double? glassOpacity,
  }) async {
    final prev = _userWallpaperSettings[userId] ?? const UserWallpaperSettings();
    final next = prev.copyWith(
      activeWallpaperId: activeWallpaperId,
      tone: tone,
      fitMode: fitMode,
      motionEnabled: motionEnabled,
      dimOpacity: dimOpacity,
      blurSigma: blurSigma,
      glassOpacity: glassOpacity?.clamp(0.10, 0.85),
    );
    _userWallpaperSettings[userId] = next;
    return next;
  }

  @override
  Future<void> upsertExternalTracks(List<TrackItem> tracks) async {
    for (final t in tracks) {
      if (t.id.trim().isEmpty) continue;
      _externalTracksCache[t.id] = t;
    }
  }

  @override
  Future<List<TrackItem>> searchExternalTracks({
    required String query,
    String? sourceType,
    String? genreSlug,
    int limit = 20,
  }) async {
    final q = _foldVi(query.trim());
    final cleanGenre = (genreSlug ?? '').trim().toLowerCase();
    final matches = _externalTracksCache.values.where((t) {
      if (sourceType != null &&
          sourceType.trim().isNotEmpty &&
          t.sourceType != sourceType.trim()) {
        return false;
      }
      if (cleanGenre.isNotEmpty &&
          cleanGenre != 'all' &&
          t.genreSlug.toLowerCase() != cleanGenre) {
        return false;
      }
      if (q.isEmpty) return true;
      return _foldVi(t.title).contains(q) ||
          _foldVi(t.artistName).contains(q) ||
          _foldVi(t.albumTitle).contains(q) ||
          _foldVi(t.genreSlug).contains(q);
    }).toList();
    matches.sort((a, b) => b.playCount.compareTo(a.playCount));
    return matches.take(limit.clamp(1, 50)).toList();
  }

  @override
  Future<List<TrackItem>> getExternalTracks({
    String? sourceType,
    String? genreSlug,
    int limit = 20,
  }) async {
    return searchExternalTracks(
      query: '',
      sourceType: sourceType,
      genreSlug: genreSlug,
      limit: limit,
    );
  }
}

class _ListeningRoomState {
  _ListeningRoomState({
    required this.id,
    required this.code,
    required this.name,
    required this.hostUserId,
    required this.memberIds,
  }) : updatedAt = DateTime.now().toUtc();

  final String id;
  final String code;
  String name;
  String hostUserId;
  bool allowMemberControl = false;
  bool isActive = true;
  String? currentTrackId;
  bool isPlaying = false;
  int positionMs = 0;
  DateTime updatedAt;
  final Set<String> memberIds;
  final List<String> queueTrackIds = [];
  final List<ListeningRoomMessage> messages = [];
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
  String role = 'user';
  bool emailVerified = false;
  final Set<String> likedTrackIds;
  final Set<String> downloadedTrackIds;
  final Map<String, int> downloadCounts = <String, int>{};
  final Set<String> followedArtistIds;
}

class _SessionState {
  _SessionState({
    required this.id,
    required this.userId,
    required this.refreshTokenHash,
    required this.deviceLabel,
    required this.revoked,
    required this.expiresAt,
    required this.createdAt,
  });

  final String id;
  final String userId;
  final String refreshTokenHash;
  final String deviceLabel;
  bool revoked;
  final DateTime expiresAt;
  final String createdAt;

  UserSessionItem toItem() => UserSessionItem(
        id: id,
        userId: userId,
        deviceLabel: deviceLabel,
        revoked: revoked,
        expiresAt: expiresAt.toUtc().toIso8601String(),
        createdAt: createdAt,
      );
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
    this.isPublic = false,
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
