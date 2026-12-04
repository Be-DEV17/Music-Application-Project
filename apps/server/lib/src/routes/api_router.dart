import 'dart:convert';
import 'package:shelf/shelf.dart';
import 'package:shelf_router/shelf_router.dart';
import '../audio/wav_generator.dart';
import '../auth/jwt_service.dart';
import '../repositories/music_repository.dart';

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

    // --- User & Profile ---
    r.get('/api/v1/users/me', _getMe);
    r.patch('/api/v1/users/me', _updateMe);
    r.patch('/api/v1/users/me/settings', _updateSettings);
    r.post('/api/v1/subscriptions/checkout', _upgradePlus);

    // --- Discover ---
    r.get('/api/v1/discover', _getDiscover);
    r.get('/api/v1/notifications', _getNotifications);

    // --- Search & Recognition ---
    r.get('/api/v1/search', _search);
    r.get('/api/v1/search/recent', _getRecentSearch);
    r.post('/api/v1/search/recent', _addRecentSearch);
    r.delete('/api/v1/search/recent', _clearRecentSearch);
    r.delete('/api/v1/search/recent/<historyId>', _deleteRecentSearchItem);
    r.get('/api/v1/genres', _getGenres);
    r.post('/api/v1/recognize', _recognize);

    // --- Tracks & Streaming ---
    r.get('/api/v1/tracks/<trackId>', _getTrack);
    r.get('/api/v1/tracks/<trackId>/stream', _getTrackStream);
    r.get('/api/v1/tracks/<trackId>/audio', _streamTrackAudio);
    r.get('/api/v1/tracks/<trackId>/lyrics', _getTrackLyrics);
    r.post('/api/v1/tracks/<trackId>/play-events', _recordPlayEvent);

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
    r.post('/api/v1/playlists/<playlistId>/tracks', _addPlaylistTrack);
    r.delete('/api/v1/playlists/<playlistId>', _deletePlaylist);

    return r;
  }

  String? _optionalUserId(Request req) {
    final auth = req.headers['authorization'];
    if (auth == null || !auth.startsWith('Bearer ')) return null;
    final token = auth.substring(7).trim();
    return _jwt.verifyAndExtractUserId(token);
  }

  String _effectiveUserId(Request req) => _optionalUserId(req) ?? 'usr_minhanh';

  Future<Map<String, dynamic>> _readJsonBody(Request req) async {
    final raw = await req.readAsString();
    if (raw.trim().isEmpty) return <String, dynamic>{};
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) return decoded;
    return <String, dynamic>{};
  }

  Future<Response> _register(Request req) async {
    final body = await _readJsonBody(req);
    final email = (body['email'] as String? ?? '').trim();
    final password = (body['password'] as String? ?? '').trim();
    final displayName = (body['displayName'] as String? ?? 'Dream User').trim();
    final handle = (body['handle'] as String? ?? email.split('@').first).trim();

    if (email.isEmpty || password.length < 6) {
      return _error(400, 'INVALID_INPUT', 'Email và mật khẩu (>= 6 ký tự) là bắt buộc.');
    }

    final existing = await _repo.findAuthByEmail(email);
    if (existing != null) {
      return _error(409, 'EMAIL_EXISTS', 'Email đã được đăng ký.');
    }

    final user = await _repo.createUser(
      email: email,
      displayName: displayName,
      handle: handle,
      passwordHash: JwtService.hashPassword(password),
    );
    final token = _jwt.signUserToken(userId: user.id, email: user.email);
    return _ok({'accessToken': token, 'user': user.toJson()}, statusCode: 201);
  }

  Future<Response> _login(Request req) async {
    final body = await _readJsonBody(req);
    final email = (body['email'] as String? ?? '').trim();
    final password = (body['password'] as String? ?? '').trim();

    if (email.isEmpty || password.isEmpty) {
      return _error(400, 'INVALID_CREDENTIALS', 'Vui lòng nhập email và mật khẩu.');
    }

    final authRecord = await _repo.findAuthByEmail(email);
    if (authRecord == null || !JwtService.verifyPassword(password, authRecord.passwordHash)) {
      return _error(401, 'UNAUTHORIZED', 'Email hoặc mật khẩu không đúng.');
    }

    final token = _jwt.signUserToken(
      userId: authRecord.user.id,
      email: authRecord.user.email,
    );
    return _ok({
      'accessToken': token,
      'user': authRecord.user.toJson(),
    });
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
    final body = await _readJsonBody(req);
    final updated = await _repo.updateUserProfile(
      userId: userId,
      displayName: body['displayName'] as String?,
      handle: body['handle'] as String?,
      avatarUrl: body['avatarUrl'] as String?,
    );
    if (updated == null) return _error(404, 'USER_NOT_FOUND', 'Không tìm thấy người dùng.');
    return _ok(updated.toJson());
  }

  Future<Response> _updateSettings(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final body = await _readJsonBody(req);
    final quality = body['audioQuality'] as String?;
    const allowedQualities = {'auto', 'standard', 'high', 'lossless'};
    if (quality != null && !allowedQualities.contains(quality)) {
      return _error(400, 'INVALID_QUALITY', 'Chất lượng âm thanh không hợp lệ.');
    }
    final sleepMinutes = (body['sleepTimerMinutes'] as num?)?.toInt();
    final updated = await _repo.updateUserSettings(
      userId: userId,
      audioQuality: quality,
      sleepTimerMinutes: sleepMinutes,
    );
    if (updated == null) return _error(404, 'USER_NOT_FOUND', 'Không tìm thấy người dùng.');
    return _ok(updated.toJson());
  }

  Future<Response> _upgradePlus(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final updated = await _repo.upgradeToPlus(userId);
    if (updated == null) return _error(404, 'USER_NOT_FOUND', 'Không tìm thấy người dùng.');
    return _ok(updated.toJson());
  }

  Future<Response> _getDiscover(Request req) async {
    final mood = req.url.queryParameters['mood'] ?? 'for_you';
    final payload = await _repo.getDiscover(
      userId: _effectiveUserId(req),
      moodSlug: mood,
    );
    return _ok(payload.toJson());
  }

  Future<Response> _getNotifications(Request req) async {
    return _ok({
      'items': [
        {
          'id': 'ntf_1',
          'title': 'Bản phối mới hôm nay đã sẵn sàng',
          'body': 'Bật mood. Chạm cảm xúc. — Tuyển tập Indie Việt dành riêng cho bạn.',
          'unread': true,
        },
        {
          'id': 'ntf_2',
          'title': 'Vũ. vừa phát hành phiên bản acoustic',
          'body': 'Nghe ngay Bước qua mùa cô đơn trên Dream.',
          'unread': false,
        },
      ],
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

  Future<Response> _getRecentSearch(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final items = await _repo.getSearchHistory(userId);
    return _ok({'items': items.map((e) => e.toJson()).toList()});
  }

  Future<Response> _addRecentSearch(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final body = await _readJsonBody(req);
    final item = await _repo.addSearchHistory(
      userId: userId,
      targetType: body['targetType'] as String? ?? 'playlist',
      targetId: body['targetId'] as String? ?? '',
      title: body['title'] as String? ?? '',
      subtitle: body['subtitle'] as String? ?? '',
      coverUrl: body['coverUrl'] as String? ?? '',
    );
    return _ok(item.toJson(), statusCode: 201);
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

  Future<Response> _recognize(Request req) async {
    final userId = _effectiveUserId(req);
    final body = await _readJsonBody(req);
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
  }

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
    final lyrics = await _repo.getTrackLyrics(trackId);
    return _ok({'trackId': trackId, 'lines': lyrics.map((l) => l.toJson()).toList()});
  }

  Future<Response> _recordPlayEvent(Request req, String trackId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final body = await _readJsonBody(req);
    final playedMs = (body['playedMs'] as num?)?.toInt() ?? 0;
    final source = body['source'] as String? ?? 'discover';
    await _repo.recordPlayEvent(
      userId: userId,
      trackId: trackId,
      playedMs: playedMs,
      source: source,
    );
    return _ok({'recorded': true});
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
    await _repo.setTrackLiked(userId, trackId, true);
    return _ok({'trackId': trackId, 'isLiked': true});
  }

  Future<Response> _unlikeTrack(Request req, String trackId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    await _repo.setTrackLiked(userId, trackId, false);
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
    await _repo.setTrackDownloaded(userId, trackId, true);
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
    await _repo.setTrackDownloaded(userId, trackId, false);
    return _ok({'trackId': trackId, 'isDownloaded': false});
  }

  Future<Response> _createPlaylist(Request req) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final body = await _readJsonBody(req);
    final title = (body['title'] as String? ?? '').trim();
    if (title.isEmpty) {
      return _error(400, 'INVALID_TITLE', 'Tên playlist không được để trống.');
    }
    final created = await _repo.createPlaylist(
      userId: userId,
      title: title,
      description: body['description'] as String? ?? '',
    );
    return _ok(created.toJson(includeTracks: true), statusCode: 201);
  }

  Future<Response> _getPlaylist(Request req, String playlistId) async {
    final playlist = await _repo.getPlaylist(_effectiveUserId(req), playlistId);
    if (playlist == null) return _error(404, 'PLAYLIST_NOT_FOUND', 'Không tìm thấy playlist.');
    return _ok(playlist.toJson(includeTracks: true));
  }

  Future<Response> _addPlaylistTrack(Request req, String playlistId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final body = await _readJsonBody(req);
    final trackId = body['trackId'] as String? ?? '';
    final updated = await _repo.addTrackToPlaylist(
      userId: userId,
      playlistId: playlistId,
      trackId: trackId,
    );
    if (updated == null) {
      return _error(404, 'NOT_FOUND', 'Không tìm thấy playlist hoặc bài hát.');
    }
    return _ok(updated.toJson(includeTracks: true));
  }

  Future<Response> _deletePlaylist(Request req, String playlistId) async {
    final userId = _optionalUserId(req);
    if (userId == null) return _error(401, 'UNAUTHORIZED', 'Yêu cầu đăng nhập.');
    final deleted = await _repo.deletePlaylist(userId, playlistId);
    if (!deleted) {
      return _error(404, 'NOT_FOUND', 'Không thể xóa playlist này.');
    }
    return _ok({'deleted': true});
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
