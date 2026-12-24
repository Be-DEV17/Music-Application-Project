import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/music_models.dart';

class _ChartCacheEntry {
  const _ChartCacheEntry({
    required this.tracks,
    required this.expiresAt,
  });

  final List<TrackItem> tracks;
  final DateTime expiresAt;
}

/// Fetches mainstream V-Pop, US-UK, K-Pop, Indie, Ballad & Lo-fi tracks with
/// HD cover artwork and playable 30-second MP3/M4A previews from Deezer Public
/// API (`api.deezer.com`) with automatic fallback to Apple iTunes Search API
/// (`itunes.apple.com`). Requires zero API keys and zero premium accounts.
class DeezerItunesCatalogService {
  DeezerItunesCatalogService({
    http.Client? httpClient,
    Duration cacheTtl = const Duration(minutes: 5),
    DateTime Function()? clock,
  })  : _client = httpClient ?? http.Client(),
        _cacheTtl = cacheTtl,
        _clock = clock ?? DateTime.now;

  final http.Client _client;
  final Duration _cacheTtl;
  final DateTime Function() _clock;
  final Map<String, _ChartCacheEntry> _cache = <String, _ChartCacheEntry>{};

  static const int _maxCacheEntries = 60;

  static const Map<String, String> _genreQueryMap = {
    'all': 'Sơn Tùng M-TP',
    'v-pop': 'Sơn Tùng M-TP',
    'indie': 'Vũ. Indie Vietnam',
    'indie-viet': 'Vũ. Cá Hồi Hoang',
    'us-uk': 'Taylor Swift The Weeknd',
    'k-pop': 'NewJeans BTS BLACKPINK',
    'chill-lofi': 'Lofi Chill Beats',
    'lofi': 'Lofi Chill Beats',
    'rnb-soul': 'R&B Soul Vietnam',
    'hiphop-rap': 'Đen Vâu Rap Việt',
    'ballad': 'Hà Anh Tuấn Ballad',
    'edm-synth': 'Alan Walker EDM',
  };

  Future<({List<TrackItem> tracks, String? errorMessage})> fetchTracks({
    String query = '',
    String genre = 'v-pop',
    int limit = 15,
  }) async {
    final safeLimit = limit.clamp(1, 25);
    final cleanGenre = genre.trim().toLowerCase();
    final cleanQuery = query.trim();
    final effectiveQuery = cleanQuery.isNotEmpty
        ? cleanQuery
        : (_genreQueryMap[cleanGenre] ?? 'Sơn Tùng M-TP');

    final cacheKey = '$effectiveQuery|$cleanGenre|$safeLimit';
    final now = _clock();
    final cached = _cache[cacheKey];
    if (cached != null && now.isBefore(cached.expiresAt)) {
      return (tracks: cached.tracks, errorMessage: null);
    }

    // 1. Primary: Deezer Public Search API (direct MP3 with Access-Control-Allow-Origin: *)
    var items = await _fetchFromDeezer(
      query: effectiveQuery,
      genreSlug: cleanGenre.isEmpty || cleanGenre == 'all' ? 'v-pop' : cleanGenre,
      limit: safeLimit,
    );

    // 2. Fallback / Supplement: Apple iTunes Search API (Vietnam storefront, permanent M4A preview URLs)
    if (items.isEmpty) {
      items = await _fetchFromItunes(
        query: effectiveQuery,
        genreSlug: cleanGenre.isEmpty || cleanGenre == 'all' ? 'v-pop' : cleanGenre,
        limit: safeLimit,
      );
    }

    if (items.isNotEmpty) {
      if (_cache.length >= _maxCacheEntries) {
        _cache.remove(_cache.keys.first);
      }
      _cache[cacheKey] = _ChartCacheEntry(
        tracks: items,
        expiresAt: now.add(_cacheTtl),
      );
    }

    return (tracks: items, errorMessage: null);
  }

