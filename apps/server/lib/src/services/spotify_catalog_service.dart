import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/music_models.dart';

class _SpotifyCacheEntry {
  const _SpotifyCacheEntry({
    required this.tracks,
    required this.expiresAt,
  });

  final List<TrackItem> tracks;
  final DateTime expiresAt;
}

/// Fetches track metadata & HD cover artwork from Spotify Web API using the
/// backend-only OAuth2 Client Credentials flow (`client_id` + `client_secret`).
/// Credentials are configured solely in source code / server environment and
/// never exposed to clients.
class SpotifyCatalogService {
  SpotifyCatalogService({
    String? clientId,
    String? clientSecret,
    String defaultMarket = 'VN',
    http.Client? httpClient,
    Duration cacheTtl = const Duration(minutes: 5),
    DateTime Function()? clock,
  })  : _clientId = (clientId ?? '').trim(),
        _clientSecret = (clientSecret ?? '').trim(),
        _defaultMarket = defaultMarket.trim().length == 2
            ? defaultMarket.trim().toUpperCase()
            : 'VN',
        _client = httpClient ?? http.Client(),
        _cacheTtl = cacheTtl,
        _clock = clock ?? DateTime.now;

  final String _clientId;
  final String _clientSecret;
  final String _defaultMarket;
  final http.Client _client;
  final Duration _cacheTtl;
  final DateTime Function() _clock;

  String? _accessToken;
  DateTime? _tokenExpiresAt;
  final Map<String, _SpotifyCacheEntry> _cache = <String, _SpotifyCacheEntry>{};

  static const int _maxCacheEntries = 60;

  bool get isConfigured => _clientId.isNotEmpty && _clientSecret.isNotEmpty;
  String get defaultMarket => _defaultMarket;

  static const Map<String, String> _genreQueryMap = {
    'all': 'V-Pop Vietnam',
    'v-pop': 'V-Pop Vietnam',
    'indie': 'Indie Vietnam',
    'indie-viet': 'Indie Vietnam',
    'rnb-soul': 'R&B Soul',
    'chill-lofi': 'Lofi chill',
    'lofi': 'Lofi chill',
    'hiphop-rap': 'Rap Viet',
    'edm-synth': 'EDM Synthpop',
    'us-uk': 'Pop hits',
    'k-pop': 'K-Pop hits',
    'ballad': 'Ballad Vietnam',
  };

