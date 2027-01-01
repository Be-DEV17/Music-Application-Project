import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:mime/mime.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../auth/jwt_service.dart';
import '../billing/dream_plans.dart';
import '../billing/momo_payment_service.dart';
import '../metrics/prometheus_metrics.dart';
import '../models/music_models.dart';
import '../realtime/room_realtime_hub.dart';
import '../repositories/music_repository.dart';
import '../services/audio_transcoder_service.dart';
import '../services/audius_catalog_service.dart';
import '../services/deezer_itunes_catalog_service.dart';
import '../services/email_service.dart';
import '../services/embedded_metadata_service.dart';
import '../services/google_auth_service.dart';
import '../services/jamendo_catalog_service.dart';
import '../services/lrclib_lyrics_service.dart';
import '../services/spotify_catalog_service.dart';
import '../storage/audio_file_storage.dart';
import '../storage/s3_audio_file_storage.dart';

class _InvalidJsonException implements Exception {
  const _InvalidJsonException();
}

/// Builds all RESTful v1 routes for the Dream Music HTTP API.
class ApiRouter {
  ApiRouter({
    required MusicRepository repository,
    required JwtService jwtService,
    required AudioFileStorage audioStorage,
    JamendoCatalogService? jamendoService,
    SpotifyCatalogService? spotifyService,
    AudiusCatalogService? audiusService,
    DeezerItunesCatalogService? chartService,
    LrclibLyricsService? lyricsService,
    EmailService? emailService,
    GoogleAuthService? googleAuthService,
    MomoPaymentService? momoService,
    RoomRealtimeHub? roomHub,
    AudioTranscoderService? transcoder,
    PrometheusMetrics? metrics,
    bool billingEnabled = true,
    bool adminDashboardEnabled = true,
    String appEnv = 'development',
    bool? enableMockPayment,
    Set<String> adminEmails = const {},
    String? publicBaseUrl,
    String? releasesDir,
  })  : _repo = repository,
        _jwt = jwtService,
        _storage = audioStorage,
        _jamendo = jamendoService ?? JamendoCatalogService(),
        _spotify = spotifyService ?? SpotifyCatalogService(),
        _audius = audiusService ?? AudiusCatalogService(),
        _charts = chartService ?? DeezerItunesCatalogService(),
        _lyrics = lyricsService ?? LrclibLyricsService(),
        _email = emailService ??
            EmailService(isProduction: appEnv.toLowerCase() == 'production'),
        _googleAuth = googleAuthService ?? GoogleAuthService(),
        _momo = momoService ?? MomoPaymentService(),
        _roomHub = roomHub ?? RoomRealtimeHub(),
        _transcoder = transcoder ??
            AudioTranscoderService(storage: audioStorage, enabled: false),
        _metrics = metrics ?? PrometheusMetrics(),
        _billingEnabled = billingEnabled,
        _adminDashboardEnabled = adminDashboardEnabled,
        _appEnv = appEnv.trim().toLowerCase() == 'production'
            ? 'production'
            : 'development',
        _enableMockPayment =
            enableMockPayment ?? (appEnv.trim().toLowerCase() != 'production'),
        _adminEmails = adminEmails
            .map((e) => e.trim().toLowerCase())
            .where((e) => e.isNotEmpty)
            .toSet(),
        _publicBaseUrl = (publicBaseUrl ?? '').trim().replaceAll(RegExp(r'/+$'), ''),
        _releasesDir = (releasesDir ?? './dist').trim();

  final MusicRepository _repo;
  final JwtService _jwt;
  final AudioFileStorage _storage;
  final JamendoCatalogService _jamendo;
  final SpotifyCatalogService _spotify;
  final AudiusCatalogService _audius;
  final DeezerItunesCatalogService _charts;
  final LrclibLyricsService _lyrics;
  final EmailService _email;
  final GoogleAuthService _googleAuth;
  final MomoPaymentService _momo;
  final RoomRealtimeHub _roomHub;
  final AudioTranscoderService _transcoder;
  final PrometheusMetrics _metrics;
  final bool _billingEnabled;
  final bool _adminDashboardEnabled;
  final String _appEnv;
  final bool _enableMockPayment;
  final Set<String> _adminEmails;
  final EmbeddedMetadataService _embeddedMeta = const EmbeddedMetadataService();
  final String _publicBaseUrl;
  final String _releasesDir;
  int _trackSeq = 100;

  bool get _isProduction => _appEnv == 'production';

  /// Resolves the public scheme+host so URLs stay HTTPS behind a TLS reverse proxy.
  String _publicOrigin(Request req) {
    if (_publicBaseUrl.isNotEmpty) return _publicBaseUrl;
    final forwardedProto = req.headers['x-forwarded-proto']?.split(',').first.trim();
    final forwardedHost =
        req.headers['x-forwarded-host']?.split(',').first.trim() ?? req.headers['host']?.trim();
    if (forwardedProto != null &&
        forwardedProto.isNotEmpty &&
        forwardedHost != null &&
        forwardedHost.isNotEmpty) {
      return '$forwardedProto://$forwardedHost';
    }
    return req.requestedUri.origin;
  }

  Router get router {
    final r = Router();

    r.get('/health', (Request req) {
      return _ok({'status': 'ok', 'service': 'dream-music-server'});
    });
    r.get('/metrics', (Request req) {
      return Response.ok(
        _metrics.renderPrometheusText(),
        headers: {'content-type': 'text/plain; version=0.0.4; charset=utf-8'},
      );
    });
    r.get('/api/v1/config/public', _getPublicConfig);
    r.get('/api/v1/app/android-info', _getAndroidAppInfo);
    r.get('/api/v1/app/android.apk', _downloadAndroidApk);

    // --- Auth & Sessions ---
    r.post('/api/v1/auth/register', _register);
    r.post('/api/v1/auth/login', _login);
    r.post('/api/v1/auth/google', _googleLogin);
    r.get('/api/v1/auth/google/start', _googleOAuthStart);
    r.get('/api/v1/auth/google/callback', _googleOAuthCallback);
    r.post('/api/v1/auth/forgot-password', _forgotPassword);
    r.post('/api/v1/auth/reset-password', _resetPassword);
    r.post('/api/v1/auth/verify-email/request', _requestEmailVerify);
    r.post('/api/v1/auth/verify-email/confirm', _confirmEmailVerify);
    r.post('/api/v1/auth/refresh', _refresh);
    r.post('/api/v1/auth/logout', _logout);
    r.get('/api/v1/auth/sessions', _listSessions);
    r.delete('/api/v1/auth/sessions', _revokeAllSessions);

    // --- User, Account & Settings ---
    r.get('/api/v1/users/me', _getMe);
    r.patch('/api/v1/users/me', _updateMe);
    r.patch('/api/v1/users/me/password', _changePassword);
    r.get('/api/v1/users/me/settings', _getSettings);
    r.patch('/api/v1/users/me/settings', _updateSettings);
    r.get('/api/v1/users/me/insights', _getUserInsights);
    r.get('/api/v1/users/me/wallpapers', _getUserWallpapers);
    r.post('/api/v1/users/me/wallpapers', _uploadUserWallpaper);
    r.patch('/api/v1/users/me/wallpapers/settings', _updateWallpaperSettings);
    r.patch('/api/v1/users/me/wallpapers/<wallpaperId>', _renameUserWallpaper);
    r.delete('/api/v1/users/me/wallpapers/<wallpaperId>', _deleteUserWallpaper);
    r.delete('/api/v1/users/me/wallpapers', _clearUserWallpapers);
    r.get('/api/v1/wallpapers/<wallpaperId>/media', _serveWallpaperMedia);
    r.get('/api/v1/users/<targetUserId>/profile', _getPublicUserProfile);

    // --- Subscriptions (Hidden via ENABLE_BILLING feature flag in personalized mode) ---
    if (_billingEnabled) {
      r.get('/api/v1/subscriptions/plans', _getSubscriptionPlans);
      r.get('/api/v1/subscriptions/momo-config', _getMomoConfig);
      r.get('/api/v1/subscriptions/momo-qr', _serveMomoQr);
      r.get('/api/v1/subscriptions/orders', _listMyPaymentOrders);
      r.post('/api/v1/subscriptions/checkout', _upgradePlus);
      r.post('/api/v1/subscriptions/cancel', _cancelSubscription);
      r.post('/api/v1/subscriptions/qr-orders', _createQrOrder);
      r.get('/api/v1/subscriptions/qr-orders/<orderId>', _getQrOrder);
      r.post('/api/v1/subscriptions/qr-orders/<orderId>/submit-proof', _submitQrProof);
      r.get('/api/v1/subscriptions/qr-orders/<orderId>/proof', _serveQrProofImage);
      r.post('/api/v1/subscriptions/qr-orders/<orderId>/confirm', _confirmQrOrder);
      r.post('/api/v1/subscriptions/qr-orders/<orderId>/cancel', _cancelQrOrder);
      r.post('/api/v1/webhooks/payment/momo', _handleMomoIpnWebhook);
    }

    // --- Admin Analytics Dashboard & MoMo QR CRUD (Hidden via ENABLE_ADMIN_DASHBOARD flag) ---
    if (_adminDashboardEnabled) {
      r.get('/api/v1/admin/dashboard', _adminDashboard);
      r.get('/api/v1/admin/payment-orders', _adminListPaymentOrders);
      r.post('/api/v1/admin/payment-orders/<orderId>/approve', _adminApprovePaymentOrder);
      r.post('/api/v1/admin/payment-orders/<orderId>/reject', _adminRejectPaymentOrder);
      r.put('/api/v1/admin/momo-config', _adminUpdateMomoConfig);
      r.post('/api/v1/admin/momo-qr', _adminUploadMomoQr);
      r.delete('/api/v1/admin/momo-qr', _adminDeleteMomoQr);
    }

    // --- Discover & Notifications ---
    r.get('/api/v1/discover', _getDiscover);
    r.get('/api/v1/discover/moods', _getDiscoverMoods);
    r.get('/api/v1/discover/for-you', _getForYou);
    r.get('/api/v1/catalog/global', _getGlobalCatalog);
    r.post('/api/v1/catalog/global/config', _configureGlobalCatalog);
    r.get('/api/v1/catalog/spotify', _getSpotifyCatalog);
    r.get('/api/v1/catalog/audius', _getAudiusCatalog);
    r.get('/api/v1/catalog/charts', _getChartsCatalog);
    r.get('/api/v1/notifications', _getNotifications);
    r.patch('/api/v1/notifications/read', _markNotificationsRead);

    // --- Search, Genres & Audio Recognition ---
    r.get('/api/v1/search', _search);
    r.post('/api/v1/search/voice', _voiceSearch);
    r.get('/api/v1/search/recent', _getRecentSearch);
    r.post('/api/v1/search/recent', _addRecentSearch);
    r.delete('/api/v1/search/recent', _clearRecentSearch);
    r.delete('/api/v1/search/recent/<historyId>', _deleteRecentSearchItem);
    r.get('/api/v1/genres', _getGenres);
    r.get('/api/v1/genres/<slug>', _getGenreDetail);
    r.post('/api/v1/recognize', _recognize);

    // --- Tracks Upload, Management, Streaming & Download ---
    r.post('/api/v1/tracks/upload', _uploadTrack);
    r.get('/api/v1/tracks/mine', _getMyTracks);
    r.get('/api/v1/tracks/<trackId>', _getTrack);
    r.patch('/api/v1/tracks/<trackId>', _updateTrack);
    r.delete('/api/v1/tracks/<trackId>', _deleteTrack);
    r.get('/api/v1/tracks/<trackId>/stream', _getTrackStream);
    r.get('/api/v1/tracks/<trackId>/audio', _streamTrackAudio);
    r.get('/api/v1/tracks/<trackId>/download', _downloadTrackFile);
    r.post('/api/v1/tracks/<trackId>/cover', _uploadTrackCover);
    r.get('/api/v1/tracks/<trackId>/cover', _serveTrackCover);
    r.get('/api/v1/tracks/<trackId>/lyrics', _getTrackLyrics);
    r.put('/api/v1/tracks/<trackId>/lyrics', _updateTrackLyrics);
    r.delete('/api/v1/tracks/<trackId>/lyrics', _deleteTrackLyrics);
    r.get('/api/v1/tracks/<trackId>/radio', _getTrackRadio);
    r.post('/api/v1/tracks/<trackId>/report', _reportTrack);
    r.post('/api/v1/tracks/<trackId>/play-events', _recordPlayEvent);
    r.get('/api/v1/history', _getListeningHistory);

    r.get('/api/v1/artists/<artistId>', _getArtist);
    r.post('/api/v1/artists/<artistId>/follow', _followArtist);
    r.delete('/api/v1/artists/<artistId>/follow', _unfollowArtist);
    r.get('/api/v1/albums/<albumId>', _getAlbum);

    r.get('/api/v1/player/state', _getPlayerState);
    r.put('/api/v1/player/state', _savePlayerState);

    // --- Library & Playlists ---
    r.get('/api/v1/library', _getLibrary);
    r.get('/api/v1/library/likes', _getLikes);
    r.put('/api/v1/library/likes/<trackId>', _likeTrack);
    r.delete('/api/v1/library/likes/<trackId>', _unlikeTrack);
    r.get('/api/v1/library/downloads', _getDownloads);
    r.post('/api/v1/library/downloads/<trackId>/authorize', _authorizeDownload);
    r.delete('/api/v1/library/downloads/<trackId>', _removeDownload);

    r.post('/api/v1/playlists', _createPlaylist);
    r.get('/api/v1/playlists/<playlistId>', _getPlaylist);
    r.patch('/api/v1/playlists/<playlistId>', _updatePlaylist);
    r.post('/api/v1/playlists/<playlistId>/tracks', _addPlaylistTrack);
    r.put('/api/v1/playlists/<playlistId>/tracks/reorder', _reorderPlaylistTracks);
    r.post('/api/v1/playlists/<playlistId>/download', _downloadPlaylist);
    r.delete('/api/v1/playlists/<playlistId>/tracks/<trackId>', _removePlaylistTrack);
    r.delete('/api/v1/playlists/<playlistId>', _deletePlaylist);

    // --- Listen Together Groups (Listening Rooms + Real-Time WebSocket) ---
    r.get('/ws/rooms/<roomId>', _connectRoomWebSocket);
    r.get('/api/v1/rooms', _listRooms);
    r.post('/api/v1/rooms', _createRoom);
    r.post('/api/v1/rooms/join', _joinRoom);
    r.get('/api/v1/rooms/<roomId>', _getRoom);
    r.patch('/api/v1/rooms/<roomId>', _updateRoom);
    r.delete('/api/v1/rooms/<roomId>', _deleteRoom);
    r.post('/api/v1/rooms/<roomId>/leave', _leaveRoom);
    r.post('/api/v1/rooms/<roomId>/queue', _enqueueRoomTrack);
    r.post('/api/v1/rooms/<roomId>/playback', _updateRoomPlayback);
    r.post('/api/v1/rooms/<roomId>/messages', _sendRoomMessage);

    return r;
  }

  String? _bearerToken(Request req) {
    final auth = req.headers['authorization'];
    if (auth == null || !auth.startsWith('Bearer ')) return null;
    return auth.substring(7).trim();
  }

  String? _optionalUserId(Request req) {
    final headerToken = _bearerToken(req);
    final queryToken = req.url.queryParameters['token'];
    final token = (headerToken != null && headerToken.isNotEmpty)
        ? headerToken
        : ((queryToken != null && queryToken.isNotEmpty) ? queryToken : null);
    if (token == null) return null;
    return _jwt.verifyAndExtractUserId(token);
  }

