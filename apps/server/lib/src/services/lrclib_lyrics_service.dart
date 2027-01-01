import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/music_models.dart';

class ResolvedLyricsResult {
  const ResolvedLyricsResult({
    required this.lines,
    required this.source,
    required this.isSynced,
  });

  final List<LyricLine> lines;
  final String source; // 'lrclib_synced' | 'lrclib_plain' | 'none'
  final bool isSynced;

  bool get hasLyrics => lines.isNotEmpty;
}

class _CachedLyricsEntry {
  const _CachedLyricsEntry({
    required this.result,
    required this.expiresAt,
  });

  final ResolvedLyricsResult result;
  final DateTime expiresAt;
}

/// Free, zero-API-key synced karaoke lyrics resolver backed by LRCLIB (https://lrclib.net).
///
/// Strategy:
/// 1) Exact match via `/api/get?track_name=...&artist_name=...&duration=...`
/// 2) Fallback fuzzy search via `/api/search?q=...` with sanitized titles
///    (stripping `(Official MV)`, `(Remake)`, `(feat. ...)`, `[Lyrics]`, etc.)
/// 3) Prefers `syncedLyrics` (`[mm:ss.xx]`) matching duration closest; falls back to
///    evenly timed `plainLyrics` so karaoke scrolling always works smoothly.
class LrclibLyricsService {
  LrclibLyricsService({
    http.Client? httpClient,
    this.cacheTtl = const Duration(hours: 6),
    this.timeout = const Duration(seconds: 4),
    this.enabled = true,
  }) : _client = httpClient ?? http.Client();

  final http.Client _client;
  final Duration cacheTtl;
  final Duration timeout;
  final bool enabled;

  final Map<String, _CachedLyricsEntry> _cache = {};

  static const Map<String, String> _headers = {
    'User-Agent': 'DreamMusic/1.0 (https://github.com/dream-music)',
    'Accept': 'application/json',
  };

  /// Strips noisy upload suffixes like `(Official MV)`, `(Remake)`, `(feat. X)`, `[Audio]`
  /// so uploaded personal tracks still match official synced lyrics cleanly.
  static String sanitizeTitle(String raw) {
    var s = raw.trim();
    // Remove file extension if user uploaded without editing title
    s = s.replaceAll(RegExp(r'\.(mp3|wav|m4a|flac|ogg|aac)$', caseSensitive: false), '');
    // Remove bracketed/parenthesized annotations (Official MV, Remake, Live, Lyrics, feat, Remix, etc.)
    s = s.replaceAll(
      RegExp(
        r'[\(\[\{][^)\]\}]*(official|mv|video|audio|lyric|lyrics|remake|remix|cover|live|acoustic|ver\.|version|feat\.?|ft\.?|prod\.?|karaoke|beat|hd|4k|hq)[^)\]\}]*[\)\]\}]',
        caseSensitive: false,
      ),
      ' ',
    );
    // Remove trailing ` - Official MV`, ` | Lyrics`, ` feat. ...`
    s = s.replaceAll(
      RegExp(r'\s*(?:feat\.?|ft\.?)\s+.*$', caseSensitive: false),
      ' ',
    );
    s = s.replaceAll(
      RegExp(r'\s*[-|–—]\s*(official|mv|audio|lyrics?|remake|live).*$', caseSensitive: false),
      ' ',
    );
    return s.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static String sanitizeArtist(String raw) {
    var s = raw.trim();
    if (s.toLowerCase() == 'nghệ sĩ' ||
        s.toLowerCase() == 'unknown' ||
        s.toLowerCase() == 'unknown artist') {
      return '';
    }
    // Keep primary artist if multiple separated by `,` / `ft.` / `x`
    s = s.split(RegExp(r'\s*(?:,|&|feat\.?|ft\.?)\s*', caseSensitive: false)).first.trim();
    return s;
  }

  Future<ResolvedLyricsResult> resolve({
    required String title,
    required String artistName,
    int durationMs = 0,
    bool bypassCache = false,
  }) async {
    if (!enabled) {
      return const ResolvedLyricsResult(lines: [], source: 'none', isSynced: false);
    }
    final cleanTitle = sanitizeTitle(title);
    if (cleanTitle.isEmpty) {
      return const ResolvedLyricsResult(lines: [], source: 'none', isSynced: false);
    }
    final cleanArtist = sanitizeArtist(artistName);
    final cacheKey = '${cleanTitle.toLowerCase()}|${cleanArtist.toLowerCase()}|${durationMs ~/ 5000}';
    final now = DateTime.now().toUtc();

    if (!bypassCache) {
      final cached = _cache[cacheKey];
      if (cached != null && now.isBefore(cached.expiresAt)) {
        return cached.result;
      }
    }

    ResolvedLyricsResult? resolved;

    // 1. Exact lookup via /api/get when artist is available
    if (cleanArtist.isNotEmpty) {
      resolved = await _tryExactGet(
        title: cleanTitle,
        artist: cleanArtist,
        durationMs: durationMs,
      );
    }

    // 2. Fallback fuzzy search via /api/search (title + artist)
    if (resolved == null || !resolved.hasLyrics) {
      final query = cleanArtist.isNotEmpty ? '$cleanTitle $cleanArtist' : cleanTitle;
      resolved = await _trySearch(
        query: query,
        expectedTitle: cleanTitle,
        expectedArtist: cleanArtist,
        durationMs: durationMs,
      );
    }

    // 3. Last-resort title-only search if artist in uploaded file is uploader's displayName (e.g. "Minh Anh")
    if ((resolved == null || !resolved.hasLyrics) && cleanArtist.isNotEmpty) {
      resolved = await _trySearch(
        query: cleanTitle,
        expectedTitle: cleanTitle,
        expectedArtist: '',
        durationMs: durationMs,
      );
    }

    final finalResult =
        resolved ?? const ResolvedLyricsResult(lines: [], source: 'none', isSynced: false);

    // Keep cache bounded
    if (_cache.length > 500) {
      _cache.remove(_cache.keys.first);
    }
    _cache[cacheKey] = _CachedLyricsEntry(
      result: finalResult,
      expiresAt: now.add(finalResult.hasLyrics ? cacheTtl : const Duration(minutes: 30)),
    );
    return finalResult;
  }

  Future<ResolvedLyricsResult?> _tryExactGet({
    required String title,
    required String artist,
    required int durationMs,
  }) async {
    try {
      final params = <String, String>{
        'track_name': title,
        'artist_name': artist,
        if (durationMs > 10000) 'duration': '${(durationMs / 1000).round()}',
      };
      final uri = Uri.https('lrclib.net', '/api/get', params);
      final res = await _client.get(uri, headers: _headers).timeout(timeout);
      if (res.statusCode != 200 || res.body.trim().isEmpty) return null;
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is! Map<String, dynamic>) return null;
      return _parseRecord(decoded, durationMs: durationMs);
    } catch (_) {
      return null;
    }
  }