  Future<String?> _getAccessToken({bool forceRefresh = false}) async {
    if (!isConfigured) return null;
    final now = _clock();
    if (!forceRefresh &&
        _accessToken != null &&
        _tokenExpiresAt != null &&
        now.isBefore(_tokenExpiresAt!)) {
      return _accessToken;
    }

    final credentials = base64Encode(utf8.encode('$_clientId:$_clientSecret'));
    final res = await _client
        .post(
          Uri.https('accounts.spotify.com', '/api/token'),
          headers: {
            'Authorization': 'Basic $credentials',
            'Content-Type': 'application/x-www-form-urlencoded',
          },
          body: 'grant_type=client_credentials',
        )
        .timeout(const Duration(seconds: 12));

    if (res.statusCode >= 400) {
      _accessToken = null;
      _tokenExpiresAt = null;
      throw StateError(
        'Spotify Token lỗi HTTP ${res.statusCode}. Kiểm tra lại SPOTIFY_CLIENT_ID / SPOTIFY_CLIENT_SECRET.',
      );
    }

    final decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) {
      throw StateError('Phản hồi Spotify Token không hợp lệ.');
    }
    final token = (decoded['access_token'] as String? ?? '').trim();
    final expiresIn = (decoded['expires_in'] as num? ?? 3600).toInt();
    if (token.isEmpty) {
      throw StateError('Spotify không trả về access_token.');
    }
    _accessToken = token;
    final safeTtlSec = (expiresIn - 60).clamp(60, 7200);
    _tokenExpiresAt = now.add(Duration(seconds: safeTtlSec));
    return token;
  }

  Future<({List<TrackItem> tracks, String? errorMessage})> fetchTracks({
    String query = '',
    String genre = 'all',
    String? market,
    int limit = 10,
  }) async {
    if (!isConfigured) {
      return (
        tracks: const <TrackItem>[],
        errorMessage:
            'Chưa khai báo Spotify Client ID / Client Secret trong source code server.',
      );
    }

    // Spotify Development Mode caps search limit at 10 items per request.
    final safeLimit = limit.clamp(1, 10);
    final cleanGenre = genre.trim().toLowerCase();
    final cleanQuery = query.trim();
    final effectiveQuery = cleanQuery.isNotEmpty
        ? cleanQuery
        : (_genreQueryMap[cleanGenre] ?? 'V-Pop Vietnam');
    final effectiveMarket = (market ?? _defaultMarket).trim().toUpperCase();
    final safeMarket = effectiveMarket.length == 2 ? effectiveMarket : _defaultMarket;

    final cacheKey = '$effectiveQuery|$cleanGenre|$safeMarket|$safeLimit';
    final now = _clock();
    final cached = _cache[cacheKey];
    if (cached != null && now.isBefore(cached.expiresAt)) {
      return (tracks: cached.tracks, errorMessage: null);
    }

    Future<http.Response> runSearch(String token) {
      final uri = Uri.https('api.spotify.com', '/v1/search', {
        'q': effectiveQuery,
        'type': 'track',
        'market': safeMarket,
        'limit': '$safeLimit',
      });
      return _client
          .get(uri, headers: {'Authorization': 'Bearer $token'})
          .timeout(const Duration(seconds: 12));
    }

    try {
      var token = await _getAccessToken();
      if (token == null) {
        return (tracks: const <TrackItem>[], errorMessage: 'Không lấy được token Spotify.');
      }
      var res = await runSearch(token);
      if (res.statusCode == 401) {
        token = await _getAccessToken(forceRefresh: true);
        if (token != null) {
          res = await runSearch(token);
        }
      }
      if (res.statusCode >= 400) {
        return (
          tracks: const <TrackItem>[],
          errorMessage: 'Spotify Search lỗi HTTP ${res.statusCode}.',
        );
      }

      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) {
        return (
          tracks: const <TrackItem>[],
          errorMessage: 'Phản hồi Spotify không hợp lệ.',
        );
      }

      final tracksObj = decoded['tracks'] as Map<String, dynamic>?;
      final rawItems = (tracksObj?['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>();

      final items = <TrackItem>[];
      for (final row in rawItems) {
        final spId = (row['id'] as String? ?? '').trim();
        if (spId.isEmpty) continue;
        final title = (row['name'] as String? ?? 'Spotify Track').trim();
        final artistsRaw = (row['artists'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .toList();
        final artistNames = artistsRaw
            .map((a) => (a['name'] as String? ?? '').trim())
            .where((n) => n.isNotEmpty)
            .join(', ');
        final firstArtistId = artistsRaw.isNotEmpty
            ? (artistsRaw.first['id'] as String? ?? spId)
            : spId;

        final album = row['album'] as Map<String, dynamic>? ?? const {};
        final albumId = (album['id'] as String? ?? spId).trim();
        final albumTitle = (album['name'] as String? ?? 'Spotify').trim();
        final images = (album['images'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .toList();
        final coverUrl = images.isNotEmpty
            ? (images.first['url'] as String? ?? '').trim()
            : '';

        final durationMs = (row['duration_ms'] as num? ?? 180000).toInt();
        final previewUrl = (row['preview_url'] as String? ?? '').trim();
        final extUrls = row['external_urls'] as Map<String, dynamic>? ?? const {};
        final spotifyUrl = (extUrls['spotify'] as String? ??
                'https://open.spotify.com/track/$spId')
            .trim();
        final popularity = (row['popularity'] as num? ?? 0).toInt();

        items.add(
          TrackItem(
            id: 'sp_$spId',
            ownerUserId: 'spotify_catalog',
            title: title,
            artistId: 'art_sp_$firstArtistId',
            artistName: artistNames.isEmpty ? 'Spotify Artist' : artistNames,
            albumId: 'alb_sp_$albumId',
            albumTitle: albumTitle,
            durationMs: durationMs > 0 ? durationMs : 180000,
            originalFilename: 'spotify_$spId.mp3',
            mimeType: 'audio/mpeg',
            visibility: 'public',
            coverUrl: coverUrl,
            genreSlug: cleanGenre.isEmpty || cleanGenre == 'all'
                ? 'v-pop'
                : cleanGenre,
            moodTags: const ['for_you'],
            playCount: popularity,
            isLiked: false,
            isDownloaded: false,
            lyrics: const [],
            sourceType: 'spotify',
            externalStreamUrl: previewUrl,
            externalUrl: spotifyUrl,
          ),
        );
      }

      if (_cache.length >= _maxCacheEntries) {
        _cache.remove(_cache.keys.first);
      }
      _cache[cacheKey] = _SpotifyCacheEntry(
        tracks: items,
        expiresAt: now.add(_cacheTtl),
      );

      return (tracks: items, errorMessage: null);
    } catch (e) {
      return (
        tracks: const <TrackItem>[],
        errorMessage: e.toString().replaceFirst('Bad state: ', ''),
      );
    }
  }
}