  Future<List<TrackItem>> _fetchFromDeezer({
    required String query,
    required String genreSlug,
    required int limit,
  }) async {
    try {
      final uri = Uri.https('api.deezer.com', '/search', {
        'q': query,
        'limit': '$limit',
      });
      final res = await _client.get(uri).timeout(const Duration(seconds: 10));
      if (res.statusCode >= 400) return const [];
      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) return const [];
      final rows = (decoded['data'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>();

      final out = <TrackItem>[];
      for (final row in rows) {
        final id = (row['id']?.toString() ?? '').trim();
        final preview = (row['preview'] as String? ?? '').trim();
        if (id.isEmpty || preview.isEmpty) continue;

        final title = (row['title'] as String? ?? 'Track').trim();
        final artist = row['artist'] as Map<String, dynamic>? ?? const {};
        final artistId = (artist['id']?.toString() ?? id).trim();
        final artistName = (artist['name'] as String? ?? 'Artist').trim();
        final album = row['album'] as Map<String, dynamic>? ?? const {};
        final albumId = (album['id']?.toString() ?? id).trim();
        final albumTitle = (album['title'] as String? ?? 'Single').trim();
        final coverUrl = (album['cover_big'] as String? ??
                album['cover_xl'] as String? ??
                album['cover_medium'] as String? ??
                '')
            .trim();
        final durationSec = (row['duration'] as num? ?? 30).toInt();
        final rank = (row['rank'] as num? ?? 0).toInt();
        final link = (row['link'] as String? ?? '').trim();

        out.add(
          TrackItem(
            id: 'dz_$id',
            ownerUserId: 'deezer_chart',
            title: title,
            artistId: 'art_dz_$artistId',
            artistName: artistName,
            albumId: 'alb_dz_$albumId',
            albumTitle: albumTitle,
            durationMs: durationSec > 0 ? durationSec * 1000 : 30000,
            originalFilename: 'deezer_$id.mp3',
            mimeType: 'audio/mpeg',
            visibility: 'public',
            coverUrl: coverUrl,
            genreSlug: genreSlug,
            moodTags: const ['for_you'],
            playCount: rank,
            isLiked: false,
            isDownloaded: false,
            lyrics: const [],
            sourceType: 'deezer',
            externalStreamUrl: preview,
            externalUrl: link,
          ),
        );
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  Future<List<TrackItem>> _fetchFromItunes({
    required String query,
    required String genreSlug,
    required int limit,
  }) async {
    try {
      final uri = Uri.https('itunes.apple.com', '/search', {
        'term': query,
        'media': 'music',
        'entity': 'song',
        'country': 'VN',
        'limit': '$limit',
      });
      final res = await _client.get(uri).timeout(const Duration(seconds: 10));
      if (res.statusCode >= 400) return const [];
      final decoded = jsonDecode(res.body);
      if (decoded is! Map<String, dynamic>) return const [];
      final rows = (decoded['results'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>();

      final out = <TrackItem>[];
      for (final row in rows) {
        final id = (row['trackId']?.toString() ?? '').trim();
        final preview = (row['previewUrl'] as String? ?? '').trim();
        if (id.isEmpty || preview.isEmpty) continue;

        final title = (row['trackName'] as String? ?? 'Track').trim();
        final artistId = (row['artistId']?.toString() ?? id).trim();
        final artistName = (row['artistName'] as String? ?? 'Artist').trim();
        final albumId = (row['collectionId']?.toString() ?? id).trim();
        final albumTitle = (row['collectionName'] as String? ?? 'Single').trim();
        final rawArt = (row['artworkUrl100'] as String? ?? '').trim();
        final coverUrl = rawArt.replaceAll('100x100bb', '600x600bb');
        final durationMs = (row['trackTimeMillis'] as num? ?? 30000).toInt();
        final trackUrl = (row['trackViewUrl'] as String? ?? '').trim();

        out.add(
          TrackItem(
            id: 'it_$id',
            ownerUserId: 'itunes_chart',
            title: title,
            artistId: 'art_it_$artistId',
            artistName: artistName,
            albumId: 'alb_it_$albumId',
            albumTitle: albumTitle,
            durationMs: durationMs > 0 ? durationMs : 30000,
            originalFilename: 'itunes_$id.m4a',
            mimeType: 'audio/mp4',
            visibility: 'public',
            coverUrl: coverUrl,
            genreSlug: genreSlug,
            moodTags: const ['for_you'],
            playCount: 0,
            isLiked: false,
            isDownloaded: false,
            lyrics: const [],
            sourceType: 'itunes',
            externalStreamUrl: preview,
            externalUrl: trackUrl,
          ),
        );
      }
      return out;
    } catch (_) {
      return const [];
    }
  }
}
