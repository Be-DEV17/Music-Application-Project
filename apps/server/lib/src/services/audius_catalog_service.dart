import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/music_models.dart';

class _AudiusCacheEntry {
  const _AudiusCacheEntry({
    required this.tracks,
    required this.expiresAt,
  });

  final List<TrackItem> tracks;
  final DateTime expiresAt;
}

/// Fetches 100% free full-length streamable tracks from the official Audius Open API
/// (`https://api.audius.co`). Filters out gated/non-streamable tracks so every
/// returned track plays smoothly with HTTP 206 partial-content streaming.
class AudiusCatalogService {
  AudiusCatalogService({
    String appName = 'DreamMusic',
    String? apiKey,
    http.Client? httpClient,
    Duration cacheTtl = const Duration(minutes: 5),
    DateTime Function()? clock,
  })  : _appName = appName.trim().isEmpty ? 'DreamMusic' : appName.trim(),
        _apiKey = (apiKey ?? '').trim(),
        _client = httpClient ?? http.Client(),
        _cacheTtl = cacheTtl,
        _clock = clock ?? DateTime.now;

  final String _appName;
  final String _apiKey;
  final http.Client _client;
  final Duration _cacheTtl;
  final DateTime Function() _clock;
  final Map<String, _AudiusCacheEntry> _cache = <String, _AudiusCacheEntry>{};

  static const int _maxCacheEntries = 60;

  static const Map<String, String> _genreMap = {
    'all': '',
    'trending': '',
    'electronic': 'Electronic',
    'edm-synth': 'Electronic',
    'pop': 'Pop',
    'v-pop': 'Pop',
    'us-uk': 'Pop',
    'hiphop-rap': 'Hip-Hop/Rap',
    'hip-hop': 'Hip-Hop/Rap',
    'lofi': 'Lo-Fi',
    'chill-lofi': 'Lo-Fi',
    'rnb-soul': 'R&B/Soul',
    'indie': 'Alternative',
    'indie-viet': 'Alternative',
  };

  Future<({List<TrackItem> tracks, String? errorMessage})> fetchTracks({
    String query = '',
    String genre = 'all',
    int limit = 15,
  }) async {
    final safeLimit = limit.clamp(1, 30);
    final cleanQuery = query.trim();
    final cleanGenre = genre.trim().toLowerCase();
    final audiusGenre = _genreMap[cleanGenre] ?? '';

    final cacheKey = '$cleanQuery|$audiusGenre|$safeLimit';
    final now = _clock();
    final cached = _cache[cacheKey];
    if (cached != null && now.isBefore(cached.expiresAt)) {
      return (tracks: cached.tracks, errorMessage: null);
    }

    // Request extra items so after filtering out gated tracks we still return a rich list.
    final fetchCount = (safeLimit + 8).clamp(safeLimit, 40);
    final params = <String, String>{
      'app_name': _appName,
      'limit': '$fetchCount',
      if (_apiKey.isNotEmpty) 'api_key': _apiKey,
    };

    late final Uri uri;
    if (cleanQuery.isNotEmpty) {
      params['query'] = cleanQuery;
      uri = Uri.https('api.audius.co', '/v1/tracks/search', params);
    } else {
      if (audiusGenre.isNotEmpty) {
        params['genre'] = audiusGenre;
      }
      uri = Uri.https('api.audius.co', '/v1/tracks/trending', params);
    }

    try {
      final res = await _client.get(uri).timeout(const Duration(seconds: 12));
      if (res.statusCode >= 400) {
        return (
          tracks: const <TrackItem>[],
          errorMessage: 'Audius API lỗi HTTP ${res.statusCode}.',
        );
      }

      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) {
        return (
          tracks: const <TrackItem>[],
          errorMessage: 'Phản hồi Audius không hợp lệ.',
        );
      }

      final rawItems = (decoded['data'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>();

      final items = <TrackItem>[];
      for (final row in rawItems) {
        // Strictly keep full-length publicly streamable tracks (no 403 gated tracks).
        if (row['is_streamable'] == false || row['is_stream_gated'] == true) {
          continue;
        }
        final trackId = (row['id']?.toString() ?? '').trim();
        if (trackId.isEmpty) continue;

        final title = (row['title'] as String? ?? 'Audius Track').trim();
        final user = row['user'] as Map<String, dynamic>? ?? const {};
        final artistId = (user['id']?.toString() ?? trackId).trim();
        final artistName =
            (user['name'] as String? ?? user['handle'] as String? ?? 'Audius Artist')
                .trim();

        final artwork = row['artwork'] as Map<String, dynamic>? ?? const {};
        final coverUrl = (artwork['480x480'] as String? ??
                artwork['1000x1000'] as String? ??
                artwork['150x150'] as String? ??
                '')
            .trim();

        final durationSec = (row['duration'] as num? ?? 180).toInt();
        final playCount = (row['play_count'] as num? ?? 0).toInt();
        final genreLabel = (row['genre'] as String? ?? '').trim();
        final permalink = (row['permalink'] as String? ?? '').trim();

        final streamQuery = <String, String>{
          'app_name': _appName,
          if (_apiKey.isNotEmpty) 'api_key': _apiKey,
        };
        final streamUrl = Uri.https(
          'api.audius.co',
          '/v1/tracks/$trackId/stream',
          streamQuery,
        ).toString();

        items.add(
          TrackItem(
            id: 'aud_$trackId',
            ownerUserId: 'audius_open',
            title: title,
            artistId: 'art_aud_$artistId',
            artistName: artistName.isEmpty ? 'Audius Artist' : artistName,
            albumId: 'alb_aud_$trackId',
            albumTitle: genreLabel.isNotEmpty ? 'Audius • $genreLabel' : 'Audius Full',
            durationMs: durationSec > 0 ? durationSec * 1000 : 180000,
            originalFilename: 'audius_$trackId.mp3',
            mimeType: 'audio/mpeg',
            visibility: 'public',
            coverUrl: coverUrl,
            genreSlug: cleanGenre.isEmpty || cleanGenre == 'all'
                ? 'electronic'
                : cleanGenre,
            moodTags: const ['for_you'],
            playCount: playCount,
            isLiked: false,
            isDownloaded: false,
            lyrics: const [],
            sourceType: 'audius',
            externalStreamUrl: streamUrl,
            externalUrl: permalink.isNotEmpty
                ? 'https://audius.co$permalink'
                : 'https://audius.co',
          ),
        );
        if (items.length >= safeLimit) break;
      }

      if (_cache.length >= _maxCacheEntries) {
        _cache.remove(_cache.keys.first);
      }
      _cache[cacheKey] = _AudiusCacheEntry(
        tracks: items,
        expiresAt: now.add(_cacheTtl),
      );

      return (tracks: items, errorMessage: null);
    } catch (e) {
      return (
        tracks: const <TrackItem>[],
        errorMessage: 'Không thể kết nối Audius API: $e',
      );
    }
  }
}