  Future<ResolvedLyricsResult?> _trySearch({
    required String query,
    required String expectedTitle,
    required String expectedArtist,
    required int durationMs,
  }) async {
    try {
      final uri = Uri.https('lrclib.net', '/api/search', {'q': query});
      final res = await _client.get(uri, headers: _headers).timeout(timeout);
      if (res.statusCode != 200 || res.body.trim().isEmpty) return null;
      final decoded = jsonDecode(utf8.decode(res.bodyBytes));
      if (decoded is! List || decoded.isEmpty) return null;

      final candidates = decoded.whereType<Map<String, dynamic>>().toList();
      if (candidates.isEmpty) return null;

      Map<String, dynamic>? best;
      var bestScore = -1000000;
      final titleLower = expectedTitle.toLowerCase();
      final artistLower = expectedArtist.toLowerCase();
      final targetSec = durationMs > 0 ? (durationMs / 1000).round() : 0;

      for (final item in candidates) {
        if (item['instrumental'] == true) continue;
        final synced = (item['syncedLyrics'] as String? ?? '').trim();
        final plain = (item['plainLyrics'] as String? ?? '').trim();
        if (synced.isEmpty && plain.isEmpty) continue;

        var score = 0;
        if (synced.isNotEmpty) {
          score += 500;
        } else {
          score += 100;
        }

        final recTitle = (item['trackName'] as String? ?? item['name'] as String? ?? '')
            .trim()
            .toLowerCase();
        final recArtist = (item['artistName'] as String? ?? '').trim().toLowerCase();

        if (recTitle == titleLower) {
          score += 220;
        } else if (recTitle.contains(titleLower) || titleLower.contains(recTitle)) {
          score += 110;
        }

        if (artistLower.isNotEmpty) {
          if (recArtist == artistLower) {
            score += 180;
          } else if (recArtist.contains(artistLower) || artistLower.contains(recArtist)) {
            score += 90;
          }
        }

        final recSec = (item['duration'] as num? ?? 0).round();
        if (targetSec > 0 && recSec > 0) {
          final diff = (targetSec - recSec).abs();
          if (diff <= 3) {
            score += 120;
          } else if (diff <= 10) {
            score += 60;
          } else {
            score -= (diff * 2).clamp(0, 180);
          }
        }

        if (score > bestScore) {
          bestScore = score;
          best = item;
        }
      }

      if (best == null) return null;
      return _parseRecord(best, durationMs: durationMs);
    } catch (_) {
      return null;
    }
  }

  ResolvedLyricsResult? _parseRecord(
    Map<String, dynamic> record, {
    required int durationMs,
  }) {
    if (record['instrumental'] == true) return null;
    final synced = (record['syncedLyrics'] as String? ?? '').trim();
    if (synced.isNotEmpty) {
      final parsed = LyricLine.parseLyricsText(synced);
      if (parsed.isNotEmpty) {
        return ResolvedLyricsResult(
          lines: parsed,
          source: 'lrclib_synced',
          isSynced: true,
        );
      }
    }

    final plain = (record['plainLyrics'] as String? ?? '').trim();
    if (plain.isNotEmpty) {
      final rawLines = plain
          .split(RegExp(r'\r?\n'))
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (rawLines.isNotEmpty) {
        final effectiveDur = durationMs > 20000 ? durationMs : (rawLines.length * 4200);
        final startMs = (effectiveDur * 0.06).round();
        final usableMs = (effectiveDur * 0.86).round();
        final stepMs = (usableMs / rawLines.length).round().clamp(2200, 7000);
        final parsed = <LyricLine>[
          for (var i = 0; i < rawLines.length; i++)
            LyricLine(timeMs: startMs + i * stepMs, line: rawLines[i]),
        ];
        return ResolvedLyricsResult(
          lines: parsed,
          source: 'lrclib_plain',
          isSynced: false,
        );
      }
    }
    return null;
  }
}
