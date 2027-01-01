import 'dart:convert';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import '../models/dream_models.dart';

class DreamApiException implements Exception {
  DreamApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => 'DreamApiException($statusCode): $message';
}

/// HTTP/HTTPS client connecting the Flutter app to the Dart Shelf backend server.
class DreamApiClient {
  DreamApiClient({
    String? baseUrl,
    http.Client? httpClient,
  })  : baseUrl = (baseUrl ?? _resolveDefaultBaseUrl()).trim().replaceAll(RegExp(r'/+$'), ''),
        _client = httpClient ?? http.Client();

  static String _resolveDefaultBaseUrl() {
    const envUrl = String.fromEnvironment('API_BASE_URL', defaultValue: '');
    if (envUrl.trim().isNotEmpty) {
      return envUrl.trim();
    }
    if (kIsWeb &&
        Uri.base.hasScheme &&
        (Uri.base.scheme == 'https' || Uri.base.scheme == 'http')) {
      return Uri.base.origin;
    }
    return 'http://localhost:8080';
  }

  /// Resolves relative `/api/...` URLs and upgrades same-host HTTP links to HTTPS
  /// when the client is connected over HTTPS (prevents Mixed Content on legacy records).
  String resolveMediaUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.startsWith('/')) {
      return '$baseUrl$trimmed';
    }
    if (baseUrl.startsWith('https://') && trimmed.startsWith('http://')) {
      final parsedRaw = Uri.tryParse(trimmed);
      final parsedBase = Uri.tryParse(baseUrl);
      if (parsedRaw != null &&
          parsedBase != null &&
          parsedRaw.host == parsedBase.host) {
        return parsedRaw
            .replace(
              scheme: 'https',
              port: parsedBase.hasPort ? parsedBase.port : 443,
            )
            .toString();
      }
    }
    return trimmed;
  }

  /// Returns true if [url] is plain HTTP targeting a public (non-local) host.
  static bool isInsecurePublicHttp(String url) {
    final parsed = Uri.tryParse(url.trim());
    if (parsed == null || parsed.scheme != 'http') return false;
    final h = parsed.host.toLowerCase();
    return h != 'localhost' &&
        h != '127.0.0.1' &&
        h != '10.0.2.2' &&
        !h.startsWith('192.168.') &&
        !h.startsWith('10.');
  }

  String baseUrl;
  final http.Client _client;
  String? accessToken;
  String? refreshToken;

  /// Normalizes user-entered server URLs (strips trailing slash, adds `https://` for bare domains).
  static String normalizeServerUrl(String input) {
    var cleaned = input.trim();
    if (cleaned.isEmpty) return '';
    if (!cleaned.startsWith('http://') && !cleaned.startsWith('https://')) {
      final lower = cleaned.toLowerCase();
      final isLocalPlain = lower.startsWith('localhost:') ||
          lower.startsWith('127.0.0.1') ||
          lower.startsWith('10.0.2.2') ||
          lower.startsWith('192.168.');
      cleaned = '${isLocalPlain ? 'http' : 'https'}://$cleaned';
    }
    return cleaned.replaceAll(RegExp(r'/+$'), '');
  }

  void setBaseUrl(String nextUrl) {
    final cleaned = normalizeServerUrl(nextUrl);
    if (cleaned.isNotEmpty) {
      baseUrl = cleaned;
    }
  }

  /// Checks whether [candidateUrl]/health responds with valid Dream Music JSON.
  Future<({bool ok, String normalizedUrl, String message})> checkServerHealth(
    String candidateUrl,
  ) async {
    final normalized = normalizeServerUrl(candidateUrl);
    if (normalized.isEmpty) {
      return (ok: false, normalizedUrl: '', message: 'Vui lòng nhập địa chỉ máy chủ.');
    }
    final parsed = Uri.tryParse('$normalized/health');
    if (parsed == null || !parsed.hasScheme || parsed.host.isEmpty) {
      return (
        ok: false,
        normalizedUrl: normalized,
        message: 'Địa chỉ URL không hợp lệ.',
      );
    }
    try {
      final res = await _client.get(parsed).timeout(const Duration(seconds: 6));
      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body);
        if (decoded is Map<String, dynamic> && decoded['success'] == true) {
          return (
            ok: true,
            normalizedUrl: normalized,
            message: normalized.startsWith('https://')
                ? 'Kết nối HTTPS thành công ✓'
                : 'Kết nối máy chủ thành công ✓',
          );
        }
      }
      return (
        ok: false,
        normalizedUrl: normalized,
        message: 'Máy chủ phản hồi lỗi (HTTP ${res.statusCode}).',
      );
    } catch (_) {
      return (
        ok: false,
        normalizedUrl: normalized,
        message: 'Không kết nối được tới $normalized. Kiểm tra lại link hoặc Tunnel.',
      );
    }
  }

  /// Fetches public runtime flags (demo login visibility, Google OAuth, MoMo mode).
  Future<DreamPublicConfig> getPublicConfig() async {
    try {
      final res = await _client
          .get(_uri('/api/v1/config/public'))
          .timeout(const Duration(seconds: 5));
      return DreamPublicConfig.fromJson(_unwrap(res));
    } catch (_) {
      return const DreamPublicConfig();
    }
  }

  String googleOAuthStartUrl({String? frontendRedirect}) {
    return _uri(
      '/api/v1/auth/google/start',
      (frontendRedirect != null && frontendRedirect.trim().isNotEmpty)
          ? {'redirect': frontendRedirect.trim()}
          : null,
    ).toString();
  }

  Future<DreamUser> loginWithGoogle(String idToken) async {
    final res = await _client.post(
      _uri('/api/v1/auth/google'),
      headers: _headers,
      body: jsonEncode({'idToken': idToken}),
    );
    final data = _unwrap(res);
    accessToken = data['accessToken'] as String?;
    refreshToken = data['refreshToken'] as String?;
    return DreamUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<String> forgotPassword(String email) async {
    final res = await _client.post(
      _uri('/api/v1/auth/forgot-password'),
      headers: _headers,
      body: jsonEncode({'email': email}),
    );
    final data = _unwrap(res);
    return data['message'] as String? ?? 'Mã OTP đã được gửi.';
  }

  Future<String> resetPassword({
    required String email,
    required String otp,
    required String newPassword,
  }) async {
    final res = await _client.post(
      _uri('/api/v1/auth/reset-password'),
      headers: _headers,
      body: jsonEncode({
        'email': email,
        'otp': otp,
        'newPassword': newPassword,
      }),
    );
    final data = _unwrap(res);
    return data['message'] as String? ?? 'Đã đặt lại mật khẩu thành công.';
  }

  /// Queries whether an Android APK release is hosted for wireless OTA download.
  Future<({bool available, int sizeBytes, String downloadUrl})> getAndroidAppInfo() async {
    try {
      final res = await _client
          .get(_uri('/api/v1/app/android-info'))
          .timeout(const Duration(seconds: 5));
      final data = _unwrap(res);
      return (
        available: data['available'] as bool? ?? false,
        sizeBytes: (data['sizeBytes'] as num? ?? 0).toInt(),
        downloadUrl: resolveMediaUrl(data['downloadUrl'] as String? ?? ''),
      );
    } catch (_) {
      return (available: false, sizeBytes: 0, downloadUrl: '');
    }
  }

  Map<String, String> get _headers => {
        'content-type': 'application/json; charset=utf-8',
        if (accessToken != null) 'authorization': 'Bearer $accessToken',
      };

  Uri _uri(String path, [Map<String, String>? query]) {
    final parsed = Uri.parse('$baseUrl$path');
    if (query == null || query.isEmpty) return parsed;
    return parsed.replace(queryParameters: query);
  }

  Map<String, dynamic> _unwrap(http.Response res) {
    final trimmed = res.body.trim();
    if (trimmed.isEmpty) {
      if (res.statusCode >= 400) {
        throw DreamApiException('HTTP ${res.statusCode}', statusCode: res.statusCode);
      }
      return const {};
    }
    dynamic decoded;
    try {
      decoded = jsonDecode(trimmed);
    } catch (_) {
      throw DreamApiException(
        'Lỗi máy chủ (${res.statusCode}): $trimmed',
        statusCode: res.statusCode,
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw DreamApiException(
        'Phản hồi máy chủ không hợp lệ (${res.statusCode}).',
        statusCode: res.statusCode,
      );
    }
    if (res.statusCode >= 400 || decoded['success'] != true) {
      final err = decoded['error'] as Map<String, dynamic>?;
      throw DreamApiException(
        err?['message'] as String? ?? 'HTTP ${res.statusCode}',
        statusCode: res.statusCode,
      );
    }
    return decoded['data'] as Map<String, dynamic>? ?? const {};
  }

  Future<DreamUser> register({
    required String email,
    required String password,
    required String displayName,
    required String handle,
  }) async {
    final res = await _client.post(
      _uri('/api/v1/auth/register'),
      headers: _headers,
      body: jsonEncode({
        'email': email,
        'password': password,
        'displayName': displayName,
        'handle': handle,
      }),
    );
    final data = _unwrap(res);
    accessToken = data['accessToken'] as String?;
    refreshToken = data['refreshToken'] as String?;
    return DreamUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<DreamUser> login({
    required String email,
    required String password,
  }) async {
    final res = await _client.post(
      _uri('/api/v1/auth/login'),
      headers: _headers,
      body: jsonEncode({'email': email, 'password': password}),
    );
    final data = _unwrap(res);
    accessToken = data['accessToken'] as String?;
    refreshToken = data['refreshToken'] as String?;
    return DreamUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<void> logout() async {
    try {
      await _client.post(
        _uri('/api/v1/auth/logout'),
        headers: _headers,
        body: jsonEncode({'refreshToken': ?refreshToken}),
      );
    } finally {
      accessToken = null;
      refreshToken = null;
    }
  }

  Future<DreamUser> getProfile() async {
    final res = await _client.get(_uri('/api/v1/users/me'), headers: _headers);
    return DreamUser.fromJson(_unwrap(res));
  }

  Future<DreamListeningInsights> getUserInsights({int days = 30}) async {
    final res = await _client.get(
      _uri('/api/v1/users/me/insights', {'days': '$days'}),
      headers: _headers,
    );
    return DreamListeningInsights.fromJson(_unwrap(res));
  }

  Future<DreamUser> refreshSession() async {
    final token = refreshToken;
    if (token == null || token.isEmpty) {
      throw DreamApiException('Không có refresh token.', statusCode: 401);
    }
    final res = await _client.post(
      _uri('/api/v1/auth/refresh'),
      headers: _headers,
      body: jsonEncode({'refreshToken': token}),
    );
    final data = _unwrap(res);
    accessToken = data['accessToken'] as String?;
    refreshToken = data['refreshToken'] as String?;
    return DreamUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<DreamUser> updateProfile({
    String? displayName,
    String? handle,
    String? avatarUrl,
  }) async {
    final res = await _client.patch(
      _uri('/api/v1/users/me'),
      headers: _headers,
      body: jsonEncode({
        'displayName': ?displayName,
        'handle': ?handle,
        'avatarUrl': ?avatarUrl,
      }),
    );
    return DreamUser.fromJson(_unwrap(res));
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final res = await _client.patch(
      _uri('/api/v1/users/me/password'),
      headers: _headers,
      body: jsonEncode({
        'currentPassword': currentPassword,
        'newPassword': newPassword,
      }),
    );
    _unwrap(res);
  }

  Future<List<DreamUserSession>> getSessions() async {
    final res = await _client.get(_uri('/api/v1/auth/sessions'), headers: _headers);
    final data = _unwrap(res);
    return (data['items'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamUserSession.fromJson)
        .toList();
  }

  Future<void> revokeAllSessions() async {
    final res = await _client.delete(_uri('/api/v1/auth/sessions'), headers: _headers);
    _unwrap(res);
    accessToken = null;
    refreshToken = null;
  }

  Future<DreamUser> updateSettings({
    String? audioQuality,
    int? sleepTimerMinutes,
  }) async {
    final res = await _client.patch(
      _uri('/api/v1/users/me/settings'),
      headers: _headers,
      body: jsonEncode({
        'audioQuality': ?audioQuality,
        'sleepTimerMinutes': ?sleepTimerMinutes,
      }),
    );
    return DreamUser.fromJson(_unwrap(res));
  }

  Future<DreamUser> upgradeToPlus() async {
    final res = await _client.post(
      _uri('/api/v1/subscriptions/checkout'),
      headers: _headers,
      body: jsonEncode({'planCode': 'dream_plus_monthly'}),
    );
    return DreamUser.fromJson(_unwrap(res));
  }

  Future<DreamDiscoverData> getDiscover({String mood = 'for_you'}) async {
    final res = await _client.get(
      _uri('/api/v1/discover', {'mood': mood}),
      headers: _headers,
    );
    return DreamDiscoverData.fromJson(_unwrap(res));
  }

  Future<List<DreamGenre>> getGenres() async {
    final res = await _client.get(_uri('/api/v1/genres'), headers: _headers);
    final data = _unwrap(res);
    return (data['items'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamGenre.fromJson)
        .toList();
  }

  Future<List<DreamTrack>> getGenreTracks(String slug) async {
    final res = await _client.get(_uri('/api/v1/genres/$slug'), headers: _headers);
    final data = _unwrap(res);
    return (data['tracks'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamTrack.fromJson)
        .toList();
  }

  Future<void> recordPlayEvent(
    String trackId, {
    int playedMs = 12000,
    String source = 'discover',
    bool skipped = false,
  }) async {
    final res = await _client.post(
      _uri('/api/v1/tracks/$trackId/play-events'),
      headers: _headers,
      body: jsonEncode({
        'playedMs': playedMs,
        'source': source,
        'skipped': skipped,
      }),
    );
    _unwrap(res);
  }

  Future<List<DreamLyricLine>> updateTrackLyrics(
    String trackId,
    String lyricsText,
  ) async {
    final res = await _client.put(
      _uri('/api/v1/tracks/$trackId/lyrics'),
      headers: _headers,
      body: jsonEncode({'lyricsText': lyricsText}),
    );
    final data = _unwrap(res);
    return (data['lines'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamLyricLine.fromJson)
        .toList();
  }

  Future<List<DreamTrack>> getTrackRadio(String trackId, {int limit = 15}) async {
    final res = await _client.get(
      _uri('/api/v1/tracks/$trackId/radio', {'limit': '$limit'}),
      headers: _headers,
    );
    final data = _unwrap(res);
    return (data['items'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamTrack.fromJson)
        .toList();
  }

  Future<void> reportTrack(String trackId, String reason) async {
    final res = await _client.post(
      _uri('/api/v1/tracks/$trackId/report'),
      headers: _headers,
      body: jsonEncode({'reason': reason}),
    );
    _unwrap(res);
  }

  Future<List<DreamSearchHistory>> getRecentSearch() async {
    final res = await _client.get(_uri('/api/v1/search/recent'), headers: _headers);
    final data = _unwrap(res);
    return (data['items'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamSearchHistory.fromJson)
        .toList();
  }

  Future<void> deleteRecentSearchItem(String historyId) async {
    final res = await _client.delete(
      _uri('/api/v1/search/recent/$historyId'),
      headers: _headers,
    );
    _unwrap(res);
  }

  Future<void> clearRecentSearch() async {
    final res = await _client.delete(
      _uri('/api/v1/search/recent'),
      headers: _headers,
    );
    _unwrap(res);
  }

  Future<
      ({
        List<DreamTrack> tracks,
        List<DreamPlaylist> playlists,
        List<DreamTrack> chartTracks,
        List<DreamTrack> audiusTracks,
        List<DreamTrack> spotifyTracks,
        List<DreamTrack> globalTracks,
      })> search(
    String query,
  ) async {
    final res = await _client.get(
      _uri('/api/v1/search', {'q': query}),
      headers: _headers,
    );
    final data = _unwrap(res);
    final tracks = (data['tracks'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamTrack.fromJson)
        .toList();
    final playlists = (data['playlists'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamPlaylist.fromJson)
        .toList();
    final chartTracks = (data['chartTracks'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamTrack.fromJson)
        .toList();
    final audiusTracks = (data['audiusTracks'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamTrack.fromJson)
        .toList();
    final spotifyTracks = (data['spotifyTracks'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamTrack.fromJson)
        .toList();
    final globalTracks = (data['globalTracks'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamTrack.fromJson)
        .toList();
    return (
      tracks: tracks,
      playlists: playlists,
      chartTracks: chartTracks,
      audiusTracks: audiusTracks,
      spotifyTracks: spotifyTracks,
      globalTracks: globalTracks,
    );
  }

  Future<DreamTrack?> recognizeMelody({String? hint}) async {
    final res = await _client.post(
      _uri('/api/v1/recognize'),
      headers: _headers,
      body: jsonEncode({'hint': ?hint}),
    );
    final data = _unwrap(res);
    final trackMap = data['track'] as Map<String, dynamic>?;
    return trackMap == null ? null : DreamTrack.fromJson(trackMap);
  }

  Future<DreamTrack> uploadTrack({
    required List<int> bytes,
    required String filename,
    required String title,
    required String artistName,
    required String albumTitle,
    required String genreSlug,
    required String visibility,
    int durationMs = 180000,
    List<int>? coverBytes,
    String? coverFilename,
    String? lyricsText,
  }) async {
    final req = http.MultipartRequest('POST', _uri('/api/v1/tracks/upload'));
    if (accessToken != null) {
      req.headers['authorization'] = 'Bearer $accessToken';
    }
    req.fields['title'] = title;
    req.fields['artistName'] = artistName;
    req.fields['albumTitle'] = albumTitle;
    req.fields['genreSlug'] = genreSlug;
    req.fields['visibility'] = visibility;
    req.fields['durationMs'] = '$durationMs';
    if (lyricsText != null && lyricsText.trim().isNotEmpty) {
      req.fields['lyrics'] = lyricsText;
    }
    req.files.add(
      http.MultipartFile.fromBytes('file', bytes, filename: filename),
    );
    if (coverBytes != null && coverBytes.isNotEmpty) {
      req.files.add(
        http.MultipartFile.fromBytes(
          'cover',
          coverBytes,
          filename: coverFilename ?? 'cover.jpg',
        ),
      );
    }

    final streamed = await _client.send(req);
    final res = await http.Response.fromStream(streamed);
    return DreamTrack.fromJson(_unwrap(res));
  }

  Future<List<DreamTrack>> getMyUploadedTracks() async {
    final res = await _client.get(_uri('/api/v1/tracks/mine'), headers: _headers);
    final data = _unwrap(res);
    return (data['items'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamTrack.fromJson)
        .toList();
  }

  Future<DreamTrack> updateTrackMetadata(
    String trackId, {
    String? title,
    String? artistName,
    String? albumTitle,
    String? genreSlug,
    String? visibility,
  }) async {
    final res = await _client.patch(
      _uri('/api/v1/tracks/$trackId'),
      headers: _headers,
      body: jsonEncode({
        'title': ?title,
        'artistName': ?artistName,
        'albumTitle': ?albumTitle,
        'genreSlug': ?genreSlug,
        'visibility': ?visibility,
      }),
    );
    return DreamTrack.fromJson(_unwrap(res));
  }

  Future<DreamTrack> uploadTrackCover(
    String trackId, {
    required List<int> bytes,
    required String filename,
  }) async {
    final req = http.MultipartRequest('POST', _uri('/api/v1/tracks/$trackId/cover'));
    if (accessToken != null) {
      req.headers['authorization'] = 'Bearer $accessToken';
    }
    req.files.add(
      http.MultipartFile.fromBytes('cover', bytes, filename: filename),
    );
    final streamed = await _client.send(req);
    final res = await http.Response.fromStream(streamed);
    return DreamTrack.fromJson(_unwrap(res));
  }

  Future<void> deleteUploadedTrack(String trackId) async {
    final res = await _client.delete(
      _uri('/api/v1/tracks/$trackId'),
      headers: _headers,
    );
    _unwrap(res);
  }

  Future<List<int>> downloadTrackBytes(
    String trackId, {
    String? externalUrl,
    String? title,
  }) async {
    final query = <String, String>{
      if (externalUrl != null && externalUrl.trim().isNotEmpty)
        'externalUrl': externalUrl.trim(),
      if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
    };
    final res = await _client.get(
      _uri('/api/v1/tracks/$trackId/download', query.isEmpty ? null : query),
      headers: _headers,
    );
    if (res.statusCode >= 400) {
      throw DreamApiException(
        'Không thể tải file (${res.statusCode})',
        statusCode: res.statusCode,
      );
    }
    return res.bodyBytes;
  }

  Future<({String streamUrl, String downloadUrl, String grantedQuality})> getTrackStream(
    String trackId, {
    String quality = 'auto',
  }) async {
    final res = await _client.get(
      _uri('/api/v1/tracks/$trackId/stream', {'quality': quality}),
      headers: _headers,
    );
    final data = _unwrap(res);
    return (
      streamUrl: resolveMediaUrl(data['streamUrl'] as String? ?? ''),
      downloadUrl: resolveMediaUrl(data['downloadUrl'] as String? ?? ''),
      grantedQuality: data['grantedQuality'] as String? ?? 'high',
    );
  }

  Future<({List<DreamLyricLine> lines, String source, bool isSynced})> getTrackLyrics(
    String trackId, {
    String? title,
    String? artist,
    int? durationMs,
    bool refresh = false,
  }) async {
    final query = <String, String>{
      if (title != null && title.trim().isNotEmpty) 'title': title.trim(),
      if (artist != null && artist.trim().isNotEmpty) 'artist': artist.trim(),
      if (durationMs != null && durationMs > 0) 'durationMs': '$durationMs',
      if (refresh) 'refresh': 'true',
    };
    final res = await _client.get(
      _uri('/api/v1/tracks/$trackId/lyrics', query.isEmpty ? null : query),
      headers: _headers,
    );
    final data = _unwrap(res);
    final lines = (data['lines'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamLyricLine.fromJson)
        .toList();
    return (
      lines: lines,
      source: data['source'] as String? ?? (lines.isNotEmpty ? 'cached' : 'none'),
      isSynced: data['isSynced'] as bool? ?? lines.isNotEmpty,
    );
  }

  Future<void> deleteTrackLyrics(String trackId) async {
    final res = await _client.delete(
      _uri('/api/v1/tracks/$trackId/lyrics'),
      headers: _headers,
    );
    _unwrap(res);
  }

  Future<DreamLibraryData> getLibrary({
    String type = 'all',
    String sort = 'recent',
  }) async {
    final res = await _client.get(
      _uri('/api/v1/library', {'type': type, 'sort': sort}),
      headers: _headers,
    );
    return DreamLibraryData.fromJson(_unwrap(res));
  }

  Future<void> setTrackLiked(String trackId, bool liked) async {
    final uri = _uri('/api/v1/library/likes/$trackId');
    final res = liked
        ? await _client.put(uri, headers: _headers)
        : await _client.delete(uri, headers: _headers);
    _unwrap(res);
  }

  Future<({List<int> bytes, String filename})> downloadTrackAudioBytes(
    String trackId,
  ) async {
    final res = await _client.get(
      _uri('/api/v1/tracks/$trackId/download'),
      headers: _headers,
    );
    if (res.statusCode >= 400) {
      throw DreamApiException(
        'Không thể tải tệp âm thanh (HTTP ${res.statusCode}).',
        statusCode: res.statusCode,
      );
    }
    final disp = res.headers['content-disposition'] ?? '';
    final match = RegExp(r'filename="([^"]+)"').firstMatch(disp);
    final filename = match?.group(1) ?? '$trackId.mp3';
    return (bytes: res.bodyBytes, filename: filename);
  }

  Future<void> setTrackDownloaded(String trackId, bool downloaded) async {
    final uri = downloaded
        ? _uri('/api/v1/library/downloads/$trackId/authorize')
        : _uri('/api/v1/library/downloads/$trackId');
    final res = downloaded
        ? await _client.post(uri, headers: _headers)
        : await _client.delete(uri, headers: _headers);
    _unwrap(res);
  }

  Future<DreamPlaylist> createPlaylist(
    String title, {
    String description = '',
    bool isPublic = false,
  }) async {
    final res = await _client.post(
      _uri('/api/v1/playlists'),
      headers: _headers,
      body: jsonEncode({
        'title': title,
        'description': description,
        'isPublic': isPublic,
      }),
    );
    return DreamPlaylist.fromJson(_unwrap(res));
  }

  Future<DreamPlaylist> getPlaylist(String playlistId) async {
    final res = await _client.get(
      _uri('/api/v1/playlists/$playlistId'),
      headers: _headers,
    );
    return DreamPlaylist.fromJson(_unwrap(res));
  }

  Future<DreamPlaylist> updatePlaylist(
    String playlistId, {
    String? title,
    String? description,
    bool? isPublic,
  }) async {
    final res = await _client.patch(
      _uri('/api/v1/playlists/$playlistId'),
      headers: _headers,
      body: jsonEncode({
        'title': ?title,
        'description': ?description,
        'isPublic': ?isPublic,
      }),
    );
    return DreamPlaylist.fromJson(_unwrap(res));
  }

  Future<DreamPlaylist> addTrackToPlaylist(
    String playlistId,
    String trackId,
  ) async {
    final res = await _client.post(
      _uri('/api/v1/playlists/$playlistId/tracks'),
      headers: _headers,
      body: jsonEncode({'trackId': trackId}),
    );
    return DreamPlaylist.fromJson(_unwrap(res));
  }

  Future<DreamPlaylist> removeTrackFromPlaylist(
    String playlistId,
    String trackId,
  ) async {
    final res = await _client.delete(
      _uri('/api/v1/playlists/$playlistId/tracks/$trackId'),
      headers: _headers,
    );
    return DreamPlaylist.fromJson(_unwrap(res));
  }

  Future<DreamPlaylist> reorderPlaylistTracks(
    String playlistId,
    List<String> trackIds,
  ) async {
    final res = await _client.put(
      _uri('/api/v1/playlists/$playlistId/tracks/reorder'),
      headers: _headers,
      body: jsonEncode({'trackIds': trackIds}),
    );
    return DreamPlaylist.fromJson(_unwrap(res));
  }

  Future<List<DreamTrack>> getListeningHistory({int limit = 30}) async {
    final res = await _client.get(
      _uri('/api/v1/history', {'limit': '$limit'}),
      headers: _headers,
    );
    final data = _unwrap(res);
    final items = data['items'] as List<dynamic>? ?? const [];
    final out = <DreamTrack>[];
    final seen = <String>{};
    for (final raw in items) {
      if (raw is! Map<String, dynamic>) continue;
      final trackMap = raw['track'];
      if (trackMap is Map<String, dynamic>) {
        final track = DreamTrack.fromJson(trackMap);
        if (track.id.isNotEmpty && seen.add(track.id)) {
          out.add(track);
        }
      }
    }
    return out;
  }

  Future<DreamAlbum> getAlbumDetail(String albumId) async {
    final res = await _client.get(
      _uri('/api/v1/albums/$albumId'),
      headers: _headers,
    );
    return DreamAlbum.fromJson(_unwrap(res));
  }

  Future<DreamArtist> getArtistDetail(String artistId) async {
    final res = await _client.get(
      _uri('/api/v1/artists/$artistId'),
      headers: _headers,
    );
    return DreamArtist.fromJson(_unwrap(res));
  }

  Future<DreamPlaylist> downloadPlaylist(String playlistId) async {
    final res = await _client.post(
      _uri('/api/v1/playlists/$playlistId/download'),
      headers: _headers,
      body: jsonEncode({}),
    );
    return DreamPlaylist.fromJson(_unwrap(res));
  }

  Future<void> deletePlaylist(String playlistId) async {
    final res = await _client.delete(
      _uri('/api/v1/playlists/$playlistId'),
      headers: _headers,
    );
    _unwrap(res);
  }

  Future<List<DreamTrack>> getLikes() async {
    final res = await _client.get(_uri('/api/v1/library/likes'), headers: _headers);
    final data = _unwrap(res);
    return (data['items'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamTrack.fromJson)
        .toList();
  }

  Future<List<DreamTrack>> getDownloads() async {
    final res = await _client.get(_uri('/api/v1/library/downloads'), headers: _headers);
    final data = _unwrap(res);
    return (data['items'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamTrack.fromJson)
        .toList();
  }

  Future<void> setArtistFollowed(String artistId, bool follow) async {
    final uri = _uri('/api/v1/artists/$artistId/follow');
    final res = follow
        ? await _client.post(uri, headers: _headers, body: jsonEncode({}))
        : await _client.delete(uri, headers: _headers);
    _unwrap(res);
  }

  Future<List<DreamSubscriptionPlan>> getSubscriptionPlans() async {
    final res = await _client.get(
      _uri('/api/v1/subscriptions/plans'),
      headers: _headers,
    );
    final data = _unwrap(res);
    return (data['items'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamSubscriptionPlan.fromJson)
        .toList();
  }

  Future<DreamPaymentOrder> createQrOrder({
    required String planCode,
    String paymentMethod = 'vietqr',
  }) async {
    final res = await _client.post(
      _uri('/api/v1/subscriptions/qr-orders'),
      headers: _headers,
      body: jsonEncode({
        'planCode': planCode,
        'paymentMethod': paymentMethod,
      }),
    );
    return DreamPaymentOrder.fromJson(_unwrap(res));
  }

  Future<DreamPaymentOrder> getQrOrder(String orderId) async {
    final res = await _client.get(
      _uri('/api/v1/subscriptions/qr-orders/$orderId'),
      headers: _headers,
    );
    return DreamPaymentOrder.fromJson(_unwrap(res));
  }

  Future<({DreamPaymentOrder order, DreamUser user})> confirmQrOrder(
    String orderId,
  ) async {
    final res = await _client.post(
      _uri('/api/v1/subscriptions/qr-orders/$orderId/confirm'),
      headers: _headers,
      body: jsonEncode({}),
    );
    final data = _unwrap(res);
    return (
      order: DreamPaymentOrder.fromJson(data['order'] as Map<String, dynamic>),
      user: DreamUser.fromJson(data['user'] as Map<String, dynamic>),
    );
  }

  Future<DreamPaymentOrder> cancelQrOrder(String orderId) async {
    final res = await _client.post(
      _uri('/api/v1/subscriptions/qr-orders/$orderId/cancel'),
      headers: _headers,
      body: jsonEncode({}),
    );
    return DreamPaymentOrder.fromJson(_unwrap(res));
  }

  Future<DreamMomoConfig> getMomoConfig() async {
    final res = await _client.get(
      _uri('/api/v1/subscriptions/momo-config'),
      headers: _headers,
    );
    return DreamMomoConfig.fromJson(_unwrap(res));
  }

  Future<List<DreamPaymentOrder>> listMyPaymentOrders() async {
    final res = await _client.get(
      _uri('/api/v1/subscriptions/orders'),
      headers: _headers,
    );
    final data = _unwrap(res);
    return (data['items'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamPaymentOrder.fromJson)
        .toList();
  }

  Future<DreamPaymentOrder> submitQrOrderProof({
    required String orderId,
    required String reference,
    String note = '',
    List<int>? proofBytes,
    String? proofFilename,
  }) async {
    if (proofBytes != null && proofBytes.isNotEmpty) {
      final request = http.MultipartRequest(
        'POST',
        _uri('/api/v1/subscriptions/qr-orders/$orderId/submit-proof'),
      );
      if (accessToken != null) {
        request.headers['authorization'] = 'Bearer $accessToken';
      }
      request.fields['reference'] = reference;
      request.fields['note'] = note;
      request.files.add(
        http.MultipartFile.fromBytes(
          'file',
          proofBytes,
          filename: proofFilename ?? 'momo_receipt.jpg',
        ),
      );
      final streamed = await _client.send(request);
      final res = await http.Response.fromStream(streamed);
      return DreamPaymentOrder.fromJson(_unwrap(res));
    }
    final res = await _client.post(
      _uri('/api/v1/subscriptions/qr-orders/$orderId/submit-proof'),
      headers: _headers,
      body: jsonEncode({'reference': reference, 'note': note}),
    );
    return DreamPaymentOrder.fromJson(_unwrap(res));
  }

  Future<DreamAdminDashboard> adminGetDashboard() async {
    final res = await _client.get(
      _uri('/api/v1/admin/dashboard'),
      headers: _headers,
    );
    return DreamAdminDashboard.fromJson(_unwrap(res));
  }

  Future<List<DreamPaymentOrder>> adminListPaymentOrders({String? status}) async {
    final res = await _client.get(
      _uri('/api/v1/admin/payment-orders', status != null ? {'status': status} : null),
      headers: _headers,
    );
    final data = _unwrap(res);
    return (data['items'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamPaymentOrder.fromJson)
        .toList();
  }

  Future<DreamPaymentOrder> adminApprovePaymentOrder(
    String orderId, {
    String note = '',
  }) async {
    final res = await _client.post(
      _uri('/api/v1/admin/payment-orders/$orderId/approve'),
      headers: _headers,
      body: jsonEncode({'note': note}),
    );
    final data = _unwrap(res);
    return DreamPaymentOrder.fromJson(data['order'] as Map<String, dynamic>);
  }

  Future<DreamPaymentOrder> adminRejectPaymentOrder(
    String orderId, {
    String note = '',
  }) async {
    final res = await _client.post(
      _uri('/api/v1/admin/payment-orders/$orderId/reject'),
      headers: _headers,
      body: jsonEncode({'note': note}),
    );
    final data = _unwrap(res);
    return DreamPaymentOrder.fromJson(data['order'] as Map<String, dynamic>);
  }

  Future<DreamMomoConfig> adminUpdateMomoConfig({
    String? mode,
    String? walletName,
    String? walletPhone,
    String? instructions,
  }) async {
    final res = await _client.put(
      _uri('/api/v1/admin/momo-config'),
      headers: _headers,
      body: jsonEncode({
        'mode': ?mode,
        'walletName': ?walletName,
        'walletPhone': ?walletPhone,
        'instructions': ?instructions,
      }),
    );
    return DreamMomoConfig.fromJson(_unwrap(res));
  }

  Future<DreamMomoConfig> adminUploadMomoQr({
    required List<int> bytes,
    required String filename,
  }) async {
    final request = http.MultipartRequest('POST', _uri('/api/v1/admin/momo-qr'));
    if (accessToken != null) {
      request.headers['authorization'] = 'Bearer $accessToken';
    }
    request.files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));
    final streamed = await _client.send(request);
    final res = await http.Response.fromStream(streamed);
    return DreamMomoConfig.fromJson(_unwrap(res));
  }

  Future<DreamMomoConfig> adminDeleteMomoQr() async {
    final res = await _client.delete(
      _uri('/api/v1/admin/momo-qr'),
      headers: _headers,
    );
    return DreamMomoConfig.fromJson(_unwrap(res));
  }

  Future<DreamPublicProfile> getPublicUserProfile(String targetUserId) async {
    final res = await _client.get(
      _uri('/api/v1/users/$targetUserId/profile'),
      headers: _headers,
    );
    return DreamPublicProfile.fromJson(_unwrap(res));
  }

  Future<List<DreamListeningRoom>> listRooms() async {
    final res = await _client.get(_uri('/api/v1/rooms'), headers: _headers);
    final data = _unwrap(res);
    return (data['items'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamListeningRoom.fromJson)
        .toList();
  }

  Future<DreamListeningRoom> createRoom(String name) async {
    final res = await _client.post(
      _uri('/api/v1/rooms'),
      headers: _headers,
      body: jsonEncode({'name': name}),
    );
    return DreamListeningRoom.fromJson(_unwrap(res));
  }

  Future<DreamListeningRoom> updateRoom(
    String roomId, {
    String? name,
    bool? allowMemberControl,
    String? newHostUserId,
  }) async {
    final res = await _client.patch(
      _uri('/api/v1/rooms/$roomId'),
      headers: _headers,
      body: jsonEncode({
        'name': ?name,
        'allowMemberControl': ?allowMemberControl,
        'newHostUserId': ?newHostUserId,
      }),
    );
    return DreamListeningRoom.fromJson(_unwrap(res));
  }

  Future<void> deleteRoom(String roomId) async {
    final res = await _client.delete(
      _uri('/api/v1/rooms/$roomId'),
      headers: _headers,
    );
    _unwrap(res);
  }

  Future<DreamListeningRoom> joinRoom({String? roomId, String? code}) async {
    final res = await _client.post(
      _uri('/api/v1/rooms/join'),
      headers: _headers,
      body: jsonEncode({
        'roomId': ?roomId,
        'code': ?code,
      }),
    );
    return DreamListeningRoom.fromJson(_unwrap(res));
  }

  Future<DreamListeningRoom> getRoom(String roomId) async {
    final res = await _client.get(_uri('/api/v1/rooms/$roomId'), headers: _headers);
    return DreamListeningRoom.fromJson(_unwrap(res));
  }

  Future<void> leaveRoom(String roomId) async {
    final res = await _client.post(
      _uri('/api/v1/rooms/$roomId/leave'),
      headers: _headers,
      body: jsonEncode({}),
    );
    _unwrap(res);
  }

  Future<DreamListeningRoom> enqueueRoomTrack(String roomId, String trackId) async {
    final res = await _client.post(
      _uri('/api/v1/rooms/$roomId/queue'),
      headers: _headers,
      body: jsonEncode({'trackId': trackId}),
    );
    return DreamListeningRoom.fromJson(_unwrap(res));
  }

  Future<DreamListeningRoom> updateRoomPlayback(
    String roomId, {
    String? trackId,
    bool? isPlaying,
    int? positionMs,
  }) async {
    final res = await _client.post(
      _uri('/api/v1/rooms/$roomId/playback'),
      headers: _headers,
      body: jsonEncode({
        'trackId': ?trackId,
        'isPlaying': ?isPlaying,
        'positionMs': ?positionMs,
      }),
    );
    return DreamListeningRoom.fromJson(_unwrap(res));
  }

  Future<DreamListeningRoom> sendRoomMessage(String roomId, String message) async {
    final res = await _client.post(
      _uri('/api/v1/rooms/$roomId/messages'),
      headers: _headers,
      body: jsonEncode({'message': message}),
    );
    return DreamListeningRoom.fromJson(_unwrap(res));
  }

  Future<List<DreamTrack>> getAudiusCatalog({
    String query = '',
    String genre = 'all',
    int limit = 15,
  }) async {
    final res = await _client.get(
      _uri('/api/v1/catalog/audius', {
        if (query.trim().isNotEmpty) 'q': query.trim(),
        if (genre.trim().isNotEmpty) 'genre': genre.trim(),
        'limit': '$limit',
      }),
      headers: _headers,
    );
    final data = _unwrap(res);
    return (data['items'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamTrack.fromJson)
        .toList();
  }

  Future<List<DreamTrack>> getChartsCatalog({
    String query = '',
    String genre = 'v-pop',
    int limit = 15,
  }) async {
    final res = await _client.get(
      _uri('/api/v1/catalog/charts', {
        if (query.trim().isNotEmpty) 'q': query.trim(),
        if (genre.trim().isNotEmpty) 'genre': genre.trim(),
        'limit': '$limit',
      }),
      headers: _headers,
    );
    final data = _unwrap(res);
    return (data['items'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(DreamTrack.fromJson)
        .toList();
  }

  Future<({bool configured, String market, List<DreamTrack> items})>
      getSpotifyCatalog({
    String query = '',
    String genre = 'all',
    int limit = 10,
  }) async {
    final res = await _client.get(
      _uri('/api/v1/catalog/spotify', {
        if (query.trim().isNotEmpty) 'q': query.trim(),
        if (genre.trim().isNotEmpty) 'genre': genre.trim(),
        'limit': '$limit',
      }),
      headers: _headers,
    );
    final data = _unwrap(res);
    return (
      configured: data['configured'] as bool? ?? false,
      market: data['market'] as String? ?? 'VN',
      items: (data['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamTrack.fromJson)
          .toList(),
    );
  }

  Future<({bool configured, List<DreamTrack> items, String? message})> getGlobalCatalog({
    String query = '',
    String tag = 'all',
  }) async {
    final res = await _client.get(
      _uri('/api/v1/catalog/global', {
        if (query.trim().isNotEmpty) 'q': query.trim(),
        if (tag.trim().isNotEmpty) 'tag': tag.trim(),
      }),
      headers: _headers,
    );
    final data = _unwrap(res);
    return (
      configured: data['configured'] as bool? ?? false,
      items: (data['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamTrack.fromJson)
          .toList(),
      message: data['message'] as String?,
    );
  }

  Future<({bool configured, List<DreamTrack> items})> configureJamendoClientId(
    String clientId,
  ) async {
    final res = await _client.post(
      _uri('/api/v1/catalog/global/config'),
      headers: _headers,
      body: jsonEncode({'clientId': clientId}),
    );
    final data = _unwrap(res);
    return (
      configured: data['configured'] as bool? ?? false,
      items: (data['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(DreamTrack.fromJson)
          .toList(),
    );
  }

  // --- Multi-device Wallpaper Sync CRUD ---

  Future<Map<String, dynamic>> getWallpapers() async {
    final res = await _client.get(
      _uri('/api/v1/users/me/wallpapers'),
      headers: _headers,
    );
    return _unwrap(res);
  }

  Future<Map<String, dynamic>> uploadWallpaper({
    required List<int> bytes,
    required String filename,
    String? name,
  }) async {
    final req = http.MultipartRequest(
      'POST',
      _uri('/api/v1/users/me/wallpapers'),
    );
    if (accessToken != null && accessToken!.isNotEmpty) {
      req.headers['authorization'] = 'Bearer $accessToken';
    }
    if (name != null && name.trim().isNotEmpty) {
      req.fields['name'] = name.trim();
    }
    req.files.add(
      http.MultipartFile.fromBytes('file', bytes, filename: filename),
    );
    final streamed = await _client.send(req);
    final res = await http.Response.fromStream(streamed);
    return _unwrap(res);
  }

  Future<Map<String, dynamic>> updateWallpaperSettings({
    String? activeWallpaperId,
    String? tone,
    String? fitMode,
    bool? motionEnabled,
    double? dimOpacity,
    double? blurSigma,
    double? glassOpacity,
  }) async {
    final res = await _client.patch(
      _uri('/api/v1/users/me/wallpapers/settings'),
      headers: _headers,
      body: jsonEncode({
        'activeWallpaperId': ?activeWallpaperId,
        'tone': ?tone,
        'fitMode': ?fitMode,
        'motionEnabled': ?motionEnabled,
        'dimOpacity': ?dimOpacity,
        'blurSigma': ?blurSigma,
        'glassOpacity': ?glassOpacity,
      }),
    );
    return _unwrap(res);
  }

  Future<Map<String, dynamic>> renameWallpaper(
    String wallpaperId,
    String name,
  ) async {
    final res = await _client.patch(
      _uri('/api/v1/users/me/wallpapers/$wallpaperId'),
      headers: _headers,
      body: jsonEncode({'name': name}),
    );
    return _unwrap(res);
  }

  Future<Map<String, dynamic>> deleteWallpaper(String wallpaperId) async {
    final res = await _client.delete(
      _uri('/api/v1/users/me/wallpapers/$wallpaperId'),
      headers: _headers,
    );
    return _unwrap(res);
  }

  Future<Map<String, dynamic>> clearWallpapers() async {
    final res = await _client.delete(
      _uri('/api/v1/users/me/wallpapers'),
      headers: _headers,
    );
    return _unwrap(res);
  }
}
