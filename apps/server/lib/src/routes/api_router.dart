import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:http_parser/http_parser.dart';
import 'package:mime/mime.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../auth/jwt_service.dart';
import '../billing/dream_plans.dart';
import '../models/music_models.dart';
import '../repositories/music_repository.dart';
import '../services/jamendo_catalog_service.dart';
import '../storage/audio_file_storage.dart';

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
    String? publicBaseUrl,
  })  : _repo = repository,
        _jwt = jwtService,
        _storage = audioStorage,
        _jamendo = jamendoService ?? JamendoCatalogService(),
        _publicBaseUrl = (publicBaseUrl ?? '').trim().replaceAll(RegExp(r'/+$'), '');

  final MusicRepository _repo;
  final JwtService _jwt;
  final AudioFileStorage _storage;
  final JamendoCatalogService _jamendo;
  final String _publicBaseUrl;
  int _trackSeq = 100;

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

    // --- Auth & Sessions ---
    r.post('/api/v1/auth/register', _register);
    r.post('/api/v1/auth/login', _login);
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
    r.get('/api/v1/users/<targetUserId>/profile', _getPublicUserProfile);

    // --- Subscriptions (Dream.plus & QR Payment) ---
    r.get('/api/v1/subscriptions/plans', _getSubscriptionPlans);
    r.post('/api/v1/subscriptions/checkout', _upgradePlus);
    r.post('/api/v1/subscriptions/cancel', _cancelSubscription);
    r.post('/api/v1/subscriptions/qr-orders', _createQrOrder);
    r.get('/api/v1/subscriptions/qr-orders/<orderId>', _getQrOrder);
    r.post('/api/v1/subscriptions/qr-orders/<orderId>/confirm', _confirmQrOrder);
    r.post('/api/v1/subscriptions/qr-orders/<orderId>/cancel', _cancelQrOrder);

    // --- Discover & Notifications ---
    r.get('/api/v1/discover', _getDiscover);
    r.get('/api/v1/discover/moods', _getDiscoverMoods);
    r.get('/api/v1/discover/for-you', _getForYou);
    r.get('/api/v1/catalog/global', _getGlobalCatalog);
    r.post('/api/v1/catalog/global/config', _configureGlobalCatalog);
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
    r.post('/api/v1/playlists/<playlistId>/download', _downloadPlaylist);
    r.delete('/api/v1/playlists/<playlistId>/tracks/<trackId>', _removePlaylistTrack);
    r.delete('/api/v1/playlists/<playlistId>', _deletePlaylist);

    // --- Listen Together Groups (Listening Rooms) ---
    r.get('/api/v1/rooms', _listRooms);
    r.post('/api/v1/rooms', _createRoom);
    r.post('/api/v1/rooms/join', _joinRoom);
    r.get('/api/v1/rooms/<roomId>', _getRoom);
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

        final user = await _repo.createUser(
          email: email,
          displayName: displayName,
          handle: handle,
          passwordHash: JwtService.hashPassword(password),
        );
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

        final accessToken = _jwt.signUserToken(
          userId: authRecord.user.id,
          email: authRecord.user.email,
        );
        final refreshToken = _jwt.signRefreshToken(
          userId: authRecord.user.id,
          email: authRecord.user.email,
        );
        await _repo.createUserSession(
          userId: authRecord.user.id,
          refreshTokenHash: _hashToken(refreshToken),
          deviceLabel: deviceLabel,
          expiresAt: DateTime.now().toUtc().add(const Duration(days: 30)),
        );
        return _ok({
          'accessToken': accessToken,
          'refreshToken': refreshToken,
          'user': authRecord.user.toJson(),
        });
      });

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
      final ok = await _repo.updateUserPassword(
        userId: userId,
        currentPasswordHash: JwtService.hashPassword(currentPassword),
        newPasswordHash: JwtService.hashPassword(newPassword),
      );
      if (!ok) {
        return _error(400, 'WRONG_PASSWORD', 'Mật khẩu hiện tại không đúng.');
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
      final method = body['paymentMethod'] as String? ?? 'vietqr';
      final order = await _repo.createQrPaymentOrder(
        userId: userId,
        planCode: planCode,
        paymentMethod: method,
      );
      if (order == null) {
        return _error(400, 'INVALID_PLAN', 'Gói Dream.plus không hợp lệ.');
      }
      return _ok(order.toJson(), statusCode: 201);
    });
  }

  Future<Response> _getQrOrder(Request req, String orderId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final order = await _repo.getPaymentOrder(userId, orderId);
    if (order == null) {
      return _error(404, 'ORDER_NOT_FOUND', 'Không tìm thấy đơn thanh toán.');
    }
    return _ok(order.toJson());
  }

  Future<Response> _confirmQrOrder(Request req, String orderId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final result = await _repo.confirmPaymentOrder(userId, orderId);
    return switch (result.status) {
      MutationStatus.ok => _ok({
          'order': result.order!.toJson(),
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
      MutationStatus.ok => _ok(result.order!.toJson()),
      MutationStatus.conflict => _error(
          409,
          'ORDER_ALREADY_FINALIZED',
          'Không thể hủy đơn ở trạng thái ${result.order?.status}.',
        ),
      MutationStatus.notFound || MutationStatus.forbidden =>
        _error(404, 'ORDER_NOT_FOUND', 'Không tìm thấy đơn thanh toán.'),
    };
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

  Future<Response> _search(Request req) async {
    final q = req.url.queryParameters['q'] ?? '';
    final type = req.url.queryParameters['type'] ?? 'all';
    final results = await _repo.search(
      userId: _effectiveUserId(req),
      query: q,
      type: type,
    );
    return _ok(results);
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
        return _ok({
          'transcript': transcript,
          ...results,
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
    final maxBytes = profile.planTier == 'plus'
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

    final rawName = (originalFilename ?? 'Bai hat moi').replaceAll(RegExp(r'\.[^.]+$'), '');
    final title = (fields['title'] ?? '').trim().isNotEmpty
        ? fields['title']!.trim()
        : rawName;
    final artistName = (fields['artistName'] ?? '').trim().isNotEmpty
        ? fields['artistName']!.trim()
        : profile.displayName;
    final albumTitle = (fields['albumTitle'] ?? '').trim().isNotEmpty
        ? fields['albumTitle']!.trim()
        : 'Tải lên cá nhân';
    final genreSlug = (fields['genreSlug'] ?? '').trim().isNotEmpty
        ? fields['genreSlug']!.trim()
        : 'indie-viet';
    final visibilityRaw = (fields['visibility'] ?? 'public').trim().toLowerCase();
    final visibility = (visibilityRaw == 'private') ? 'private' : 'public';
    final durationMs = int.tryParse(fields['durationMs'] ?? '') ?? 180000;
    final moodRaw = (fields['moodTags'] ?? 'for_you').trim();
    final moodTags = moodRaw
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final lyricsRaw = fields['lyrics'] ?? '';
    final parsedLyrics = lyricsRaw.trim().isNotEmpty
        ? LyricLine.parseLyricsText(lyricsRaw)
        : const <LyricLine>[];

    final saved = savedFile;
    final trackId = pendingTrackId;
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
    final isPlus = profile?.planTier == 'plus';
    final grantedQuality = (requestedQuality == 'lossless' && !isPlus)
        ? 'high'
        : (requestedQuality == 'auto' ? (isPlus ? 'lossless' : 'high') : requestedQuality);

    final streamToken = _bearerToken(req) ??
        (profile != null ? _jwt.signUserToken(userId: profile.id, email: profile.email) : '');
    final tokenSuffix = streamToken.isNotEmpty ? '?token=$streamToken' : '';

    final origin = _publicOrigin(req);
    return _ok({
      'trackId': track.id,
      'grantedQuality': grantedQuality,
      'format': track.mimeType,
      'streamUrl': '$origin/api/v1/tracks/${track.id}/audio$tokenSuffix',
      'downloadUrl': '$origin/api/v1/tracks/${track.id}/download$tokenSuffix',
      'bitratesKbps': isPlus ? [160, 320, 1411] : [96, 160, 256],
      'expiresAt': DateTime.now().toUtc().add(const Duration(hours: 2)).toIso8601String(),
    });
  }

  Future<Response> _streamTrackAudio(Request req, String trackId) async {
    final userId = _optionalUserId(req);
    final track = await _repo.getTrack(userId, trackId);
    if (track == null) return _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.');

    final totalLength = await _storage.getFileLength(track.filePath);
    if (totalLength == null || totalLength <= 0) {
      return _error(404, 'AUDIO_FILE_MISSING', 'File âm thanh không tồn tại trên hệ thống.');
    }

    if (req.method == 'HEAD') {
      return Response.ok(
        null,
        headers: {
          'content-type': track.mimeType,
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
      final byteStream = _storage.openReadRange(track.filePath, clampedStart, clampedEnd);

      return Response(
        206,
        body: byteStream,
        headers: {
          'content-type': track.mimeType,
          'accept-ranges': 'bytes',
          'content-range': 'bytes $clampedStart-$clampedEnd/$totalLength',
          'content-length': '$contentLength',
          'cache-control': 'no-transform',
        },
      );
    }

    final byteStream = _storage.openReadRange(track.filePath, 0, totalLength - 1);
    return Response.ok(
      byteStream,
      headers: {
        'content-type': track.mimeType,
        'accept-ranges': 'bytes',
        'content-length': '$totalLength',
        'cache-control': 'no-transform',
      },
    );
  }

  Future<Response> _downloadTrackFile(Request req, String trackId) async {
    final userId = _optionalUserId(req);
    final track = await _repo.getTrack(userId, trackId);
    if (track == null) return _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.');

    final totalLength = await _storage.getFileLength(track.filePath);
    if (totalLength == null || totalLength <= 0) {
      return _error(404, 'AUDIO_FILE_MISSING', 'File âm thanh không tồn tại trên hệ thống.');
    }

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
    final track = await _repo.getTrack(_optionalUserId(req), trackId);
    if (track == null) return _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.');
    final lyrics = await _repo.getTrackLyrics(trackId);
    return _ok({'trackId': trackId, 'lines': lyrics.map((l) => l.toJson()).toList()});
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
      final res = await _repo.updateTrackMetadata(
        userId: userId,
        trackId: trackId,
        lyrics: parsed,
      );
      return switch (res.status) {
        MutationStatus.ok => _ok({
            'trackId': trackId,
            'lines': parsed.map((l) => l.toJson()).toList(),
          }),
        MutationStatus.forbidden =>
          _error(403, 'FORBIDDEN', 'Bạn không có quyền sửa lời bài hát này.'),
        MutationStatus.notFound || MutationStatus.conflict =>
          _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.'),
      };
    });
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

  Future<Response> _getPublicUserProfile(Request req, String targetUserId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final view = await _repo.getPublicUserProfile(userId, targetUserId);
    if (view == null) {
      return _error(404, 'USER_NOT_FOUND', 'Không tìm thấy người dùng.');
    }
    return _ok(view.toJson(viewerUserId: userId));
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
      return _mapRoomMutation(result, viewerUserId: userId);
    });
  }

  Future<Response> _getRoom(Request req, String roomId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final result = await _repo.getListeningRoom(userId: userId, roomId: roomId);
    return _mapRoomMutation(result, viewerUserId: userId);
  }

  Future<Response> _leaveRoom(Request req, String roomId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final result = await _repo.leaveListeningRoom(userId: userId, roomId: roomId);
    if (result.status == MutationStatus.ok) {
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
