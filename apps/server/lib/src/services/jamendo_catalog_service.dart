import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/music_models.dart';

class _JamendoCacheEntry {
  const _JamendoCacheEntry({
    required this.tracks,
    required this.expiresAt,
  });

  final List<TrackItem> tracks;
  final DateTime expiresAt;
}

/// Fetches Creative Commons full-length tracks from Jamendo API v3.0.
class JamendoCatalogService {
  JamendoCatalogService({
    String? initialClientId,
    http.Client? httpClient,
    Duration cacheTtl = const Duration(minutes: 5),
    DateTime Function()? clock,
  })  : _clientId = (initialClientId ?? '').trim(),
        _client = httpClient ?? http.Client(),
        _cacheTtl = cacheTtl,
        _clock = clock ?? DateTime.now;

  String _clientId;
  final http.Client _client;
  final Duration _cacheTtl;
  final DateTime Function() _clock;
  final Map<String, _JamendoCacheEntry> _cache = <String, _JamendoCacheEntry>{};

  static const int _maxCacheEntries = 50;

  bool get isConfigured => _clientId.isNotEmpty;
  String get clientId => _clientId;

  void setClientId(String nextClientId) {
    final trimmed = nextClientId.trim();
    if (_clientId != trimmed) {
      _clientId = trimmed;
      _cache.clear();
    }
  }

  Future<({List<TrackItem> tracks, String? errorMessage})> fetchTracks({
    String query = '',
    String tag = 'all',
    int limit = 20,
    String? overrideClientId,
  }) async {
    final activeId = (overrideClientId ?? _clientId).trim();
    if (activeId.isEmpty) {
      return (
        tracks: const <TrackItem>[],
        errorMessage:
            'Chưa cấu hình Jamendo Client ID. Lấy miễn phí tại developer.jamendo.com.',
      );
    }

    final safeLimit = limit.clamp(1, 50);
    final cleanQuery = query.trim();
    final cleanTag = tag.trim().toLowerCase();
    final cacheKey = '$activeId|$cleanQuery|$cleanTag|$safeLimit';
    final now = _clock();
    final cached = _cache[cacheKey];
    if (cached != null && now.isBefore(cached.expiresAt)) {
      return (tracks: cached.tracks, errorMessage: null);
    }

    final params = <String, String>{
      'client_id': activeId,
      'format': 'json',
      'limit': '$safeLimit',
      'audioformat': 'mp32',
      'imagesize': '300',
      'order': 'popularity_total',
    };
    if (cleanQuery.isNotEmpty) {
      params['search'] = cleanQuery;
    }
    if (cleanTag.isNotEmpty && cleanTag != 'all') {
      params['tags'] = cleanTag;
    }

    final uri = Uri.https('api.jamendo.com', '/v3.0/tracks/', params);
    final res = await _client.get(uri).timeout(const Duration(seconds: 12));
    if (res.statusCode >= 400) {
      return (
        tracks: const <TrackItem>[],
        errorMessage: 'Jamendo API lỗi HTTP ${res.statusCode}.',
      );
    }

    final decoded = jsonDecode(res.body);
    if (decoded is! Map<String, dynamic>) {
      return (
        tracks: const <TrackItem>[],
        errorMessage: 'Phản hồi Jamendo không hợp lệ.',
      );
    }

    final headers = decoded['headers'] as Map<String, dynamic>?;
    final status = headers?['status'] as String? ?? '';
    if (status != 'success') {
      final msg = headers?['error_message'] as String? ?? 'Jamendo Client ID không hợp lệ.';
      return (tracks: const <TrackItem>[], errorMessage: msg);
    }

    final results = (decoded['results'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>();
    final items = results
        .map((row) {
          final id = row['id']?.toString() ?? '';
          final audioUrl = (row['audio'] as String? ?? '').trim();
          final imageUrl = (row['album_image'] as String? ??
                  row['image'] as String? ??
                  '')
              .trim();
          final durationSec = (row['duration'] as num? ?? 0).toInt();
          return TrackItem(
            id: 'jam_$id',
            ownerUserId: 'jamendo_cc',
            title: row['name'] as String? ?? 'Jamendo Track',
            artistId: 'art_jam_${row['artist_id'] ?? id}',
            artistName: row['artist_name'] as String? ?? 'Independent Artist',
            albumId: 'alb_jam_${row['album_id'] ?? id}',
            albumTitle: row['album_name'] as String? ?? 'Jamendo Global',
            durationMs: durationSec > 0 ? durationSec * 1000 : 180000,
            originalFilename: 'jamendo_$id.mp3',
            mimeType: 'audio/mpeg',
            visibility: 'public',
            coverUrl: imageUrl,
            genreSlug: cleanTag == 'all' ? 'global-cc' : cleanTag,
            moodTags: const ['for_you'],
            playCount: 0,
            isLiked: false,
            isDownloaded: false,
            lyrics: const [],
            sourceType: 'jamendo',
            externalStreamUrl: audioUrl,
          );
        })
        .where((t) => t.externalStreamUrl.isNotEmpty)
        .toList();

    if (_cache.length >= _maxCacheEntries) {
      _cache.remove(_cache.keys.first);
    }
    _cache[cacheKey] = _JamendoCacheEntry(
      tracks: items,
      expiresAt: now.add(_cacheTtl),
    );

    return (tracks: items, errorMessage: null);
  }
}
