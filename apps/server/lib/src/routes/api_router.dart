import 'dart:convert';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../audio/wav_generator.dart';
import '../auth/jwt_service.dart';
import '../billing/dream_plans.dart';
import '../models/music_models.dart';
import '../repositories/music_repository.dart';

class _InvalidJsonException implements Exception {
  const _InvalidJsonException();
}

/// Builds all RESTful v1 routes for the Dream Music HTTP API.
class ApiRouter {
  ApiRouter({
    required MusicRepository repository,
    required JwtService jwtService,
  })  : _repo = repository,
        _jwt = jwtService;

  final MusicRepository _repo;
  final JwtService _jwt;

  Router get router {
    final r = Router();

    r.get('/health', (Request req) {
      return _ok({'status': 'ok', 'service': 'dream-music-server'});
    });

    // --- Auth ---
    r.post('/api/v1/auth/register', _register);
    r.post('/api/v1/auth/login', _login);
    r.post('/api/v1/auth/refresh', _refresh);
    r.post('/api/v1/auth/logout', _logout);

    // --- User, Account & Settings ---
    r.get('/api/v1/users/me', _getMe);
    r.patch('/api/v1/users/me', _updateMe);
    r.patch('/api/v1/users/me/password', _changePassword);
    r.get('/api/v1/users/me/settings', _getSettings);
    r.patch('/api/v1/users/me/settings', _updateSettings);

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

    // --- Catalog, Streaming, History & Player Sync ---
    r.get('/api/v1/tracks/<trackId>', _getTrack);
    r.get('/api/v1/tracks/<trackId>/stream', _getTrackStream);
    r.get('/api/v1/tracks/<trackId>/audio', _streamTrackAudio);
    r.get('/api/v1/tracks/<trackId>/lyrics', _getTrackLyrics);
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

    return r;
  }

  String? _bearerToken(Request req) {
    final auth = req.headers['authorization'];
    if (auth == null || !auth.startsWith('Bearer ')) return null;
    return auth.substring(7).trim();
  }

  String? _optionalUserId(Request req) {
    final token = _bearerToken(req);
    if (token == null || token.isEmpty) return null;
    return _jwt.verifyAndExtractUserId(token);
  }

  String _effectiveUserId(Request req) => _optionalUserId(req) ?? 'usr_minhanh';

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

  Future<Response> _withJson(Request req, Future<Response> Function(Map<String, dynamic> body) fn) async {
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
        if (claims == null) {
          return _error(401, 'INVALID_REFRESH_TOKEN', 'Refresh token không hợp lệ hoặc đã hết hạn.');
        }
        final profile = await _repo.getUserProfile(claims.userId);
        if (profile == null) {
          return _error(404, 'USER_NOT_FOUND', 'Không tìm thấy người dùng.');
        }
        _jwt.revokeToken(refreshToken);
        final newAccess = _jwt.signUserToken(userId: profile.id, email: profile.email);
        final newRefresh = _jwt.signRefreshToken(userId: profile.id, email: profile.email);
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
        }
        return _ok({'loggedOut': true});
      });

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
    final payload = await _repo.getDiscover(
      userId: _effectiveUserId(req),
      moodSlug: mood,
    );
    return _ok(payload.toJson());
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
    final items = await _repo.getNotifications(_effectiveUserId(req));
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
          'offsetMs': 42300,
          'track': track.toJson(),
        });
      });

  Future<Response> _getTrack(Request req, String trackId) async {
    final track = await _repo.getTrack(_effectiveUserId(req), trackId);
    if (track == null) return _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.');
    return _ok(track.toJson());
  }

  Future<Response> _getTrackStream(Request req, String trackId) async {
    final userId = _effectiveUserId(req);
    final track = await _repo.getTrack(userId, trackId);
    if (track == null) return _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.');

    final profile = await _repo.getUserProfile(userId);
    final requestedQuality = req.url.queryParameters['quality'] ?? 'auto';
    final isPlus = profile?.planTier == 'plus';
    final grantedQuality = (requestedQuality == 'lossless' && !isPlus)
        ? 'high'
        : (requestedQuality == 'auto' ? (isPlus ? 'lossless' : 'high') : requestedQuality);

    final origin = req.requestedUri.origin;
    return _ok({
      'trackId': track.id,
      'grantedQuality': grantedQuality,
      'format': 'wav_http_range',
      'streamUrl': '$origin/api/v1/tracks/${track.id}/audio',
      'bitratesKbps': isPlus ? [160, 320, 1411] : [96, 160, 256],
      'expiresAt': DateTime.now().toUtc().add(const Duration(hours: 2)).toIso8601String(),
    });
  }

  Future<Response> _streamTrackAudio(Request req, String trackId) async {
    final track = await _repo.getTrack(_effectiveUserId(req), trackId);
    if (track == null) return _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.');

    final bytes = WavAudioGenerator.generateTrackWav(trackId, seconds: 12);
    final totalLength = bytes.length;
    final rangeHeader = req.headers['range'];

    if (rangeHeader != null && rangeHeader.startsWith('bytes=')) {
      final rangeSpec = rangeHeader.substring(6).split('-');
      final start = int.tryParse(rangeSpec[0]) ?? 0;
      final end = (rangeSpec.length > 1 && rangeSpec[1].isNotEmpty)
          ? (int.tryParse(rangeSpec[1]) ?? totalLength - 1)
          : totalLength - 1;
      final clampedStart = start.clamp(0, totalLength - 1);
      final clampedEnd = end.clamp(clampedStart, totalLength - 1);
      final slice = bytes.sublist(clampedStart, clampedEnd + 1);

      return Response(
        206,
        body: slice,
        headers: {
          'content-type': 'audio/wav',
          'accept-ranges': 'bytes',
          'content-range': 'bytes $clampedStart-$clampedEnd/$totalLength',
          'content-length': '${slice.length}',
        },
      );
    }

    return Response.ok(
      bytes,
      headers: {
        'content-type': 'audio/wav',
        'accept-ranges': 'bytes',
        'content-length': '$totalLength',
      },
    );
  }

  Future<Response> _getTrackLyrics(Request req, String trackId) async {
    final track = await _repo.getTrack(_effectiveUserId(req), trackId);
    if (track == null) return _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.');
    final lyrics = await _repo.getTrackLyrics(trackId);
    return _ok({'trackId': trackId, 'lines': lyrics.map((l) => l.toJson()).toList()});
  }

  Future<Response> _recordPlayEvent(Request req, String trackId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final track = await _repo.getTrack(userId, trackId);
    if (track == null) return _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.');
    return _withJson(req, (body) async {
      final playedMs = (body['playedMs'] as num?)?.toInt() ?? 0;
      final source = body['source'] as String? ?? 'discover';
      await _repo.recordPlayEvent(
        userId: userId,
        trackId: trackId,
        playedMs: playedMs,
        source: source,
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
    return _ok({'items': tracks.map((t) => t.toJson()).toList()});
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
    return _ok({'items': tracks.map((t) => t.toJson()).toList()});
  }

  Future<Response> _authorizeDownload(Request req, String trackId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final ok = await _repo.setTrackDownloaded(userId, trackId, true);
    if (!ok) return _error(404, 'TRACK_NOT_FOUND', 'Không tìm thấy bài hát.');
    final origin = req.requestedUri.origin;
    return _ok({
      'trackId': trackId,
      'isDownloaded': true,
      'downloadUrl': '$origin/api/v1/tracks/$trackId/audio',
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
        isPublic: body['isPublic'] as bool? ?? true,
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