  String _effectiveUserId(Request req) => _optionalUserId(req) ?? '';

  String _hashToken(String token) => sha256.convert(utf8.encode(token)).toString();

  Future<Map<String, dynamic>> _readJsonBody(Request req) async {
    final raw = await req.readAsString();
    if (raw.trim().isEmpty) return <String, dynamic>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
      throw const _InvalidJsonException();
    } on FormatException {
      throw const _InvalidJsonException();
    }
  }

  Future<Response> _withJson(
    Request req,
    Future<Response> Function(Map<String, dynamic> body) fn,
  ) async {
    try {
      final body = await _readJsonBody(req);
      return await fn(body);
    } on _InvalidJsonException {
      return _error(400, 'INVALID_JSON', 'Payload JSON không hợp lệ.');
    }
  }

  File _androidApkFile() =>
      File('$_releasesDir${Platform.pathSeparator}dream-music.apk');

  Future<Response> _getAndroidAppInfo(Request req) async {
    final file = _androidApkFile();
    if (!await file.exists()) {
      return _ok({
        'available': false,
        'filename': 'dream-music.apk',
        'sizeBytes': 0,
        'updatedAt': '',
        'downloadUrl': '',
      });
    }
    final stat = await file.stat();
    if (stat.size <= 0) {
      return _ok({
        'available': false,
        'filename': 'dream-music.apk',
        'sizeBytes': 0,
        'updatedAt': '',
        'downloadUrl': '',
      });
    }
    return _ok({
      'available': true,
      'filename': 'dream-music.apk',
      'sizeBytes': stat.size,
      'updatedAt': stat.modified.toUtc().toIso8601String(),
      'downloadUrl': '${_publicOrigin(req)}/api/v1/app/android.apk',
    });
  }

  Future<Response> _downloadAndroidApk(Request req) async {
    final file = _androidApkFile();
    if (!await file.exists()) {
      return _error(
        404,
        'APK_NOT_FOUND',
        'Chưa có file cài đặt Android (.apk) trên máy chủ.',
      );
    }
    final length = await file.length();
    if (length <= 0) {
      return _error(404, 'APK_NOT_FOUND', 'File APK không hợp lệ.');
    }
    return Response.ok(
      file.openRead(),
      headers: {
        'content-type': 'application/vnd.android.package-archive',
        'content-length': '$length',
        'content-disposition': 'attachment; filename="dream-music.apk"',
        'cache-control': 'no-cache',
      },
    );
  }

  Future<Response> _register(Request req) => _withJson(req, (body) async {
        final email = (body['email'] as String? ?? '').trim();
        final password = (body['password'] as String? ?? '').trim();
        final displayName = (body['displayName'] as String? ?? 'Dream User').trim();
        final handle = (body['handle'] as String? ?? email.split('@').first).trim();
        final deviceLabel = (body['deviceLabel'] as String? ?? 'Dream Client').trim();

        if (!email.contains('@') || password.length < 6 || handle.isEmpty) {
          return _error(
            400,
            'INVALID_INPUT',
            'Email hợp lệ, handle và mật khẩu (>= 6 ký tự) là bắt buộc.',
          );
        }

        final existing = await _repo.findAuthByEmail(email);
        if (existing != null) {
          return _error(409, 'EMAIL_EXISTS', 'Email đã được đăng ký.');
        }
        if (await _repo.isHandleTaken(handle)) {
          return _error(409, 'HANDLE_EXISTS', 'Tên người dùng (@handle) đã tồn tại.');
        }

        var user = await _repo.createUser(
          email: email,
          displayName: displayName,
          handle: handle,
          passwordHash: JwtService.hashPassword(password),
        );
        if (_adminEmails.contains(user.email.toLowerCase()) && !user.isAdmin) {
          user = (await _repo.setUserRole(userId: user.id, role: 'admin')) ?? user;
        }
        final accessToken = _jwt.signUserToken(userId: user.id, email: user.email);
        final refreshToken = _jwt.signRefreshToken(userId: user.id, email: user.email);
        await _repo.createUserSession(
          userId: user.id,
          refreshTokenHash: _hashToken(refreshToken),
          deviceLabel: deviceLabel,
          expiresAt: DateTime.now().toUtc().add(const Duration(days: 30)),
        );
        return _ok(
          {
            'accessToken': accessToken,
            'refreshToken': refreshToken,
            'user': user.toJson(),
          },
          statusCode: 201,
        );
      });

  Future<Response> _login(Request req) => _withJson(req, (body) async {
        final email = (body['email'] as String? ?? '').trim();
        final password = (body['password'] as String? ?? '').trim();
        final deviceLabel = (body['deviceLabel'] as String? ?? 'Dream Client').trim();

        if (email.isEmpty || password.isEmpty) {
          return _error(400, 'INVALID_CREDENTIALS', 'Vui lòng nhập email và mật khẩu.');
        }

        final authRecord = await _repo.findAuthByEmail(email);
        if (authRecord == null || !JwtService.verifyPassword(password, authRecord.passwordHash)) {
          return _error(401, 'UNAUTHORIZED', 'Email hoặc mật khẩu không đúng.');
        }

        // Transparently upgrade legacy SHA-256 hashes to PBKDF2-HMAC-SHA256 on login.
        if (JwtService.needsPasswordRehash(authRecord.passwordHash)) {
          await _repo.setUserPasswordHash(
            userId: authRecord.user.id,
            newPasswordHash: JwtService.hashPassword(password),
          );
        }

        var userProfile = authRecord.user;
        if (_adminEmails.contains(userProfile.email.toLowerCase()) && !userProfile.isAdmin) {
          userProfile =
              (await _repo.setUserRole(userId: userProfile.id, role: 'admin')) ?? userProfile;
        }

        final accessToken = _jwt.signUserToken(
          userId: userProfile.id,
          email: userProfile.email,
        );
        final refreshToken = _jwt.signRefreshToken(
          userId: userProfile.id,
          email: userProfile.email,
        );
        await _repo.createUserSession(
          userId: userProfile.id,
          refreshTokenHash: _hashToken(refreshToken),
          deviceLabel: deviceLabel,
          expiresAt: DateTime.now().toUtc().add(const Duration(days: 30)),
        );
        return _ok({
          'accessToken': accessToken,
          'refreshToken': refreshToken,
          'user': userProfile.toJson(),
        });
      });

  Future<Response> _getPublicConfig(Request req) async {
    final momoCfg = await _repo.getMomoPaymentConfig();
    return _ok({
      'appEnv': _appEnv,
      'demoLoginEnabled': !_isProduction,
      'googleAuthEnabled': _googleAuth.isConfigured,
      'googleOAuthRedirectEnabled': _googleAuth.isOAuthRedirectConfigured,
      'googleClientId': _googleAuth.isConfigured ? _googleAuth.clientId : '',
      'billingEnabled': _billingEnabled,
      'adminDashboardEnabled': _adminDashboardEnabled,
      'momoMode': momoCfg.mode,
      'mockPaymentEnabled': _enableMockPayment,
    });
  }

  String _generateSixDigitOtp() {
    final rng = Random.secure();
    return (100000 + rng.nextInt(900000)).toString();
  }

  Future<UserProfile?> _requireAdminUser(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return null;
    var user = await _repo.getUserProfile(userId);
    if (user == null) return null;
    if (_adminEmails.contains(user.email.toLowerCase()) && !user.isAdmin) {
      user = await _repo.setUserRole(userId: user.id, role: 'admin');
    }
    if (user == null || !user.isAdmin) return null;
    return user;
  }

  Future<Map<String, dynamic>> _issueGoogleSessionForIdentity(
    GoogleIdentity identity, {
    required String deviceLabel,
  }) async {
    final existing = await _repo.findAuthByEmail(identity.email);
    late UserProfile userProfile;
    if (existing != null) {
      userProfile = existing.user;
      if (!userProfile.emailVerified && identity.emailVerified) {
        userProfile = (await _repo.setUserEmailVerified(
              userId: userProfile.id,
              verified: true,
            )) ??
            userProfile;
      }
    } else {
      final baseHandle = identity.email
          .split('@')
          .first
          .replaceAll(RegExp(r'[^a-zA-Z0-9._]'), '')
          .toLowerCase();
      var handle = baseHandle.isEmpty ? 'dreamuser' : baseHandle;
      var suffix = 1;
      while (await _repo.isHandleTaken(handle)) {
        handle = '${baseHandle.isEmpty ? 'dream' : baseHandle}${++suffix}';
      }
      final randomSecret =
          'google_${DateTime.now().microsecondsSinceEpoch}_${Random.secure().nextInt(1 << 30)}';
      userProfile = await _repo.createUser(
        email: identity.email,
        displayName: identity.displayName,
        handle: handle,
        passwordHash: JwtService.hashPassword(randomSecret),
      );
      if (identity.avatarUrl.isNotEmpty) {
        userProfile = (await _repo.updateUserProfile(
              userId: userProfile.id,
              avatarUrl: identity.avatarUrl,
            )) ??
            userProfile;
      }
      userProfile = (await _repo.setUserEmailVerified(
            userId: userProfile.id,
            verified: true,
          )) ??
          userProfile;
    }

    if (_adminEmails.contains(userProfile.email.toLowerCase()) && !userProfile.isAdmin) {
      userProfile =
          (await _repo.setUserRole(userId: userProfile.id, role: 'admin')) ?? userProfile;
    }

    final accessToken = _jwt.signUserToken(
      userId: userProfile.id,
      email: userProfile.email,
    );
    final refreshToken = _jwt.signRefreshToken(
      userId: userProfile.id,
      email: userProfile.email,
    );
    await _repo.createUserSession(
      userId: userProfile.id,
      refreshTokenHash: _hashToken(refreshToken),
      deviceLabel: deviceLabel,
      expiresAt: DateTime.now().toUtc().add(const Duration(days: 30)),
    );
    return {
      'accessToken': accessToken,
      'refreshToken': refreshToken,
      'user': userProfile.toJson(),
    };
  }

  Future<Response> _googleOAuthStart(Request req) async {
    if (!_googleAuth.isOAuthRedirectConfigured) {
      return _error(
        503,
        'GOOGLE_OAUTH_NOT_CONFIGURED',
        'Cần cấu hình GOOGLE_CLIENT_ID và GOOGLE_CLIENT_SECRET trong .env để dùng Google OAuth Redirect.',
      );
    }
    final callbackUri = '${_publicOrigin(req)}/api/v1/auth/google/callback';
    final redirect = (req.url.queryParameters['redirect'] ?? '').trim();
    final started = _googleAuth.startAuthorization(
      callbackUri: callbackUri,
      frontendRedirectUri: redirect,
    );
    if (req.url.queryParameters['format'] == 'json') {
      return _ok({
        'authorizationUrl': started.authorizationUrl.toString(),
        'state': started.state,
        'callbackUri': callbackUri,
      });
    }
    return Response.found(started.authorizationUrl.toString());
  }

  Future<Response> _googleOAuthCallback(Request req) async {
    if (!_googleAuth.isOAuthRedirectConfigured) {
      return _error(503, 'GOOGLE_OAUTH_NOT_CONFIGURED', 'Google OAuth chưa được cấu hình.');
    }
    final errorParam = (req.url.queryParameters['error'] ?? '').trim();
    if (errorParam.isNotEmpty) {
      return _error(401, 'GOOGLE_AUTH_CANCELLED', 'Đăng nhập Google bị hủy ($errorParam).');
    }
    final code = (req.url.queryParameters['code'] ?? '').trim();
    final state = (req.url.queryParameters['state'] ?? '').trim();
    if (code.isEmpty || state.isEmpty) {
      return _error(400, 'INVALID_OAUTH_CALLBACK', 'Thiếu code hoặc state từ Google.');
    }
    final frontendRedirect = _googleAuth.consumeState(state);
    if (frontendRedirect == null) {
      return _error(400, 'INVALID_OAUTH_STATE', 'Phiên đăng nhập Google đã hết hạn hoặc state không hợp lệ.');
    }
    final callbackUri = '${_publicOrigin(req)}/api/v1/auth/google/callback';
    final identity = await _googleAuth.exchangeCodeForIdentity(
      code: code,
      redirectUri: callbackUri,
    );
    if (identity == null) {
      return _error(401, 'GOOGLE_EXCHANGE_FAILED', 'Không thể xác thực tài khoản Google.');
    }

    final sessionData = await _issueGoogleSessionForIdentity(
      identity,
      deviceLabel: 'Dream Google Web/OAuth',
    );
    if (req.url.queryParameters['format'] == 'json' || frontendRedirect.isEmpty) {
      return _ok(sessionData);
    }

    final target = Uri.tryParse(frontendRedirect);
    if (target == null || (target.scheme != 'http' && target.scheme != 'https')) {
      return _ok(sessionData);
    }
    final fragment = Uri(queryParameters: {
      'google_access': sessionData['accessToken'] as String,
      'google_refresh': sessionData['refreshToken'] as String,
    }).query;
    final redirectWithTokens = target.replace(fragment: fragment).toString();
    return Response.found(redirectWithTokens);
  }

  Future<Response> _googleLogin(Request req) => _withJson(req, (body) async {
        if (!_googleAuth.isConfigured) {
          return _error(
            503,
            'GOOGLE_AUTH_NOT_CONFIGURED',
            'Đăng nhập Google chưa được bật trên máy chủ.',
          );
        }
        final idToken = (body['idToken'] as String? ?? '').trim();
        final deviceLabel = (body['deviceLabel'] as String? ?? 'Dream Google Client').trim();
        if (idToken.isEmpty) {
          return _error(400, 'MISSING_ID_TOKEN', 'Thiếu Google ID Token.');
        }

        final identity = await _googleAuth.verifyIdToken(idToken);
        if (identity == null) {
          return _error(401, 'INVALID_GOOGLE_TOKEN', 'Google token không hợp lệ hoặc đã hết hạn.');
        }
        final sessionData = await _issueGoogleSessionForIdentity(
          identity,
          deviceLabel: deviceLabel,
        );
        return _ok(sessionData);
      });

  Future<Response> _forgotPassword(Request req) => _withJson(req, (body) async {
        final email = (body['email'] as String? ?? '').trim().toLowerCase();
        if (!email.contains('@')) {
          return _error(400, 'INVALID_EMAIL', 'Vui lòng nhập email hợp lệ.');
        }
        final existing = await _repo.findAuthByEmail(email);
        // Never leak whether an email exists; always respond 200.
        if (existing != null) {
          final code = _generateSixDigitOtp();
          await _repo.createOtpChallenge(
            email: email,
            purpose: 'password_reset',
            codeHash: _hashToken('password_reset:$email:$code'),
            expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 10)),
          );
          await _email.sendOtpEmail(
            toEmail: email,
            code: code,
            purpose: 'password_reset',
          );
        }
        return _ok({
          'sent': true,
          'message': 'Nếu email đã đăng ký, mã OTP 6 số đã được gửi (hết hạn sau 10 phút).',
        });
      });

  Future<Response> _resetPassword(Request req) => _withJson(req, (body) async {
        final email = (body['email'] as String? ?? '').trim().toLowerCase();
        final otp = (body['otp'] as String? ?? '').trim();
        final newPassword = (body['newPassword'] as String? ?? '').trim();
        if (!email.contains('@') || otp.length != 6 || newPassword.length < 6) {
          return _error(
            400,
            'INVALID_INPUT',
            'Cần email hợp lệ, mã OTP 6 số và mật khẩu mới (>= 6 ký tự).',
          );
        }
        final existing = await _repo.findAuthByEmail(email);
        if (existing == null) {
          return _error(400, 'INVALID_OTP', 'Mã OTP không đúng hoặc đã hết hạn.');
        }
        final valid = await _repo.consumeOtpChallenge(
          email: email,
          purpose: 'password_reset',
          codeHash: _hashToken('password_reset:$email:$otp'),
        );
        if (!valid) {
          return _error(400, 'INVALID_OTP', 'Mã OTP không đúng hoặc đã hết hạn.');
        }
        await _repo.setUserPasswordHash(
          userId: existing.user.id,
          newPasswordHash: JwtService.hashPassword(newPassword),
        );
        await _repo.revokeAllUserSessions(existing.user.id);
        return _ok({
          'passwordReset': true,
          'message': 'Đã đặt lại mật khẩu thành công. Vui lòng đăng nhập lại.',
        });
      });

  Future<Response> _requestEmailVerify(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final profile = await _repo.getUserProfile(userId);
    if (profile == null) return _error(404, 'USER_NOT_FOUND', 'Không tìm thấy người dùng.');
    if (profile.emailVerified) {
      return _ok({'alreadyVerified': true, 'email': profile.email});
    }
    final code = _generateSixDigitOtp();
    await _repo.createOtpChallenge(
      email: profile.email,
      purpose: 'email_verify',
      codeHash: _hashToken('email_verify:${profile.email.toLowerCase()}:$code'),
      expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 10)),
    );
    await _email.sendOtpEmail(
      toEmail: profile.email,
      code: code,
      purpose: 'email_verify',
    );
    return _ok({
      'sent': true,
      'email': profile.email,
      'message': 'Mã xác thực email 6 số đã được gửi.',
    });
  }

  Future<Response> _confirmEmailVerify(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      final otp = (body['otp'] as String? ?? '').trim();
      final profile = await _repo.getUserProfile(userId);
      if (profile == null) return _error(404, 'USER_NOT_FOUND', 'Không tìm thấy người dùng.');
      if (otp.length != 6) {
        return _error(400, 'INVALID_OTP', 'Mã OTP phải gồm 6 chữ số.');
      }
      final valid = await _repo.consumeOtpChallenge(
        email: profile.email,
        purpose: 'email_verify',
        codeHash: _hashToken('email_verify:${profile.email.toLowerCase()}:$otp'),
      );
      if (!valid) {
        return _error(400, 'INVALID_OTP', 'Mã OTP không đúng hoặc đã hết hạn.');
      }
      final updated = await _repo.setUserEmailVerified(userId: userId, verified: true);
      return _ok({'verified': true, 'user': (updated ?? profile).toJson()});
    });
  }

  Future<Response> _refresh(Request req) => _withJson(req, (body) async {
        final refreshToken = (body['refreshToken'] as String? ?? '').trim();
        if (refreshToken.isEmpty) {
          return _error(400, 'MISSING_REFRESH_TOKEN', 'Thiếu refreshToken.');
        }
        final claims = _jwt.verifyToken(refreshToken, expectedType: 'refresh');
        final oldHash = _hashToken(refreshToken);
        final sessionActive = await _repo.isUserSessionActive(oldHash);
        if (claims == null || !sessionActive) {
          return _error(401, 'INVALID_REFRESH_TOKEN', 'Refresh token không hợp lệ hoặc đã hết hạn.');
        }
        final profile = await _repo.getUserProfile(claims.userId);
        if (profile == null) {
          return _error(404, 'USER_NOT_FOUND', 'Không tìm thấy người dùng.');
        }
        _jwt.revokeToken(refreshToken);
        await _repo.revokeUserSessionByHash(oldHash);

        final newAccess = _jwt.signUserToken(userId: profile.id, email: profile.email);
        final newRefresh = _jwt.signRefreshToken(userId: profile.id, email: profile.email);
        await _repo.createUserSession(
          userId: profile.id,
          refreshTokenHash: _hashToken(newRefresh),
          expiresAt: DateTime.now().toUtc().add(const Duration(days: 30)),
        );
        return _ok({
          'accessToken': newAccess,
          'refreshToken': newRefresh,
          'user': profile.toJson(),
        });
      });

  Future<Response> _logout(Request req) => _withJson(req, (body) async {
        final accessToken = _bearerToken(req);
        if (accessToken != null && accessToken.isNotEmpty) {
          _jwt.revokeToken(accessToken);
        }
        final refreshToken = body['refreshToken'] as String?;
        if (refreshToken != null && refreshToken.isNotEmpty) {
          _jwt.revokeToken(refreshToken);
          await _repo.revokeUserSessionByHash(_hashToken(refreshToken));
        }
        return _ok({'loggedOut': true});
      });

  Future<Response> _listSessions(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final sessions = await _repo.listUserSessions(userId);
    return _ok({'items': sessions.map((s) => s.toJson()).toList()});
  }

  Future<Response> _revokeAllSessions(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    await _repo.revokeAllUserSessions(userId);
    final accessToken = _bearerToken(req);
    if (accessToken != null && accessToken.isNotEmpty) {
      _jwt.revokeToken(accessToken);
    }
    return _ok({'revokedAll': true});
  }

  Future<Response> _getMe(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) {
      return _error(401, 'UNAUTHORIZED', 'Token không hợp lệ hoặc đã hết hạn.');
    }
    final profile = await _repo.getUserProfile(userId);
    if (profile == null) return _error(404, 'USER_NOT_FOUND', 'Không tìm thấy người dùng.');
    return _ok(profile.toJson());
  }

  Future<Response> _updateMe(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      final handle = body['handle'] as String?;
      if (handle != null && handle.trim().isNotEmpty) {
        if (await _repo.isHandleTaken(handle, excludeUserId: userId)) {
          return _error(409, 'HANDLE_EXISTS', 'Tên người dùng (@handle) đã được sử dụng.');
        }
      }
      final updated = await _repo.updateUserProfile(
        userId: userId,
        displayName: body['displayName'] as String?,
        handle: handle,
        avatarUrl: body['avatarUrl'] as String?,
      );
      if (updated == null) return _error(404, 'USER_NOT_FOUND', 'Không tìm thấy người dùng.');
      return _ok(updated.toJson());
    });
  }

  Future<Response> _changePassword(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      final currentPassword = (body['currentPassword'] as String? ?? '').trim();
      final newPassword = (body['newPassword'] as String? ?? '').trim();
      if (currentPassword.isEmpty || newPassword.length < 6) {
        return _error(400, 'INVALID_PASSWORD', 'Mật khẩu mới phải có ít nhất 6 ký tự.');
      }
      final profile = await _repo.getUserProfile(userId);
      if (profile == null) {
        return _error(404, 'USER_NOT_FOUND', 'Không tìm thấy người dùng.');
      }
      final authRecord = await _repo.findAuthByEmail(profile.email);
      if (authRecord == null ||
          !JwtService.verifyPassword(currentPassword, authRecord.passwordHash)) {
        return _error(400, 'WRONG_PASSWORD', 'Mật khẩu hiện tại không đúng.');
      }
      final ok = await _repo.setUserPasswordHash(
        userId: userId,
        newPasswordHash: JwtService.hashPassword(newPassword),
      );
      if (!ok) {
        return _error(500, 'UPDATE_FAILED', 'Không thể cập nhật mật khẩu.');
      }
      return _ok({'passwordUpdated': true});
    });
  }

  Future<Response> _getSettings(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final profile = await _repo.getUserProfile(userId);
    if (profile == null) return _error(404, 'USER_NOT_FOUND', 'Không tìm thấy người dùng.');
    return _ok(profile.toJson()['settings']);
  }

  Future<Response> _updateSettings(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      final quality = body['audioQuality'] as String?;
      const allowedQualities = {'auto', 'standard', 'high', 'lossless'};
      if (quality != null && !allowedQualities.contains(quality)) {
        return _error(400, 'INVALID_QUALITY', 'Chất lượng âm thanh không hợp lệ.');
      }
      final sleepMinutes = (body['sleepTimerMinutes'] as num?)?.toInt();
      if (sleepMinutes != null && sleepMinutes < 0) {
        return _error(400, 'INVALID_TIMER', 'Thời gian hẹn giờ phải >= 0.');
      }
      final updated = await _repo.updateUserSettings(
        userId: userId,
        audioQuality: quality,
        sleepTimerMinutes: sleepMinutes,
        wifiOnlyDownload: body['wifiOnlyDownload'] as bool?,
        normalizeVolume: body['normalizeVolume'] as bool?,
      );
      if (updated == null) return _error(404, 'USER_NOT_FOUND', 'Không tìm thấy người dùng.');
      return _ok(updated.toJson());
    });
  }

  Future<Response> _getSubscriptionPlans(Request req) async {
    return _ok({
      'items': DreamSubscriptionCatalog.allPlans.map((p) => p.toJson()).toList(),
    });
  }

  Future<Response> _upgradePlus(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    if (!_enableMockPayment) {
      return _error(
        403,
        'MOCK_PAYMENT_DISABLED',
        'Môi trường Production yêu cầu thanh toán qua đơn MoMo QR hợp lệ.',
      );
    }
    return _withJson(req, (body) async {
      final planCode = body['planCode'] as String? ?? 'dream_plus_monthly';
      if (DreamSubscriptionCatalog.findPurchasablePlan(planCode) == null) {
        return _error(400, 'INVALID_PLAN', 'Gói Dream.plus không hợp lệ.');
      }
      final updated = await _repo.upgradeToPlus(userId, planCode: planCode);
      if (updated == null) return _error(404, 'USER_NOT_FOUND', 'Không tìm thấy người dùng.');
      return _ok(updated.toJson());
    });
  }

  Future<Response> _getMomoConfig(Request req) async {
    final cfg = await _repo.getMomoPaymentConfig();
    final uploadedQr = await _storage.readMomoQrFile();
    final defaultQr = uploadedQr == null ? await _momo.readDefaultQrImage() : null;
    final hasAnyQr = uploadedQr != null || defaultQr != null;
    return _ok(
      cfg.toJson(origin: _publicOrigin(req), hasQrImage: hasAnyQr),
    );
  }

  Future<Response> _serveMomoQr(Request req) async {
    final uploadedQr = await _storage.readMomoQrFile();
    final qr = uploadedQr ?? await _momo.readDefaultQrImage();
    if (qr == null) {
      return _error(404, 'QR_NOT_FOUND', 'Chưa cấu hình ảnh mã QR MoMo.');
    }
    return Response.ok(
      qr.bytes,
      headers: {
        'content-type': qr.mimeType,
        'cache-control': 'no-store',
      },
    );
  }

  Future<Response> _listMyPaymentOrders(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final origin = _publicOrigin(req);
    final orders = await _repo.listUserPaymentOrders(userId);
    return _ok({
      'items': orders.map((o) => o.toJson(origin: origin)).toList(),
    });
  }

  Future<Response> _cancelSubscription(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final updated = await _repo.cancelSubscription(userId);
    if (updated == null) return _error(404, 'USER_NOT_FOUND', 'Không tìm thấy người dùng.');
    return _ok(updated.toJson());
  }

  Future<Response> _createQrOrder(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      final planCode = body['planCode'] as String? ?? 'dream_plus_monthly';
      final method = body['paymentMethod'] as String? ?? 'momo_qr';
      final order = await _repo.createQrPaymentOrder(
        userId: userId,
        planCode: planCode,
        paymentMethod: method,
      );
      if (order == null) {
        return _error(400, 'INVALID_PLAN', 'Gói Dream.plus không hợp lệ.');
      }
      return _ok(order.toJson(origin: _publicOrigin(req)), statusCode: 201);
    });
  }

  Future<Response> _getQrOrder(Request req, String orderId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final order = await _repo.getPaymentOrder(userId, orderId);
    if (order == null) {
      return _error(404, 'ORDER_NOT_FOUND', 'Không tìm thấy đơn thanh toán.');
    }
    return _ok(order.toJson(origin: _publicOrigin(req)));
  }

  Future<Response> _submitQrProof(Request req, String orderId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final existing = await _repo.getPaymentOrder(userId, orderId);
    if (existing == null) {
      return _error(404, 'ORDER_NOT_FOUND', 'Không tìm thấy đơn thanh toán.');
    }

    var reference = '';
    var note = '';
    String? savedImagePath;

    final contentTypeHeader = req.headers['content-type'] ?? '';
    if (contentTypeHeader.toLowerCase().contains('multipart/form-data')) {
      final mediaType = MediaType.parse(contentTypeHeader);
      final boundary = mediaType.parameters['boundary'];
      if (boundary == null || boundary.isEmpty) {
        return _error(400, 'INVALID_MULTIPART', 'Thiếu multipart boundary.');
      }
      final transformer = MimeMultipartTransformer(boundary);
      await for (final part in transformer.bind(req.read())) {
        final disposition = part.headers['content-disposition'] ?? '';
        final nameMatch = RegExp(r'name="([^"]+)"').firstMatch(disposition);
        final fieldName = nameMatch?.group(1) ?? '';
        final fileMatch = RegExp(r'filename="([^"]+)"').firstMatch(disposition);
        if (fileMatch != null || fieldName == 'file' || fieldName == 'proof') {
          final filename = fileMatch?.group(1) ?? 'proof.jpg';
          final ext = filename.contains('.') ? filename.split('.').last.toLowerCase() : 'jpg';
          final mime = LocalAudioFileStorage.allowedCoverExtensions[ext];
          if (mime == null) {
            return _error(400, 'INVALID_IMAGE', 'Chỉ hỗ trợ ảnh biên lai PNG, JPG hoặc WEBP.');
          }
          final bytes = <int>[];
          await for (final chunk in part) {
            bytes.addAll(chunk);
            if (bytes.length > LocalAudioFileStorage.maxCoverBytes) {
              return _error(413, 'FILE_TOO_LARGE', 'Ảnh biên lai tối đa 5 MB.');
            }
          }
          if (bytes.isNotEmpty) {
            final saved = await _storage.savePaymentProofBytes(
              orderId: orderId,
              extension: ext,
              mimeType: mime,
              bytes: bytes,
            );
            savedImagePath = saved.relativePath;
          }
        } else {
          final val = (await utf8.decoder.bind(part).join()).trim();
          if (fieldName == 'reference' || fieldName == 'transactionId') {
            reference = val;
          } else if (fieldName == 'note') {
            note = val;
          }
        }
      }
    } else {
      try {
        final body = await _readJsonBody(req);
        reference = (body['reference'] as String? ?? body['transactionId'] as String? ?? '').trim();
        note = (body['note'] as String? ?? '').trim();
      } on _InvalidJsonException {
        return _error(400, 'INVALID_JSON', 'Payload JSON không hợp lệ.');
      }
    }

    if (reference.isEmpty && savedImagePath == null) {
      return _error(
        400,
        'PROOF_REQUIRED',
        'Vui lòng nhập mã giao dịch MoMo hoặc tải ảnh chụp biên lai.',
      );
    }

    final result = await _repo.submitPaymentOrderProof(
      userId: userId,
      orderId: orderId,
      reference: reference,
      note: note,
      proofImagePath: savedImagePath,
    );
    return switch (result.status) {
      MutationStatus.ok => _ok(result.order!.toJson(origin: _publicOrigin(req))),
      MutationStatus.conflict => _error(
          409,
          'ORDER_NOT_PAYABLE',
          'Không thể gửi xác nhận cho đơn ở trạng thái ${result.order?.status}.',
        ),
      MutationStatus.notFound || MutationStatus.forbidden =>
        _error(404, 'ORDER_NOT_FOUND', 'Không tìm thấy đơn thanh toán.'),
    };
  }

  Future<Response> _serveQrProofImage(Request req, String orderId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final order = await _repo.getPaymentOrderById(orderId);
    if (order == null) {
      return _error(404, 'ORDER_NOT_FOUND', 'Không tìm thấy đơn thanh toán.');
    }
    final isAdmin = (await _requireAdminUser(req)) != null;
    if (order.userId != userId && !isAdmin) {
      return _error(403, 'FORBIDDEN', 'Bạn không có quyền xem ảnh biên lai này.');
    }
    final proof = await _storage.readPaymentProofFile(orderId);
    if (proof == null) {
      return _error(404, 'PROOF_NOT_FOUND', 'Đơn hàng chưa có ảnh biên lai.');
    }
    return Response.ok(
      proof.bytes,
      headers: {
        'content-type': proof.mimeType,
        'cache-control': 'private, max-age=300',
      },
    );
  }

  Future<Response> _handleMomoIpnWebhook(Request req) => _withJson(req, (body) async {
        if (!_momo.isBusinessIpnConfigured) {
          return _error(
            503,
            'MOMO_IPN_NOT_CONFIGURED',
            'MoMo Business IPN chưa được cấu hình trên máy chủ.',
          );
        }
        if (!_momo.verifyIpnSignature(body)) {
          return _error(401, 'INVALID_SIGNATURE', 'Chữ ký HMAC MoMo IPN không hợp lệ.');
        }
        final resultCode = (body['resultCode'] as num?)?.toInt() ?? -1;
        final orderId = (body['orderId'] as String? ?? '').trim();
        final amount = (body['amount'] as num?)?.toInt() ?? 0;
        final transId = '${body['transId'] ?? ''}'.trim();
        if (resultCode != 0) {
          return _ok({'received': true, 'ignored': true, 'resultCode': resultCode});
        }
        final res = await _repo.confirmPaymentOrderByWebhook(
          orderId: orderId,
          amountVnd: amount,
          transId: transId,
        );
        return switch (res.status) {
          MutationStatus.ok => _ok({
              'received': true,
              'order': res.order!.toJson(origin: _publicOrigin(req)),
            }),
          MutationStatus.conflict => _error(
              409,
              'AMOUNT_MISMATCH',
              'Số tiền thanh toán không khớp với đơn hàng.',
            ),
          MutationStatus.notFound || MutationStatus.forbidden =>
            _error(404, 'ORDER_NOT_FOUND', 'Không tìm thấy đơn thanh toán.'),
        };
      });

  Future<Response> _confirmQrOrder(Request req, String orderId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    if (!_enableMockPayment) {
      return _error(
        403,
        'MOCK_PAYMENT_DISABLED',
        'Không thể tự xác nhận đơn ở Production. Vui lòng gửi mã giao dịch MoMo để duyệt hoặc thanh toán qua IPN.',
      );
    }
    final result = await _repo.confirmPaymentOrder(userId, orderId);
    return switch (result.status) {
      MutationStatus.ok => _ok({
          'order': result.order!.toJson(origin: _publicOrigin(req)),
          'user': result.user!.toJson(),
        }),
      MutationStatus.conflict => _error(
          409,
          'ORDER_NOT_PAYABLE',
          'Đơn thanh toán đã hết hạn hoặc bị hủy (${result.order?.status}).',
        ),
      MutationStatus.notFound || MutationStatus.forbidden =>
        _error(404, 'ORDER_NOT_FOUND', 'Không tìm thấy đơn thanh toán.'),
    };
  }

  Future<Response> _cancelQrOrder(Request req, String orderId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final result = await _repo.cancelPaymentOrder(userId, orderId);
    return switch (result.status) {
      MutationStatus.ok => _ok(result.order!.toJson(origin: _publicOrigin(req))),
      MutationStatus.conflict => _error(
          409,
          'ORDER_ALREADY_FINALIZED',
          'Không thể hủy đơn ở trạng thái ${result.order?.status}.',
        ),
      MutationStatus.notFound || MutationStatus.forbidden =>
        _error(404, 'ORDER_NOT_FOUND', 'Không tìm thấy đơn thanh toán.'),
    };
  }

  Future<Response> _adminDashboard(Request req) async {
    final admin = await _requireAdminUser(req);
    if (admin == null) {
      return _error(403, 'ADMIN_REQUIRED', 'Chỉ tài khoản quản trị mới được xem Dashboard thống kê.');
    }
    final stats = await _repo.getAdminDashboardStats();
    return _ok(
      stats.toJson(activeWsConnectionsOverride: _roomHub.activeConnectionCount),
    );
  }

  Future<Response> _adminListPaymentOrders(Request req) async {
    final admin = await _requireAdminUser(req);
    if (admin == null) {
      return _error(403, 'ADMIN_REQUIRED', 'Chỉ tài khoản quản trị mới được truy cập.');
    }
    final status = req.url.queryParameters['status'];
    final origin = _publicOrigin(req);
    final orders = await _repo.listAdminPaymentOrders(status: status);
    return _ok({
      'items': orders.map((o) => o.toJson(origin: origin)).toList(),
    });
  }

  Future<Response> _adminApprovePaymentOrder(Request req, String orderId) async {
    final admin = await _requireAdminUser(req);
    if (admin == null) {
      return _error(403, 'ADMIN_REQUIRED', 'Chỉ tài khoản quản trị mới được duyệt đơn.');
    }
    return _withJson(req, (body) async {
      final note = (body['note'] as String? ?? '').trim();
      final res = await _repo.approvePaymentOrderByAdmin(
        orderId: orderId,
        reviewerId: admin.id,
        note: note,
      );
      return switch (res.status) {
        MutationStatus.ok => _ok({
            'order': res.order!.toJson(origin: _publicOrigin(req)),
            'user': res.user?.toJson(),
          }),
        MutationStatus.conflict => _error(
            409,
            'ORDER_CONFLICT',
            'Không thể duyệt đơn đã hủy.',
          ),
        MutationStatus.notFound || MutationStatus.forbidden =>
          _error(404, 'ORDER_NOT_FOUND', 'Không tìm thấy đơn thanh toán.'),
      };
    });
  }

  Future<Response> _adminRejectPaymentOrder(Request req, String orderId) async {
    final admin = await _requireAdminUser(req);
    if (admin == null) {
      return _error(403, 'ADMIN_REQUIRED', 'Chỉ tài khoản quản trị mới được từ chối đơn.');
    }
    return _withJson(req, (body) async {
      final note = (body['note'] as String? ?? body['reason'] as String? ?? '').trim();
      final res = await _repo.rejectPaymentOrderByAdmin(
        orderId: orderId,
        reviewerId: admin.id,
        note: note,
      );
      return switch (res.status) {
        MutationStatus.ok => _ok({
            'order': res.order!.toJson(origin: _publicOrigin(req)),
          }),
        MutationStatus.conflict => _error(
            409,
            'ORDER_CONFLICT',
            'Không thể từ chối đơn đã thanh toán.',
          ),
        MutationStatus.notFound || MutationStatus.forbidden =>
          _error(404, 'ORDER_NOT_FOUND', 'Không tìm thấy đơn thanh toán.'),
      };
    });
  }

  Future<Response> _adminUpdateMomoConfig(Request req) async {
    final admin = await _requireAdminUser(req);
    if (admin == null) {
      return _error(403, 'ADMIN_REQUIRED', 'Chỉ tài khoản quản trị mới được cấu hình MoMo.');
    }
    return _withJson(req, (body) async {
      final modeRaw = body['mode'] as String?;
      final mode = modeRaw == null
          ? null
          : (modeRaw == 'business_ipn' ? 'business_ipn' : 'personal_qr');
      final updated = await _repo.updateMomoPaymentConfig(
        mode: mode,
        walletName: (body['walletName'] as String?)?.trim(),
        walletPhone: (body['walletPhone'] as String?)?.trim(),
        instructions: (body['instructions'] as String?)?.trim(),
      );
      final hasQr = (await _storage.readMomoQrFile()) != null ||
          (await _momo.readDefaultQrImage()) != null;
      return _ok(updated.toJson(origin: _publicOrigin(req), hasQrImage: hasQr));
    });
  }

  Future<Response> _adminUploadMomoQr(Request req) async {
    final admin = await _requireAdminUser(req);
    if (admin == null) {
      return _error(403, 'ADMIN_REQUIRED', 'Chỉ tài khoản quản trị mới được tải ảnh QR MoMo.');
    }
    final contentTypeHeader = req.headers['content-type'] ?? '';
    if (!contentTypeHeader.toLowerCase().contains('multipart/form-data')) {
      return _error(400, 'INVALID_MULTIPART', 'Cần gửi ảnh QR bằng multipart/form-data.');
    }
    final mediaType = MediaType.parse(contentTypeHeader);
    final boundary = mediaType.parameters['boundary'];
    if (boundary == null || boundary.isEmpty) {
      return _error(400, 'INVALID_MULTIPART', 'Thiếu multipart boundary.');
    }

    String? ext;
    String? mime;
    final bytes = <int>[];
    final transformer = MimeMultipartTransformer(boundary);
    await for (final part in transformer.bind(req.read())) {
      final disposition = part.headers['content-disposition'] ?? '';
      final fileMatch = RegExp(r'filename="([^"]+)"').firstMatch(disposition);
      if (fileMatch == null && !disposition.contains('name="file"')) {
        await part.drain<void>();
        continue;
      }
      if (bytes.isNotEmpty) {
        await part.drain<void>();
        continue;
      }
      final filename = fileMatch?.group(1) ?? 'momo_qr.png';
      ext = filename.contains('.') ? filename.split('.').last.toLowerCase() : 'png';
      mime = LocalAudioFileStorage.allowedCoverExtensions[ext];
      if (mime == null) {
        return _error(400, 'INVALID_IMAGE', 'Chỉ hỗ trợ ảnh PNG, JPG hoặc WEBP.');
      }
      await for (final chunk in part) {
        bytes.addAll(chunk);
        if (bytes.length > LocalAudioFileStorage.maxCoverBytes) {
          return _error(413, 'FILE_TOO_LARGE', 'Ảnh QR MoMo tối đa 5 MB.');
        }
      }
    }

    if (bytes.isEmpty || ext == null || mime == null) {
      return _error(400, 'MISSING_FILE', 'Vui lòng chọn tệp ảnh mã QR MoMo.');
    }
    await _storage.saveMomoQrBytes(extension: ext, mimeType: mime, bytes: bytes);
    final updated = await _repo.updateMomoPaymentConfig(hasCustomQrImage: true);
    return _ok(
      updated.toJson(origin: _publicOrigin(req), hasQrImage: true),
      statusCode: 201,
    );
  }

  Future<Response> _adminDeleteMomoQr(Request req) async {
    final admin = await _requireAdminUser(req);
    if (admin == null) {
      return _error(403, 'ADMIN_REQUIRED', 'Chỉ tài khoản quản trị mới được xóa ảnh QR MoMo.');
    }
    await _storage.deleteMomoQrFile();
    final updated = await _repo.updateMomoPaymentConfig(hasCustomQrImage: false);
    final hasDefault = (await _momo.readDefaultQrImage()) != null;
    return _ok(updated.toJson(origin: _publicOrigin(req), hasQrImage: hasDefault));
  }

  Future<Response> _getDiscover(Request req) async {
    final mood = req.url.queryParameters['mood'] ?? 'for_you';
    final userId = _effectiveUserId(req);
    final payload = await _repo.getDiscover(
      userId: userId,
      moodSlug: mood,
    );
    return _ok(payload.toJson(viewerUserId: userId));
  }

  Future<Response> _getDiscoverMoods(Request req) async {
    final payload = await _repo.getDiscover(
      userId: _effectiveUserId(req),
      moodSlug: req.url.queryParameters['mood'] ?? 'for_you',
    );
    return _ok({'items': payload.moods.map((m) => m.toJson()).toList()});
  }

  Future<Response> _getForYou(Request req) async {
    final mood = req.url.queryParameters['mood'] ?? 'for_you';
    final limit = int.tryParse(req.url.queryParameters['limit'] ?? '20') ?? 20;
    final offset = int.tryParse(req.url.queryParameters['offset'] ?? '0') ?? 0;
    final items = await _repo.getTasteMatches(
      userId: _effectiveUserId(req),
      moodSlug: mood,
      limit: limit.clamp(1, 50),
      offset: offset < 0 ? 0 : offset,
    );
    return _ok({'items': items.map((p) => p.toJson()).toList()});
  }

  Future<Response> _getNotifications(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _ok({'items': const []});
    final items = await _repo.getNotifications(userId);
    return _ok({'items': items.map((n) => n.toJson()).toList()});
  }

  Future<Response> _markNotificationsRead(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      await _repo.markNotificationsRead(
        userId,
        notificationId: body['notificationId'] as String?,
      );
      final items = await _repo.getNotifications(userId);
      return _ok({'items': items.map((n) => n.toJson()).toList()});
    });
  }

  Future<List<TrackItem>> _syncAndMergeSpotify({
    String query = '',
    String genre = 'all',
    String? market,
    int limit = 10,
  }) async {
    final merged = <String, TrackItem>{};
    if (_spotify.isConfigured) {
      final live = await _spotify.fetchTracks(
        query: query,
        genre: genre,
        market: market,
        limit: limit,
      );
      if (live.tracks.isNotEmpty) {
        try {
          await _repo.upsertExternalTracks(live.tracks);
        } catch (_) {}
        for (final t in live.tracks) {
          merged[t.id] = t;
        }
      }
    }
    try {
      final dbCached = query.trim().isNotEmpty
          ? await _repo.searchExternalTracks(
              query: query,
              sourceType: 'spotify',
              genreSlug: genre == 'all' ? null : genre,
              limit: limit,
            )
          : await _repo.getExternalTracks(
              sourceType: 'spotify',
              genreSlug: genre == 'all' ? null : genre,
              limit: limit,
            );
      for (final t in dbCached) {
        merged.putIfAbsent(t.id, () => t);
      }
    } catch (_) {}
    return merged.values.take(limit.clamp(1, 20)).toList();
  }

  Future<List<TrackItem>> _syncAndMergeAudius({
    String query = '',
    String genre = 'all',
    int limit = 15,
  }) async {
    final merged = <String, TrackItem>{};
    final live = await _audius.fetchTracks(
      query: query,
      genre: genre,
      limit: limit,
    );
    if (live.tracks.isNotEmpty) {
      try {
        await _repo.upsertExternalTracks(live.tracks);
      } catch (_) {}
      for (final t in live.tracks) {
        merged[t.id] = t;
      }
    }
    try {
      final dbCached = query.trim().isNotEmpty
          ? await _repo.searchExternalTracks(
              query: query,
              sourceType: 'audius',
              genreSlug: genre == 'all' || genre == 'trending' ? null : genre,
              limit: limit,
            )
          : await _repo.getExternalTracks(
              sourceType: 'audius',
              genreSlug: genre == 'all' || genre == 'trending' ? null : genre,
              limit: limit,
            );
      for (final t in dbCached) {
        merged.putIfAbsent(t.id, () => t);
      }
    } catch (_) {}
    return merged.values.take(limit.clamp(1, 30)).toList();
  }

  Future<List<TrackItem>> _syncAndMergeCharts({
    String query = '',
    String genre = 'v-pop',
    int limit = 15,
  }) async {
    final merged = <String, TrackItem>{};
    final live = await _charts.fetchTracks(
      query: query,
      genre: genre,
      limit: limit,
    );
    if (live.tracks.isNotEmpty) {
      try {
        await _repo.upsertExternalTracks(live.tracks);
      } catch (_) {}
      for (final t in live.tracks) {
        merged[t.id] = t;
      }
    }
    if (merged.isEmpty) {
      try {
        final dbCached = query.trim().isNotEmpty
            ? [
                ...await _repo.searchExternalTracks(
                  query: query,
                  sourceType: 'deezer',
                  limit: limit,
                ),
                ...await _repo.searchExternalTracks(
                  query: query,
                  sourceType: 'itunes',
                  limit: limit,
                ),
              ]
            : [
                ...await _repo.getExternalTracks(
                  sourceType: 'deezer',
                  genreSlug: genre == 'all' ? null : genre,
                  limit: limit,
                ),
                ...await _repo.getExternalTracks(
                  sourceType: 'itunes',
                  genreSlug: genre == 'all' ? null : genre,
                  limit: limit,
                ),
              ];
        for (final t in dbCached) {
          merged.putIfAbsent(t.id, () => t);
        }
      } catch (_) {}
    }
    return merged.values.take(limit.clamp(1, 25)).toList();
  }

  Future<Response> _search(Request req) async {
    final q = (req.url.queryParameters['q'] ?? '').trim();
    final type = req.url.queryParameters['type'] ?? 'all';
    final results = await _repo.search(
      userId: _effectiveUserId(req),
      query: q,
      type: type,
    );

    List<TrackItem> chartTracks = const [];
    List<TrackItem> audiusTracks = const [];
    List<TrackItem> spotifyTracks = const [];
    List<TrackItem> globalTracks = const [];
    if (q.isNotEmpty && (type == 'all' || type == 'tracks')) {
      final fetched = await Future.wait<List<TrackItem>>([
        _syncAndMergeCharts(query: q, limit: 12)
            .timeout(const Duration(seconds: 4), onTimeout: () => const []),
        _syncAndMergeAudius(query: q, limit: 12)
            .timeout(const Duration(seconds: 4), onTimeout: () => const []),
        _syncAndMergeSpotify(query: q, limit: 10)
            .timeout(const Duration(seconds: 4), onTimeout: () => const []),
      ]);
      chartTracks = fetched[0];
      audiusTracks = fetched[1];
      spotifyTracks = fetched[2];
      if (_jamendo.isConfigured) {
        try {
          final jam = await _jamendo.fetchTracks(query: q, limit: 10);
          if (jam.tracks.isNotEmpty) {
            await _repo.upsertExternalTracks(jam.tracks);
            globalTracks = jam.tracks;
          }
        } catch (_) {
          globalTracks = await _repo.searchExternalTracks(
            query: q,
            sourceType: 'jamendo',
            limit: 10,
          );
        }
      } else {
        globalTracks = await _repo.searchExternalTracks(
          query: q,
          sourceType: 'jamendo',
          limit: 10,
        );
      }
    }

    return _ok({
      ...results,
      'chartTracks': chartTracks.map((t) => t.toJson()).toList(),
      'audiusTracks': audiusTracks.map((t) => t.toJson()).toList(),
      'spotifyTracks': spotifyTracks.map((t) => t.toJson()).toList(),
      'globalTracks': globalTracks.map((t) => t.toJson()).toList(),
    });
  }

  Future<Response> _voiceSearch(Request req) => _withJson(req, (body) async {
        final transcript = (body['transcript'] as String? ?? '').trim();
        if (transcript.isEmpty) {
          return _error(400, 'EMPTY_TRANSCRIPT', 'Không nhận được nội dung giọng nói.');
        }
        final results = await _repo.search(
          userId: _effectiveUserId(req),
          query: transcript,
        );
        final fetched = await Future.wait<List<TrackItem>>([
          _syncAndMergeCharts(query: transcript, limit: 10),
          _syncAndMergeAudius(query: transcript, limit: 10),
          _syncAndMergeSpotify(query: transcript, limit: 10),
        ]);
        return _ok({
          'transcript': transcript,
          ...results,
          'chartTracks': fetched[0].map((t) => t.toJson()).toList(),
          'audiusTracks': fetched[1].map((t) => t.toJson()).toList(),
          'spotifyTracks': fetched[2].map((t) => t.toJson()).toList(),
        });
      });

  Future<Response> _getRecentSearch(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final items = await _repo.getSearchHistory(userId);
    return _ok({'items': items.map((e) => e.toJson()).toList()});
  }

  Future<Response> _addRecentSearch(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      final item = await _repo.addSearchHistory(
        userId: userId,
        targetType: body['targetType'] as String? ?? 'playlist',
        targetId: body['targetId'] as String? ?? '',
        title: body['title'] as String? ?? '',
        subtitle: body['subtitle'] as String? ?? '',
        coverUrl: body['coverUrl'] as String? ?? '',
      );
      return _ok(item.toJson(), statusCode: 201);
    });
  }

  Future<Response> _deleteRecentSearchItem(Request req, String historyId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    await _repo.deleteSearchHistoryItem(userId, historyId);
    return _ok({'deleted': true});
  }

  Future<Response> _clearRecentSearch(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    await _repo.clearSearchHistory(userId);
    return _ok({'cleared': true});
  }

  Future<Response> _getGenres(Request req) async {
    final genres = await _repo.getGenres();
    return _ok({'items': genres.map((g) => g.toJson()).toList()});
  }

  Future<Response> _getGenreDetail(Request req, String slug) async {
    final detail = await _repo.getGenreDetail(_effectiveUserId(req), slug);
    if (detail == null) {
      return _error(404, 'GENRE_NOT_FOUND', 'Không tìm thấy thể loại.');
    }
    final fetched = await Future.wait<List<TrackItem>>([
      _syncAndMergeCharts(genre: slug, limit: 8),
      _syncAndMergeAudius(genre: slug, limit: 8),
      _syncAndMergeSpotify(genre: slug, limit: 6),
    ]);
    final extra = [...fetched[0], ...fetched[1], ...fetched[2]];
    if (extra.isNotEmpty) {
      final existing = (detail['tracks'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .toList();
      final seen = existing.map((e) => e['id']?.toString() ?? '').toSet();
      final merged = <Map<String, dynamic>>[
        ...existing,
        for (final t in extra)
          if (seen.add(t.id)) t.toJson(),
      ];
      return _ok({...detail, 'tracks': merged});
    }
    return _ok(detail);
  }

  Future<Response> _recognize(Request req) => _withJson(req, (body) async {
        final userId = _effectiveUserId(req);
        final hint = body['hint'] as String?;
        final track = await _repo.recognizeAudioSample(userId, hint: hint);
        if (track == null) {
          return _ok({'matched': false, 'confidence': 0.0, 'track': null});
        }
        return _ok({
          'matched': true,
          'confidence': 0.96,
          'offsetMs': 12000,
          'track': track.toJson(viewerUserId: userId),
        });
      });

  // --- Upload & Per-user Audio Track Management ---

  Future<Response> _uploadTrack(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');

    final profile = await _repo.getUserProfile(userId);
    if (profile == null) return _error(404, 'USER_NOT_FOUND', 'Không tìm thấy người dùng.');
    final maxBytes = (!_billingEnabled || profile.planTier == 'plus')
        ? LocalAudioFileStorage.maxPlusBytes
        : LocalAudioFileStorage.maxFreeBytes;

    final rawContentType = req.headers['content-type'];
    if (rawContentType == null) {
      return _error(400, 'INVALID_CONTENT_TYPE', 'Yêu cầu multipart/form-data.');
    }
    final mediaType = MediaType.parse(rawContentType);
    if (mediaType.mimeType != 'multipart/form-data') {
      return _error(400, 'INVALID_CONTENT_TYPE', 'Yêu cầu multipart/form-data.');
    }
    final boundary = mediaType.parameters['boundary'];
    if (boundary == null || boundary.isEmpty) {
      return _error(400, 'MISSING_BOUNDARY', 'Thiếu boundary trong multipart/form-data.');
    }

    final fields = <String, String>{};
    String? originalFilename;
    SavedAudioFile? savedFile;
    String? uploadedCoverUrl;
    final pendingTrackId = 'trk_${DateTime.now().microsecondsSinceEpoch}_${++_trackSeq}';
    Response? uploadError;
    var hasFilePart = false;

    final parts = MimeMultipartTransformer(boundary).bind(req.read());
    await for (final part in parts) {
      if (uploadError != null) {
        await part.drain<void>();
        continue;
      }
      final disposition = part.headers['content-disposition'] ?? '';
      final nameMatch = RegExp(r'name="([^"]+)"').firstMatch(disposition);
      final fieldName = nameMatch?.group(1) ?? '';
      final filenameMatch = RegExp(r'filename="([^"]*)"').firstMatch(disposition);
      final filename = filenameMatch?.group(1);

      if (fieldName == 'cover' && filename != null && filename.isNotEmpty) {
        final coverFormat = LocalAudioFileStorage.detectCoverFormat(
          filename: filename,
          headerMimeType: part.headers['content-type'],
        );
        if (coverFormat == null) {
          await part.drain<void>();
          continue;
        }
        final coverChunks = <int>[];
        var tooBig = false;
        await for (final chunk in part) {
          if (coverChunks.length + chunk.length > LocalAudioFileStorage.maxCoverBytes) {
            tooBig = true;
            break;
          }
          coverChunks.addAll(chunk);
        }
        if (!tooBig && coverChunks.isNotEmpty) {
          await _storage.saveCoverBytes(
            userId: userId,
            trackId: pendingTrackId,
            extension: coverFormat.extension,
            mimeType: coverFormat.mimeType,
            bytes: coverChunks,
          );
          uploadedCoverUrl =
              '${_publicOrigin(req)}/api/v1/tracks/$pendingTrackId/cover';
        }
      } else if ((fieldName == 'file' || (filename != null && filename.isNotEmpty)) &&
          savedFile == null) {
        hasFilePart = true;
        originalFilename = filename ?? 'audio.mp3';
        final partContentType = part.headers['content-type'];
        final format = LocalAudioFileStorage.detectFormat(
          filename: originalFilename,
          headerMimeType: partContentType,
        );
        if (format == null) {
          await part.drain<void>();
          uploadError = _error(
            400,
            'UNSUPPORTED_FORMAT',
            'Định dạng không hỗ trợ. Chỉ hỗ trợ .mp3, .wav, .m4a, .aac, .flac, .ogg.',
          );
          continue;
        }
        try {
          savedFile = await _storage.saveAudioStream(
            userId: userId,
            trackId: pendingTrackId,
            extension: format.extension,
            mimeType: format.mimeType,
            stream: part,
            maxBytes: maxBytes,
          );
        } on AudioFileTooLargeException {
          await part.drain<void>();
          uploadError = _error(
            413,
            'FILE_TOO_LARGE',
            'Dung lượng file vượt quá giới hạn (${maxBytes ~/ (1024 * 1024)} MB).',
          );
          continue;
        }
      } else if (fieldName.isNotEmpty) {
        fields[fieldName] = await utf8.decodeStream(part);
      } else {
        await part.drain<void>();
      }
    }

    if (uploadError != null) {
      return uploadError;
    }

    if (!hasFilePart || savedFile == null || savedFile.sizeBytes == 0) {
      if (savedFile != null) {
        await _storage.deleteFile(savedFile.relativePath);
      }
      return _error(400, 'EMPTY_FILE', 'Vui lòng chọn file âm thanh hợp lệ.');
    }

    final saved = savedFile;
    final trackId = pendingTrackId;
    final localAudioFile = _storage.resolveLocalFile(saved.relativePath);
    final embedded =
        localAudioFile != null ? _embeddedMeta.extractFromFile(localAudioFile) : null;

    if (uploadedCoverUrl == null &&
        embedded?.coverBytes != null &&
        embedded?.coverExtension != null &&
        embedded?.coverMimeType != null) {
      await _storage.saveCoverBytes(
        userId: userId,
        trackId: trackId,
        extension: embedded!.coverExtension!,
        mimeType: embedded.coverMimeType!,
        bytes: embedded.coverBytes!,
      );
      uploadedCoverUrl = '${_publicOrigin(req)}/api/v1/tracks/$trackId/cover';
    }

    final rawName = (originalFilename ?? 'Bai hat moi').replaceAll(RegExp(r'\.[^.]+$'), '');
    final title = (fields['title'] ?? '').trim().isNotEmpty
        ? fields['title']!.trim()
        : (embedded?.title ?? rawName);
    final artistName = (fields['artistName'] ?? '').trim().isNotEmpty
        ? fields['artistName']!.trim()
        : (embedded?.artist ?? profile.displayName);
    final albumTitle = (fields['albumTitle'] ?? '').trim().isNotEmpty
        ? fields['albumTitle']!.trim()
        : (embedded?.album ?? 'Tải lên cá nhân');
    final genreSlug = (fields['genreSlug'] ?? '').trim().isNotEmpty
        ? fields['genreSlug']!.trim()
        : 'indie-viet';
    final visibilityRaw = (fields['visibility'] ?? 'public').trim().toLowerCase();
    final visibility = (visibilityRaw == 'private') ? 'private' : 'public';
    final requestedDuration = int.tryParse(fields['durationMs'] ?? '');
    final durationMs = (requestedDuration != null && requestedDuration > 0 && requestedDuration != 180000)
        ? requestedDuration
        : (embedded?.durationMs ?? requestedDuration ?? 180000);
    final moodRaw = (fields['moodTags'] ?? 'for_you').trim();
    final moodTags = moodRaw
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final lyricsRaw = (fields['lyrics'] ?? '').trim().isNotEmpty
        ? fields['lyrics']!
        : (embedded?.lyricsText ?? '');
    final parsedLyrics = lyricsRaw.trim().isNotEmpty
        ? LyricLine.parseLyricsText(lyricsRaw)
        : const <LyricLine>[];

    final extFallback = saved.relativePath.split('.').last;
    try {
      final track = await _repo.createUploadedTrack(
        trackId: trackId,
        ownerUserId: userId,
        title: title,
        artistName: artistName,
        albumTitle: albumTitle,
        durationMs: durationMs,
        filePath: saved.relativePath,
        originalFilename: originalFilename ?? '$trackId.$extFallback',
        mimeType: saved.mimeType,
        fileSizeBytes: saved.sizeBytes,
        visibility: visibility,
        genreSlug: genreSlug,
        moodTags: moodTags.isEmpty ? const ['for_you'] : moodTags,
        coverUrl: uploadedCoverUrl ?? fields['coverUrl'],
        lyrics: parsedLyrics,
      );

      // Enqueue non-blocking FFmpeg multi-bitrate + -14 LUFS background transcode
      _transcoder.enqueueTrack(
        trackId: track.id,
        sourceRelativePath: saved.relativePath,
      );

      return _ok(track.toJson(viewerUserId: userId), statusCode: 201);
    } catch (e) {
      await _storage.deleteFile(saved.relativePath);
      rethrow;
    }
  }

  Future<Response> _getMyTracks(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final tracks = await _repo.getUserUploadedTracks(userId);
    return _ok({
      'items': tracks.map((t) => t.toJson(viewerUserId: userId)).toList(),
    });
  }

  Future<Response> _getTrack(Request req, String trackId) async {
    final userId = _optionalUserId(req);
    final track = await _repo.getTrack(userId, trackId);
    if (track == null) return _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.');
    return _ok(track.toJson(viewerUserId: userId));
  }

  Future<Response> _updateTrack(Request req, String trackId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      final visibility = body['visibility'] as String?;
      if (visibility != null && visibility != 'private' && visibility != 'public') {
        return _error(400, 'INVALID_VISIBILITY', 'Chế độ hiển thị phải là private hoặc public.');
      }
      final res = await _repo.updateTrackMetadata(
        userId: userId,
        trackId: trackId,
        title: body['title'] as String?,
        artistName: body['artistName'] as String?,
        albumTitle: body['albumTitle'] as String?,
        visibility: visibility,
        genreSlug: body['genreSlug'] as String?,
      );
      return switch (res.status) {
        MutationStatus.ok => _ok(res.track!.toJson(viewerUserId: userId)),
        MutationStatus.forbidden =>
          _error(403, 'FORBIDDEN', 'Bạn không có quyền chỉnh sửa bài hát này.'),
        MutationStatus.notFound || MutationStatus.conflict =>
          _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.'),
      };
    });
  }

  Future<Response> _deleteTrack(Request req, String trackId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final res = await _repo.deleteUploadedTrack(userId, trackId);
    if (res.status == MutationStatus.ok && res.track != null) {
      await _storage.deleteFile(res.track!.filePath);
      await _transcoder.deleteVariantsForTrack(trackId);
      return _ok({'deleted': true, 'trackId': trackId});
    }
    if (res.status == MutationStatus.forbidden) {
      return _error(403, 'FORBIDDEN', 'Bạn không có quyền xóa bài hát này.');
    }
    return _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.');
  }

  Future<Response> _getTrackStream(Request req, String trackId) async {
    final userId = _optionalUserId(req);
    final track = await _repo.getTrack(userId, trackId);
    if (track == null) return _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.');

    final profile = userId != null ? await _repo.getUserProfile(userId) : null;
    final requestedQuality = req.url.queryParameters['quality'] ?? 'auto';
    final unlockedAll = !_billingEnabled || profile?.planTier == 'plus';
    final grantedQuality = (requestedQuality == 'lossless' && !unlockedAll)
        ? 'high'
        : (requestedQuality == 'auto' ? (unlockedAll ? 'lossless' : 'high') : requestedQuality);

    final streamToken = _bearerToken(req) ??
        (profile != null ? _jwt.signUserToken(userId: profile.id, email: profile.email) : '');
    final tokenSuffix = streamToken.isNotEmpty ? '?token=$streamToken' : '';
    final variantQuery = streamToken.isNotEmpty
        ? '?token=$streamToken&quality=$grantedQuality'
        : '?quality=$grantedQuality';

    final origin = _publicOrigin(req);
    final storage = _storage;
    String streamUrl;
    if (storage is S3AudioFileStorage && storage.usePresignedStream) {
      final variant = await _transcoder.resolveVariantForQuality(track.id, grantedQuality);
      streamUrl = storage.buildDirectStreamUrl(variant?.relativePath ?? track.filePath);
    } else {
      streamUrl = '$origin/api/v1/tracks/${track.id}/audio$variantQuery';
    }

    return _ok({
      'trackId': track.id,
      'grantedQuality': grantedQuality,
      'format': track.mimeType,
      'streamUrl': streamUrl,
      'downloadUrl': '$origin/api/v1/tracks/${track.id}/download$tokenSuffix',
      'bitratesKbps': unlockedAll ? [128, 320, 1411] : [128, 256],
      'expiresAt': DateTime.now().toUtc().add(const Duration(hours: 2)).toIso8601String(),
    });
  }

  Future<Response> _streamTrackAudio(Request req, String trackId) async {
    final userId = _optionalUserId(req);
    final track = await _repo.getTrack(userId, trackId);
    if (track == null) return _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.');

    final requestedQuality = (req.url.queryParameters['quality'] ?? '').trim().toLowerCase();
    final variant = requestedQuality.isNotEmpty && requestedQuality != 'lossless'
        ? await _transcoder.resolveVariantForQuality(track.id, requestedQuality)
        : null;
    final effectivePath = variant?.relativePath ?? track.filePath;
    final effectiveMime = variant?.mimeType ?? track.mimeType;

    final totalLength = await _storage.getFileLength(effectivePath);
    if (totalLength == null || totalLength <= 0) {
      return _error(404, 'AUDIO_FILE_MISSING', 'File âm thanh không tồn tại trên hệ thống.');
    }

    if (req.method == 'HEAD') {
      return Response.ok(
        null,
        headers: {
          'content-type': effectiveMime,
          'accept-ranges': 'bytes',
          'content-length': '$totalLength',
          'cache-control': 'no-transform',
        },
      );
    }

    const maxOpenRangeChunkBytes = 2 * 1024 * 1024; // 2 MB chunk for open-ended Range requests
    final rangeHeader = req.headers['range'];
    if (rangeHeader != null && rangeHeader.startsWith('bytes=')) {
      final rangeSpec = rangeHeader.substring(6).split('-');
      final start = int.tryParse(rangeSpec[0]) ?? 0;
      final clampedStart = start.clamp(0, totalLength - 1);
      final hasExplicitEnd = rangeSpec.length > 1 && rangeSpec[1].trim().isNotEmpty;
      final requestedEnd = hasExplicitEnd
          ? (int.tryParse(rangeSpec[1].trim()) ?? totalLength - 1)
          : (clampedStart + maxOpenRangeChunkBytes - 1);
      final clampedEnd = requestedEnd.clamp(clampedStart, totalLength - 1);
      final contentLength = clampedEnd - clampedStart + 1;
      final byteStream = _storage.openReadRange(effectivePath, clampedStart, clampedEnd);

      return Response(
        206,
        body: byteStream,
        headers: {
          'content-type': effectiveMime,
          'accept-ranges': 'bytes',
          'content-range': 'bytes $clampedStart-$clampedEnd/$totalLength',
          'content-length': '$contentLength',
          'cache-control': 'no-transform',
        },
      );
    }

    final byteStream = _storage.openReadRange(effectivePath, 0, totalLength - 1);
    return Response.ok(
      byteStream,
      headers: {
        'content-type': effectiveMime,
        'accept-ranges': 'bytes',
        'content-length': '$totalLength',
        'cache-control': 'no-transform',
      },
    );
  }

  static bool _isAllowedExternalAudioHost(Uri uri) {
    if (uri.scheme != 'https') return false;
    final host = uri.host.toLowerCase();
    const allowedSuffixes = [
      'audius.co',
      'audiuscontent.com',
      'dzcdn.net',
      'mzstatic.com',
      'jamendo.com',
      'scdn.co',
    ];
    for (final suffix in allowedSuffixes) {
      if (host == suffix || host.endsWith('.$suffix')) return true;
    }
    // Audius community discovery/content nodes often serve streams via `/v1/tracks/.../stream`
    if (uri.path.contains('/v1/tracks/') && uri.path.endsWith('/stream')) {
      return !host.startsWith('127.') &&
          !host.startsWith('10.') &&
          !host.startsWith('192.168.') &&
          host != 'localhost';
    }
    return false;
  }

  Future<Response> _downloadTrackFile(Request req, String trackId) async {
    final userId = _optionalUserId(req);
    final track = await _repo.getTrack(userId, trackId);
    final queryExternalUrl = (req.url.queryParameters['externalUrl'] ?? '').trim();
    final queryTitle = (req.url.queryParameters['title'] ?? '').trim();

    if (track != null && track.filePath.isNotEmpty) {
      final totalLength = await _storage.getFileLength(track.filePath);
      if (totalLength != null && totalLength > 0) {
        if (userId != null && userId.isNotEmpty) {
          await _repo.setTrackDownloaded(userId, trackId, true);
        }
        final safeFilename = (track.originalFilename.isNotEmpty
                ? track.originalFilename
                : '${track.title}.mp3')
            .replaceAll('"', '');
        final byteStream = _storage.openReadRange(track.filePath, 0, totalLength - 1);
        return Response.ok(
          byteStream,
          headers: {
            'content-type': track.mimeType,
            'content-length': '$totalLength',
            'cache-control': 'no-transform',
            'content-disposition': 'attachment; filename="$safeFilename"',
          },
        );
      }
    }

    // External track proxy download (Audius / Deezer / iTunes / Jamendo) with SSRF host allowlist
    final externalRaw = (track?.externalStreamUrl ?? '').trim().isNotEmpty
        ? track!.externalStreamUrl.trim()
        : queryExternalUrl;
    if (externalRaw.isNotEmpty) {
      final parsed = Uri.tryParse(externalRaw);
      if (parsed == null || !_isAllowedExternalAudioHost(parsed)) {
        return _error(
          400,
          'UNSUPPORTED_EXTERNAL_URL',
          'Nguồn âm thanh ngoài không hỗ trợ tải trực tiếp.',
        );
      }
      try {
        final remote = await http
            .get(parsed, headers: const {'User-Agent': 'DreamMusic/1.0'})
            .timeout(const Duration(seconds: 25));
        if (remote.statusCode >= 200 && remote.statusCode < 300 && remote.bodyBytes.isNotEmpty) {
          if (userId != null && userId.isNotEmpty && track != null) {
            await _repo.setTrackDownloaded(userId, trackId, true);
          }
          final contentType = remote.headers['content-type']?.split(';').first.trim() ?? 'audio/mpeg';
          final ext = contentType.contains('mp4') || contentType.contains('m4a')
              ? 'm4a'
              : contentType.contains('ogg')
                  ? 'ogg'
                  : 'mp3';
          final rawName = queryTitle.isNotEmpty
              ? queryTitle
              : (track?.title.isNotEmpty == true ? track!.title : trackId);
          final safeBase = rawName.replaceAll(RegExp(r'["\\/:*?<>|]'), '').trim();
          final filename = '${safeBase.isEmpty ? trackId : safeBase}.$ext';
          return Response.ok(
            remote.bodyBytes,
            headers: {
              'content-type': contentType.startsWith('audio/') ? contentType : 'audio/mpeg',
              'content-length': '${remote.bodyBytes.length}',
              'cache-control': 'no-transform',
              'content-disposition': 'attachment; filename="$filename"',
            },
          );
        }
        return _error(
          502,
          'EXTERNAL_DOWNLOAD_FAILED',
          'Không thể tải tệp từ nguồn ngoài (HTTP ${remote.statusCode}).',
        );
      } catch (_) {
        return _error(
          502,
          'EXTERNAL_DOWNLOAD_FAILED',
          'Kết nối nguồn nhạc ngoài quá hạn khi tải tệp.',
        );
      }
    }

    if (track == null) return _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.');
    return _error(404, 'AUDIO_FILE_MISSING', 'File âm thanh không tồn tại trên hệ thống.');
  }

  Future<Response> _uploadTrackCover(Request req, String trackId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final rawContentType = req.headers['content-type'];
    if (rawContentType == null) {
      return _error(400, 'INVALID_CONTENT_TYPE', 'Yêu cầu multipart/form-data.');
    }
    final mediaType = MediaType.parse(rawContentType);
    final boundary = mediaType.parameters['boundary'];
    if (mediaType.mimeType != 'multipart/form-data' ||
        boundary == null ||
        boundary.isEmpty) {
      return _error(400, 'INVALID_CONTENT_TYPE', 'Yêu cầu multipart/form-data.');
    }

    final existing = await _repo.getTrack(userId, trackId);
    if (existing == null) return _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.');
    if (existing.ownerUserId != userId) {
      return _error(403, 'FORBIDDEN', 'Bạn không có quyền sửa ảnh bìa.');
    }

    final coverBytes = <int>[];
    AudioFormatInfo? coverFormat;
    final parts = MimeMultipartTransformer(boundary).bind(req.read());
    await for (final part in parts) {
      final disposition = part.headers['content-disposition'] ?? '';
      final filenameMatch = RegExp(r'filename="([^"]*)"').firstMatch(disposition);
      final filename = filenameMatch?.group(1) ?? 'cover.jpg';
      final detected = LocalAudioFileStorage.detectCoverFormat(
        filename: filename,
        headerMimeType: part.headers['content-type'],
      );
      if (detected != null && coverFormat == null) {
        coverFormat = detected;
        await for (final chunk in part) {
          if (coverBytes.length + chunk.length > LocalAudioFileStorage.maxCoverBytes) {
            await part.drain<void>();
            return _error(413, 'COVER_TOO_LARGE', 'Ảnh bìa vượt quá 5 MB.');
          }
          coverBytes.addAll(chunk);
        }
      } else {
        await part.drain<void>();
      }
    }

    if (coverFormat == null || coverBytes.isEmpty) {
      return _error(400, 'INVALID_COVER', 'Chỉ hỗ trợ ảnh bìa .jpg, .png, .webp.');
    }

    await _storage.saveCoverBytes(
      userId: userId,
      trackId: trackId,
      extension: coverFormat.extension,
      mimeType: coverFormat.mimeType,
      bytes: coverBytes,
    );
    final coverUrl =
        '${_publicOrigin(req)}/api/v1/tracks/$trackId/cover?v=${DateTime.now().millisecondsSinceEpoch}';
    final updated = await _repo.updateTrackMetadata(
      userId: userId,
      trackId: trackId,
      coverUrl: coverUrl,
    );
    return _ok(updated.track!.toJson(viewerUserId: userId));
  }

  Future<Response> _serveTrackCover(Request req, String trackId) async {
    final cover = await _storage.readCoverFile(trackId);
    if (cover == null) {
      return _error(404, 'COVER_NOT_FOUND', 'Không tìm thấy ảnh bìa.');
    }
    return Response.ok(
      cover.bytes,
      headers: {
        'content-type': cover.mimeType,
        'content-length': '${cover.bytes.length}',
        'cache-control': 'public, max-age=86400',
      },
    );
  }

  Future<Response> _getTrackLyrics(Request req, String trackId) async {
    final userId = _optionalUserId(req);
    final track = await _repo.getTrack(userId, trackId);
    final refresh = req.url.queryParameters['refresh'] == 'true';
    final queryTitle = (req.url.queryParameters['title'] ?? '').trim();
    final queryArtist = (req.url.queryParameters['artist'] ?? '').trim();
    final queryDurationMs = int.tryParse(req.url.queryParameters['durationMs'] ?? '') ?? 0;

    if (track == null && queryTitle.isEmpty) {
      return _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.');
    }

    if (!refresh) {
      final cached = await _repo.getTrackLyrics(trackId);
      if (cached.isNotEmpty) {
        return _ok({
          'trackId': trackId,
          'source': 'cached',
          'isSynced': true,
          'lines': cached.map((l) => l.toJson()).toList(),
        });
      }
    }

    final lookupTitle = queryTitle.isNotEmpty ? queryTitle : (track?.title ?? '');
    final lookupArtist = queryArtist.isNotEmpty ? queryArtist : (track?.artistName ?? '');
    final lookupDurationMs = queryDurationMs > 0 ? queryDurationMs : (track?.durationMs ?? 0);

    final resolved = await _lyrics.resolve(
      title: lookupTitle,
      artistName: lookupArtist,
      durationMs: lookupDurationMs,
      bypassCache: refresh,
    );
    if (resolved.hasLyrics) {
      try {
        await _repo.saveCachedTrackLyrics(trackId, resolved.lines);
      } catch (_) {}
    }

    return _ok({
      'trackId': trackId,
      'source': resolved.source,
      'isSynced': resolved.isSynced,
      'lines': resolved.lines.map((l) => l.toJson()).toList(),
    });
  }

  Future<Response> _updateTrackLyrics(Request req, String trackId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      final rawText = body['lyricsText'] as String? ?? '';
      final linesRaw = body['lines'] as List<dynamic>?;
      final parsed = linesRaw != null
          ? linesRaw
              .whereType<Map<String, dynamic>>()
              .map(
                (m) => LyricLine(
                  timeMs: (m['timeMs'] as num? ?? 0).toInt(),
                  line: m['line'] as String? ?? '',
                ),
              )
              .where((l) => l.line.trim().isNotEmpty)
              .toList()
          : LyricLine.parseLyricsText(rawText);
      final existing = await _repo.getTrack(userId, trackId);
      if (existing != null && existing.sourceType == 'upload') {
        final res = await _repo.updateTrackMetadata(
          userId: userId,
          trackId: trackId,
          lyrics: parsed,
        );
        return switch (res.status) {
          MutationStatus.ok => _ok({
              'trackId': trackId,
              'source': 'custom',
              'isSynced': parsed.isNotEmpty,
              'lines': parsed.map((l) => l.toJson()).toList(),
            }),
          MutationStatus.forbidden =>
            _error(403, 'FORBIDDEN', 'Bạn không có quyền sửa lời bài hát này.'),
          MutationStatus.notFound || MutationStatus.conflict =>
            _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.'),
        };
      }
      await _repo.saveCachedTrackLyrics(trackId, parsed);
      return _ok({
        'trackId': trackId,
        'source': 'custom',
        'isSynced': parsed.isNotEmpty,
        'lines': parsed.map((l) => l.toJson()).toList(),
      });
    });
  }

  Future<Response> _deleteTrackLyrics(Request req, String trackId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final existing = await _repo.getTrack(userId, trackId);
    if (existing != null && existing.sourceType == 'upload') {
      final res = await _repo.updateTrackMetadata(
        userId: userId,
        trackId: trackId,
        lyrics: const [],
      );
      return switch (res.status) {
        MutationStatus.ok => _ok({'trackId': trackId, 'deleted': true, 'lines': const []}),
        MutationStatus.forbidden =>
          _error(403, 'FORBIDDEN', 'Bạn không có quyền xóa lời bài hát này.'),
        MutationStatus.notFound || MutationStatus.conflict =>
          _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.'),
      };
    }
    await _repo.saveCachedTrackLyrics(trackId, const []);
    return _ok({'trackId': trackId, 'deleted': true, 'lines': const []});
  }

  Future<Response> _getTrackRadio(Request req, String trackId) async {
    final userId = _effectiveUserId(req);
    final limit = int.tryParse(req.url.queryParameters['limit'] ?? '15') ?? 15;
    final items = await _repo.getRadioTracks(
      userId: userId,
      seedTrackId: trackId,
      limit: limit.clamp(1, 30),
    );
    return _ok({
      'seedTrackId': trackId,
      'items': items.map((t) => t.toJson(viewerUserId: userId)).toList(),
    });
  }

  Future<Response> _reportTrack(Request req, String trackId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final track = await _repo.getTrack(userId, trackId);
    if (track == null) return _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.');
    return _withJson(req, (body) async {
      final reason = (body['reason'] as String? ?? 'Nội dung không phù hợp').trim();
      await _repo.reportTrack(
        userId: userId,
        trackId: trackId,
        reason: reason.isEmpty ? 'Nội dung không phù hợp' : reason,
      );
      return _ok({'reported': true, 'trackId': trackId});
    });
  }

  Future<Response> _recordPlayEvent(Request req, String trackId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final track = await _repo.getTrack(userId, trackId);
    if (track == null) return _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.');
    return _withJson(req, (body) async {
      final playedMs = (body['playedMs'] as num?)?.toInt() ?? 0;
      final source = body['source'] as String? ?? 'discover';
      final skipped = body['skipped'] as bool? ?? false;
      await _repo.recordPlayEvent(
        userId: userId,
        trackId: trackId,
        playedMs: playedMs,
        source: source,
        skipped: skipped,
      );
      return _ok({'recorded': true});
    });
  }

  Future<Response> _getListeningHistory(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final limit = int.tryParse(req.url.queryParameters['limit'] ?? '20') ?? 20;
    final items = await _repo.getListeningHistory(userId, limit: limit.clamp(1, 50));
    return _ok({'items': items.map((e) => e.toJson()).toList()});
  }

  Future<Response> _getArtist(Request req, String artistId) async {
    final artist = await _repo.getArtist(_effectiveUserId(req), artistId);
    if (artist == null) return _error(404, 'ARTIST_NOT_FOUND', 'Không tìm thấy nghệ sĩ.');
    return _ok(artist.toJson(includeDetails: true));
  }

  Future<Response> _followArtist(Request req, String artistId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final ok = await _repo.setArtistFollowed(userId, artistId, true);
    if (!ok) return _error(404, 'ARTIST_NOT_FOUND', 'Không tìm thấy nghệ sĩ.');
    return _ok({'artistId': artistId, 'isFollowing': true});
  }

  Future<Response> _unfollowArtist(Request req, String artistId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final ok = await _repo.setArtistFollowed(userId, artistId, false);
    if (!ok) return _error(404, 'ARTIST_NOT_FOUND', 'Không tìm thấy nghệ sĩ.');
    return _ok({'artistId': artistId, 'isFollowing': false});
  }

  Future<Response> _getAlbum(Request req, String albumId) async {
    final album = await _repo.getAlbum(_effectiveUserId(req), albumId);
    if (album == null) return _error(404, 'ALBUM_NOT_FOUND', 'Không tìm thấy album.');
    return _ok(album.toJson(includeTracks: true));
  }

  Future<Response> _getPlayerState(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final state = await _repo.getPlayerState(userId);
    return _ok(state.toJson());
  }

  Future<Response> _savePlayerState(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      final queueRaw = body['queueTrackIds'] as List<dynamic>? ?? const [];
      final snapshot = PlayerStateSnapshot(
        currentTrackId: body['currentTrackId'] as String?,
        positionMs: (body['positionMs'] as num? ?? 0).toInt().clamp(0, 36000000),
        isPlaying: body['isPlaying'] as bool? ?? false,
        queueTrackIds: queueRaw.whereType<String>().toList(),
      );
      final saved = await _repo.savePlayerState(userId, snapshot);
      return _ok(saved.toJson());
    });
  }

  Future<Response> _getLibrary(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final type = req.url.queryParameters['type'] ?? 'all';
    final sort = req.url.queryParameters['sort'] ?? 'recent';
    final overview = await _repo.getLibrary(
      userId: userId,
      filterType: type,
      sort: sort,
    );
    return _ok(overview.toJson());
  }

  Future<Response> _getLikes(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final tracks = await _repo.getLikedTracks(userId);
    return _ok({'items': tracks.map((t) => t.toJson(viewerUserId: userId)).toList()});
  }

  Future<Response> _likeTrack(Request req, String trackId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final ok = await _repo.setTrackLiked(userId, trackId, true);
    if (!ok) return _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.');
    return _ok({'trackId': trackId, 'isLiked': true});
  }

  Future<Response> _unlikeTrack(Request req, String trackId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final ok = await _repo.setTrackLiked(userId, trackId, false);
    if (!ok) return _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.');
    return _ok({'trackId': trackId, 'isLiked': false});
  }

  Future<Response> _getDownloads(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final tracks = await _repo.getDownloadedTracks(userId);
    return _ok({'items': tracks.map((t) => t.toJson(viewerUserId: userId)).toList()});
  }

  Future<Response> _authorizeDownload(Request req, String trackId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final ok = await _repo.setTrackDownloaded(userId, trackId, true);
    if (!ok) return _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.');
    final token = _bearerToken(req) ?? '';
    final suffix = token.isNotEmpty ? '?token=$token' : '';
    final origin = _publicOrigin(req);
    return _ok({
      'trackId': trackId,
      'isDownloaded': true,
      'downloadUrl': '$origin/api/v1/tracks/$trackId/download$suffix',
    });
  }

  Future<Response> _removeDownload(Request req, String trackId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final ok = await _repo.setTrackDownloaded(userId, trackId, false);
    if (!ok) return _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.');
    return _ok({'trackId': trackId, 'isDownloaded': false});
  }

  Future<Response> _createPlaylist(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      final title = (body['title'] as String? ?? '').trim();
      if (title.isEmpty) {
        return _error(400, 'INVALID_TITLE', 'Tên playlist không được để trống.');
      }
      final created = await _repo.createPlaylist(
        userId: userId,
        title: title,
        description: body['description'] as String? ?? '',
        isPublic: body['isPublic'] as bool? ?? false,
      );
      return _ok(created.toJson(includeTracks: true), statusCode: 201);
    });
  }

  Future<Response> _getPlaylist(Request req, String playlistId) async {
    final playlist = await _repo.getPlaylist(_effectiveUserId(req), playlistId);
    if (playlist == null) return _error(404, 'PLAYLIST_NOT_FOUND', 'Không tìm thấy playlist.');
    return _ok(playlist.toJson(includeTracks: true));
  }

  Future<Response> _updatePlaylist(Request req, String playlistId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      final result = await _repo.updatePlaylist(
        userId: userId,
        playlistId: playlistId,
        title: body['title'] as String?,
        description: body['description'] as String?,
        isPublic: body['isPublic'] as bool?,
      );
      return _mapPlaylistMutation(result);
    });
  }

  Future<Response> _addPlaylistTrack(Request req, String playlistId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      final trackId = body['trackId'] as String? ?? '';
      final result = await _repo.addTrackToPlaylist(
        userId: userId,
        playlistId: playlistId,
        trackId: trackId,
      );
      return _mapPlaylistMutation(result);
    });
  }

  Future<Response> _removePlaylistTrack(
    Request req,
    String playlistId,
    String trackId,
  ) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final result = await _repo.removeTrackFromPlaylist(
      userId: userId,
      playlistId: playlistId,
      trackId: trackId,
    );
    return _mapPlaylistMutation(result);
  }

  Future<Response> _reorderPlaylistTracks(
    Request req,
    String playlistId,
  ) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      final raw = body['trackIds'];
      if (raw is! List) {
        return _error(400, 'INVALID_TRACK_IDS', 'Cần truyền danh sách trackIds hợp lệ.');
      }
      final trackIds = raw.whereType<String>().map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
      final result = await _repo.reorderPlaylistTracks(
        userId: userId,
        playlistId: playlistId,
        trackIds: trackIds,
      );
      return _mapPlaylistMutation(result);
    });
  }

  Future<Response> _downloadPlaylist(Request req, String playlistId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final result = await _repo.downloadPlaylist(
      userId: userId,
      playlistId: playlistId,
    );
    return _mapPlaylistMutation(result);
  }

  Future<Response> _deletePlaylist(Request req, String playlistId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final status = await _repo.deletePlaylist(userId, playlistId);
    return switch (status) {
      MutationStatus.ok => _ok({'deleted': true}),
      MutationStatus.forbidden =>
        _error(403, 'FORBIDDEN', 'Bạn không có quyền xóa playlist này.'),
      MutationStatus.notFound || MutationStatus.conflict =>
        _error(404, 'PLAYLIST_NOT_FOUND', 'Không tìm thấy playlist.'),
    };
  }

  Response _mapPlaylistMutation(PlaylistMutationResult result) {
    return switch (result.status) {
      MutationStatus.ok => _ok(result.playlist!.toJson(includeTracks: true)),
      MutationStatus.forbidden =>
        _error(403, 'FORBIDDEN', 'Bạn không có quyền chỉnh sửa playlist này.'),
      MutationStatus.notFound || MutationStatus.conflict =>
        _error(404, 'NOT_FOUND', 'Không tìm thấy playlist hoặc bài hát.'),
    };
  }

  Future<Response> _getUserInsights(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final daysRaw = int.tryParse(req.url.queryParameters['days'] ?? '30') ?? 30;
    final days = daysRaw <= 0 ? 0 : daysRaw.clamp(1, 365);
    final insights = await _repo.getUserListeningInsights(userId, days: days);
    return _ok(insights.toJson(viewerUserId: userId));
  }

  Future<Response> _getPublicUserProfile(Request req, String targetUserId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final view = await _repo.getPublicUserProfile(userId, targetUserId);
    if (view == null) {
      return _error(404, 'USER_NOT_FOUND', 'Không tìm thấy người dùng.');
    }
    return _ok(view.toJson(viewerUserId: userId));
  }

  FutureOr<Response> _connectRoomWebSocket(Request req, String roomId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu token hợp lệ để kết nối WebSocket.');
    final res = await _repo.getListeningRoom(userId: userId, roomId: roomId);
    if (res.status != MutationStatus.ok || res.room == null) {
      return _mapRoomMutation(res, viewerUserId: userId);
    }
    return _roomHub.handleConnection(
      req,
      roomId: roomId,
      userId: userId,
      initialRoomJson: res.room!.toJson(viewerUserId: userId),
    );
  }

  Future<Response> _listRooms(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final rooms = await _repo.listListeningRooms(userId);
    return _ok({
      'items': rooms.map((r) => r.toJson(viewerUserId: userId)).toList(),
    });
  }

  Future<Response> _createRoom(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      final name = (body['name'] as String? ?? '').trim();
      final room = await _repo.createListeningRoom(
        userId: userId,
        name: name.isEmpty ? 'Phòng nghe Dream' : name,
      );
      return _ok(room.toJson(viewerUserId: userId), statusCode: 201);
    });
  }

  Future<Response> _joinRoom(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      final roomId = body['roomId'] as String?;
      final code = body['code'] as String?;
      if ((roomId == null || roomId.trim().isEmpty) &&
          (code == null || code.trim().isEmpty)) {
        return _error(400, 'INVALID_JOIN', 'Cần nhập mã phòng hoặc roomId.');
      }
      final result = await _repo.joinListeningRoom(
        userId: userId,
        roomId: roomId,
        code: code,
      );
      if (result.status == MutationStatus.ok && result.room != null) {
        _roomHub.broadcastRoomEvent(
          roomId: result.room!.id,
          type: 'room.member_joined',
          roomJson: result.room!.toJson(),
        );
      }
      return _mapRoomMutation(result, viewerUserId: userId);
    });
  }

  Future<Response> _getRoom(Request req, String roomId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final result = await _repo.getListeningRoom(userId: userId, roomId: roomId);
    return _mapRoomMutation(result, viewerUserId: userId);
  }

  Future<Response> _updateRoom(Request req, String roomId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      final result = await _repo.updateListeningRoom(
        userId: userId,
        roomId: roomId,
        name: body['name'] as String?,
        allowMemberControl: body['allowMemberControl'] as bool?,
        newHostUserId: body['newHostUserId'] as String?,
      );
      if (result.status == MutationStatus.ok && result.room != null) {
        _roomHub.broadcastRoomEvent(
          roomId: roomId,
          type: 'room.updated',
          roomJson: result.room!.toJson(),
        );
      }
      return _mapRoomMutation(result, viewerUserId: userId);
    });
  }

  Future<Response> _deleteRoom(Request req, String roomId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final result = await _repo.deleteListeningRoom(userId: userId, roomId: roomId);
    if (result.status == MutationStatus.ok) {
      _roomHub.closeRoom(roomId);
      return _ok({'deleted': true, 'roomId': roomId});
    }
    return _mapRoomMutation(result, viewerUserId: userId);
  }

  Future<Response> _leaveRoom(Request req, String roomId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final result = await _repo.leaveListeningRoom(userId: userId, roomId: roomId);
    if (result.status == MutationStatus.ok) {
      if (result.room != null && result.room!.isActive) {
        _roomHub.broadcastRoomEvent(
          roomId: roomId,
          type: 'room.member_left',
          roomJson: result.room!.toJson(),
        );
      } else {
        _roomHub.closeRoom(roomId, reason: 'Phòng không còn thành viên nên đã tự đóng.');
      }
      return _ok({'left': true, 'roomId': roomId});
    }
    return _mapRoomMutation(result, viewerUserId: userId);
  }

  Future<Response> _enqueueRoomTrack(Request req, String roomId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      final trackId = (body['trackId'] as String? ?? '').trim();
      if (trackId.isEmpty) {
        return _error(400, 'MISSING_TRACK_ID', 'Cần truyền trackId.');
      }
      final result = await _repo.enqueueTrackInRoom(
        userId: userId,
        roomId: roomId,
        trackId: trackId,
      );
      if (result.status == MutationStatus.ok && result.room != null) {
        _roomHub.broadcastRoomEvent(
          roomId: roomId,
          type: 'room.queue_updated',
          roomJson: result.room!.toJson(),
        );
      }
      return _mapRoomMutation(result, viewerUserId: userId);
    });
  }

  Future<Response> _updateRoomPlayback(Request req, String roomId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      final result = await _repo.updateRoomPlayback(
        userId: userId,
        roomId: roomId,
        trackId: body['trackId'] as String?,
        isPlaying: body['isPlaying'] as bool?,
        positionMs: (body['positionMs'] as num?)?.toInt(),
      );
      if (result.status == MutationStatus.ok && result.room != null) {
        _roomHub.broadcastRoomEvent(
          roomId: roomId,
          type: 'room.playback_updated',
          roomJson: result.room!.toJson(),
        );
      }
      return _mapRoomMutation(result, viewerUserId: userId);
    });
  }

  Future<Response> _sendRoomMessage(Request req, String roomId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      final msg = (body['message'] as String? ?? '').trim();
      if (msg.isEmpty) {
        return _error(400, 'EMPTY_MESSAGE', 'Nội dung tin nhắn không được trống.');
      }
      final result = await _repo.sendRoomMessage(
        userId: userId,
        roomId: roomId,
        message: msg,
      );
      if (result.status == MutationStatus.ok && result.room != null) {
        _roomHub.broadcastRoomEvent(
          roomId: roomId,
          type: 'room.message_created',
          roomJson: result.room!.toJson(),
        );
      }
      return _mapRoomMutation(result, viewerUserId: userId);
    });
  }

  Response _mapRoomMutation(
    RoomMutationResult result, {
    required String viewerUserId,
  }) {
    return switch (result.status) {
      MutationStatus.ok => _ok(result.room!.toJson(viewerUserId: viewerUserId)),
      MutationStatus.forbidden => _error(
          403,
          result.errorCode ?? 'FORBIDDEN',
          result.errorMessage ?? 'Bạn không có quyền thao tác trong phòng này.',
        ),
      MutationStatus.notFound || MutationStatus.conflict => _error(
          404,
          result.errorCode ?? 'ROOM_NOT_FOUND',
          result.errorMessage ?? 'Không tìm thấy phòng nghe hoặc bài hát.',
        ),
    };
  }

  Future<Response> _getAudiusCatalog(Request req) async {
    final query = (req.url.queryParameters['q'] ?? '').trim();
    final genre = (req.url.queryParameters['genre'] ?? 'all').trim();
    final limit = int.tryParse(req.url.queryParameters['limit'] ?? '15') ?? 15;
    final items = await _syncAndMergeAudius(
      query: query,
      genre: genre,
      limit: limit,
    );
    return _ok({
      'configured': true,
      'provider': 'audius',
      'items': items.map((t) => t.toJson()).toList(),
    });
  }

  Future<Response> _getChartsCatalog(Request req) async {
    final query = (req.url.queryParameters['q'] ?? '').trim();
    final genre = (req.url.queryParameters['genre'] ?? 'v-pop').trim();
    final limit = int.tryParse(req.url.queryParameters['limit'] ?? '15') ?? 15;
    final items = await _syncAndMergeCharts(
      query: query,
      genre: genre,
      limit: limit,
    );
    return _ok({
      'configured': true,
      'provider': 'deezer_itunes',
      'items': items.map((t) => t.toJson()).toList(),
    });
  }

  Future<Response> _getSpotifyCatalog(Request req) async {
    final query = (req.url.queryParameters['q'] ?? '').trim();
    final genre = (req.url.queryParameters['genre'] ?? 'all').trim();
    final market = req.url.queryParameters['market'];
    final limit = int.tryParse(req.url.queryParameters['limit'] ?? '10') ?? 10;

    final items = await _syncAndMergeSpotify(
      query: query,
      genre: genre,
      market: market,
      limit: limit,
    );
    return _ok({
      'configured': _spotify.isConfigured || items.isNotEmpty,
      'provider': 'spotify',
      'market': (market != null && market.trim().length == 2)
          ? market.trim().toUpperCase()
          : _spotify.defaultMarket,
      'items': items.map((t) => t.toJson()).toList(),
    });
  }

  Future<Response> _getGlobalCatalog(Request req) async {
    final query = req.url.queryParameters['q'] ?? '';
    final tag = req.url.queryParameters['tag'] ?? 'all';
    final overrideId = req.url.queryParameters['clientId'];
    final effectiveConfigured =
        (overrideId != null && overrideId.trim().isNotEmpty) || _jamendo.isConfigured;
    if (!effectiveConfigured) {
      return _ok({
        'configured': false,
        'provider': 'jamendo',
        'items': const <Map<String, dynamic>>[],
        'message':
            'Chưa cấu hình Jamendo Client ID. Tạo miễn phí tại developer.jamendo.com rồi nhập vào bên dưới.',
      });
    }
    try {
      final res = await _jamendo.fetchTracks(
        query: query,
        tag: tag,
        overrideClientId: overrideId,
      );
      if (res.errorMessage != null) {
        return _error(400, 'JAMENDO_ERROR', res.errorMessage!);
      }
      return _ok({
        'configured': true,
        'provider': 'jamendo',
        'items': res.tracks.map((t) => t.toJson()).toList(),
      });
    } catch (e) {
      return _error(502, 'JAMENDO_UNREACHABLE', 'Không thể kết nối Jamendo API: $e');
    }
  }

  Future<Response> _configureGlobalCatalog(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      final newId = (body['clientId'] as String? ?? '').trim();
      if (newId.isEmpty) {
        _jamendo.setClientId('');
        return _ok({'configured': false, 'provider': 'jamendo', 'items': const []});
      }
      final previous = _jamendo.clientId;
      try {
        final testRes = await _jamendo.fetchTracks(
          limit: 12,
          overrideClientId: newId,
        );
        if (testRes.errorMessage != null) {
          _jamendo.setClientId(previous);
          return _error(400, 'INVALID_JAMENDO_CLIENT_ID', testRes.errorMessage!);
        }
        _jamendo.setClientId(newId);
        return _ok({
          'configured': true,
          'provider': 'jamendo',
          'items': testRes.tracks.map((t) => t.toJson()).toList(),
        });
      } catch (e) {
        _jamendo.setClientId(previous);
        return _error(502, 'JAMENDO_UNREACHABLE', 'Không kết nối được Jamendo: $e');
      }
    });
  }

  // --- Multi-device Wallpaper Sync (Full CRUD + Range Media Streaming) ---

  Future<Response> _getUserWallpapers(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final payload = await _repo.getUserWallpapers(userId);
    return _ok(payload.toJson(origin: _publicOrigin(req)));
  }

  Future<Response> _uploadUserWallpaper(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');

    final rawContentType = req.headers['content-type'];
    if (rawContentType == null) {
      return _error(400, 'INVALID_CONTENT_TYPE', 'Yêu cầu multipart/form-data.');
    }
    final mediaType = MediaType.parse(rawContentType);
    final boundary = mediaType.parameters['boundary'];
    if (mediaType.mimeType != 'multipart/form-data' ||
        boundary == null ||
        boundary.isEmpty) {
      return _error(400, 'INVALID_CONTENT_TYPE', 'Yêu cầu multipart/form-data.');
    }

    String? customName;
    String? savedPath;
    String? savedMime;
    String? savedMediaType;
    int savedSize = 0;
    String originalFilename = '';

    final wallpaperId =
        'wp_${DateTime.now().millisecondsSinceEpoch}_${++_trackSeq}';

    try {
      final parts = MimeMultipartTransformer(boundary).bind(req.read());
      await for (final part in parts) {
        final disposition = part.headers['content-disposition'] ?? '';
        final nameMatch = RegExp(r'name="([^"]+)"').firstMatch(disposition);
        final fieldName = nameMatch?.group(1) ?? '';
        final filenameMatch = RegExp(r'filename="([^"]*)"').firstMatch(disposition);

        if (filenameMatch != null && savedPath == null) {
          originalFilename = filenameMatch.group(1) ?? 'wallpaper.jpg';
          final detected = LocalAudioFileStorage.detectWallpaperFormat(
            filename: originalFilename,
            headerMimeType: part.headers['content-type'],
          );
          if (detected == null) {
            await part.drain<void>();
            return _error(
              415,
              'UNSUPPORTED_WALLPAPER_FORMAT',
              'Chỉ hỗ trợ ảnh (.jpg, .png, .webp) và video (.mp4, .webm).',
            );
          }
          final maxBytes = detected.mediaType == 'video'
              ? LocalAudioFileStorage.maxWallpaperVideoBytes
              : LocalAudioFileStorage.maxWallpaperImageBytes;
          final saved = await _storage.saveWallpaperStream(
            userId: userId,
            wallpaperId: wallpaperId,
            extension: detected.extension,
            mimeType: detected.mimeType,
            stream: part,
            maxBytes: maxBytes,
          );
          savedPath = saved.relativePath;
          savedMime = saved.mimeType;
          savedMediaType = detected.mediaType;
          savedSize = saved.sizeBytes;
        } else if (fieldName == 'name') {
          customName = (await utf8.decoder.bind(part).join()).trim();
        } else {
          await part.drain<void>();
        }
      }
    } on AudioFileTooLargeException catch (e) {
      final mb = (e.maxBytes / (1024 * 1024)).round();
      return _error(413, 'WALLPAPER_TOO_LARGE', 'File nền vượt quá $mb MB.');
    }

    if (savedPath == null || savedMime == null || savedMediaType == null || savedSize <= 0) {
      return _error(400, 'MISSING_FILE', 'Không tìm thấy file ảnh/video tải lên.');
    }

    final cleanFallback = originalFilename
        .replaceAll(RegExp(r'\.[^.]+$'), '')
        .trim();
    final finalName = (customName != null && customName.isNotEmpty)
        ? customName
        : (cleanFallback.isNotEmpty ? cleanFallback : 'Hình nền của tôi');

    final created = await _repo.createUserWallpaper(
      wallpaperId: wallpaperId,
      userId: userId,
      name: finalName,
      mediaType: savedMediaType,
      mimeType: savedMime,
      filePath: savedPath,
      fileSizeBytes: savedSize,
    );
    final payload = await _repo.getUserWallpapers(userId);
    final origin = _publicOrigin(req);
    return _ok(
      {
        'item': created.toJson(origin: origin),
        'settings': payload.settings.toJson(),
        'items': payload.items.map((w) => w.toJson(origin: origin)).toList(),
      },
      statusCode: 201,
    );
  }

  Future<Response> _updateWallpaperSettings(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      final tone = body['tone'] as String?;
      final fitMode = body['fitMode'] as String?;
      final updated = await _repo.updateUserWallpaperSettings(
        userId: userId,
        activeWallpaperId: body['activeWallpaperId'] as String?,
        tone: (tone == 'obsidian' || tone == 'warm' || tone == 'violet')
            ? tone
            : null,
        fitMode: (fitMode == 'cover' || fitMode == 'contain' || fitMode == 'fill')
            ? fitMode
            : null,
        motionEnabled: body['motionEnabled'] is bool
            ? body['motionEnabled'] as bool
            : null,
        dimOpacity: (body['dimOpacity'] as num?)?.toDouble(),
        blurSigma: (body['blurSigma'] as num?)?.toDouble(),
        glassOpacity: (body['glassOpacity'] as num?)?.toDouble(),
      );
      return _ok({'settings': updated.toJson()});
    });
  }

  Future<Response> _renameUserWallpaper(Request req, String wallpaperId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    return _withJson(req, (body) async {
      final name = (body['name'] as String? ?? '').trim();
      if (name.isEmpty) {
        return _error(400, 'INVALID_NAME', 'Tên hình nền không được để trống.');
      }
      final updated = await _repo.renameUserWallpaper(
        userId: userId,
        wallpaperId: wallpaperId,
        name: name,
      );
      if (updated == null) {
        return _error(404, 'WALLPAPER_NOT_FOUND', 'Không tìm thấy hình nền.');
      }
      return _ok({'item': updated.toJson(origin: _publicOrigin(req))});
    });
  }

  Future<Response> _deleteUserWallpaper(Request req, String wallpaperId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final removed = await _repo.deleteUserWallpaper(
      userId: userId,
      wallpaperId: wallpaperId,
    );
    if (removed == null) {
      return _error(404, 'WALLPAPER_NOT_FOUND', 'Không tìm thấy hình nền.');
    }
    await _storage.deleteFile(removed.filePath);
    final payload = await _repo.getUserWallpapers(userId);
    return _ok(payload.toJson(origin: _publicOrigin(req)));
  }

  Future<Response> _clearUserWallpapers(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final removed = await _repo.clearUserWallpapers(userId);
    for (final item in removed) {
      await _storage.deleteFile(item.filePath);
    }
    final payload = await _repo.getUserWallpapers(userId);
    return _ok(payload.toJson(origin: _publicOrigin(req)));
  }

  Future<Response> _serveWallpaperMedia(Request req, String wallpaperId) async {
    final item = await _repo.getWallpaperById(wallpaperId);
    if (item == null) {
      return _error(404, 'WALLPAPER_NOT_FOUND', 'Không tìm thấy hình nền.');
    }
    final totalLength = await _storage.getFileLength(item.filePath);
    if (totalLength == null || totalLength <= 0) {
      return _error(404, 'WALLPAPER_FILE_MISSING', 'File hình nền không tồn tại.');
    }

    const maxChunkBytes = 2 * 1024 * 1024;
    final rangeHeader = req.headers['range'];
    if (rangeHeader != null && rangeHeader.startsWith('bytes=')) {
      final rangeSpec = rangeHeader.substring(6).split('-');
      final start = int.tryParse(rangeSpec[0]) ?? 0;
      final clampedStart = start.clamp(0, totalLength - 1);
      final hasExplicitEnd =
          rangeSpec.length > 1 && rangeSpec[1].trim().isNotEmpty;
      final requestedEnd = hasExplicitEnd
          ? (int.tryParse(rangeSpec[1].trim()) ?? totalLength - 1)
          : (clampedStart + maxChunkBytes - 1);
      final clampedEnd = requestedEnd.clamp(clampedStart, totalLength - 1);
      final contentLength = clampedEnd - clampedStart + 1;
      final byteStream =
          _storage.openReadRange(item.filePath, clampedStart, clampedEnd);

      return Response(
        206,
        body: byteStream,
        headers: {
          'content-type': item.mimeType,
          'accept-ranges': 'bytes',
          'content-range': 'bytes $clampedStart-$clampedEnd/$totalLength',
          'content-length': '$contentLength',
          'cache-control': 'public, max-age=604800, no-transform',
        },
      );
    }

    final byteStream = _storage.openReadRange(item.filePath, 0, totalLength - 1);
    return Response.ok(
      byteStream,
      headers: {
        'content-type': item.mimeType,
        'accept-ranges': 'bytes',
        'content-length': '$totalLength',
        'cache-control': 'public, max-age=604800, no-transform',
      },
    );
  }

  Response _ok(dynamic data, {int statusCode = 200}) {
    return Response(
      statusCode,
      body: jsonEncode({'success': true, 'data': data, 'error': null}),
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }

  Response _error(int statusCode, String code, String message) {
    return Response(
      statusCode,
      body: jsonEncode({
        'success': false,
        'data': null,
        'error': {'code': code, 'message': message},
      }),
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }
}
