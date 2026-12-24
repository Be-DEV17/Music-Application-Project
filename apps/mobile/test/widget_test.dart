import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show PointerDeviceKind;
import 'package:dream_music/main.dart';
import 'package:dream_music/models/dream_models.dart';
import 'package:dream_music/screens/search_screen.dart';
import 'package:dream_music/services/dream_api_client.dart';
import 'package:dream_music/services/dream_audio_player.dart';
import 'package:dream_music/services/dream_session_storage.dart';
import 'package:dream_music/state/dream_app_controller.dart';
import 'package:dream_music/theme/dream_theme.dart';
import 'package:dream_music/widgets/profile_wallpaper_card.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

http.Client _buildMockHttpClient({bool failExpiredJwt = false}) {
  var isPlus = false;
  var jamendoConfigured = false;
  var displayName = 'Minh Anh';
  var handle = 'minhanh.mo';
  var avatarUrl = '';
  final List<Map<String, dynamic>> tracks = [];
  final List<Map<String, dynamic>> playlists = [];
  final Set<String> likedIds = {};
  final Set<String> downloadedIds = {};
  final Map<String, int> downloadCounts = {};
  final List<String> recentTrackIds = [];
  final List<Map<String, dynamic>> rooms = [];
  final List<Map<String, dynamic>> sessions = [
    {
      'id': 'ses_current_1',
      'deviceLabel': 'Dream Flutter Client (Current)',
      'revoked': false,
      'expiresAt': '2026-12-31T23:59:59.000Z',
      'createdAt': '2026-12-05T10:00:00.000Z',
    },
  ];

  Map<String, dynamic> userJson() => {
        'id': 'usr_minhanh',
        'email': 'minhanh@dreammusic.app',
        'handle': handle,
        'displayName': displayName,
        'avatarUrl': avatarUrl,
        'stats': {
          'playlistCount': playlists.length,
          'likedTrackCount': likedIds.length,
          'followingCount': 0,
        },
        'subscription': {
          'tier': isPlus ? 'plus' : 'free',
          'badge': 'Dream.plus',
        },
        'settings': {
          'audioQuality': 'auto',
          'sleepTimerMinutes': 0,
        },
      };

  List<Map<String, dynamic>> hydratedTracks() => tracks
      .map((t) => {
            ...t,
            'downloadCount': downloadCounts[t['id']] ?? 0,
            'isLiked': likedIds.contains(t['id']),
            'isDownloaded': downloadedIds.contains(t['id']),
          })
      .toList();

  Map<String, dynamic> hydratePlaylist(Map<String, dynamic> p) {
    final ids = (p['trackIds'] as List<dynamic>? ?? const []);
    final list = hydratedTracks().where((t) => ids.contains(t['id'])).toList();
    return {
      ...p,
      'trackCount': list.length,
      'tracks': list,
    };
  }

  http.Response ok(dynamic data, {int status = 200}) {
    return http.Response(
      jsonEncode({'success': true, 'data': data, 'error': null}),
      status,
      headers: {'content-type': 'application/json; charset=utf-8'},
    );
  }

  return MockClient((request) async {
    final path = request.url.path;
    if (path == '/api/v1/auth/login') {
      return ok({'accessToken': 'mock_jwt', 'refreshToken': 'mock_rf', 'user': userJson()});
    }
    if (path == '/api/v1/auth/refresh') {
      return ok({'accessToken': 'mock_jwt_2', 'refreshToken': 'mock_rf_2', 'user': userJson()});
    }
    if (path == '/api/v1/auth/logout') {
      return ok({'loggedOut': true});
    }
    if (path == '/api/v1/auth/sessions' && request.method == 'GET') {
      return ok({'items': sessions});
    }
    if (path == '/api/v1/auth/sessions' && request.method == 'DELETE') {
      return ok({'revokedAll': true});
    }
    if (path == '/api/v1/users/me/wallpapers' && request.method == 'GET') {
      return ok({
        'settings': {
          'activeWallpaperId': 'none',
          'tone': 'obsidian',
          'fitMode': 'cover',
          'motionEnabled': true,
          'dimOpacity': 0.14,
          'blurSigma': 0.0,
          'glassOpacity': 0.42,
        },
        'items': const [],
      });
    }
    if (path == '/api/v1/users/me/insights') {
      return ok({
        'periodDays': 30,
        'totalPlays': 5,
        'totalMinutes': 18,
        'uniqueTracksCount': tracks.length,
        'topGenre': 'indie-viet',
        'peakHour': 21,
        'peakHourLabel': 'Buổi tối (21h)',
        'likedCount': likedIds.length,
        'downloadedCount': downloadedIds.length,
        'topArtists': [
          {'artistName': 'Minh Anh', 'playCount': 5},
        ],
        'topTracks': tracks,
      });
    }
    if (path == '/api/v1/users/me/password' && request.method == 'PATCH') {
      return ok({'passwordUpdated': true});
    }
    if (path == '/api/v1/users/me' && request.method == 'PATCH') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (body['displayName'] != null) {
        displayName = body['displayName'].toString();
      }
      if (body['handle'] != null) {
        handle = body['handle'].toString();
      }
      if (body['avatarUrl'] != null) {
        avatarUrl = body['avatarUrl'].toString();
      }
      return ok(userJson());
    }
    if (path == '/api/v1/users/me') {
      if (failExpiredJwt &&
          request.headers['authorization'] == 'Bearer expired_jwt') {
        return http.Response(
          jsonEncode({
            'success': false,
            'error': {'code': 'UNAUTHORIZED', 'message': 'Expired'},
          }),
          401,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return ok(userJson());
    }
    if (path == '/api/v1/discover') {
      final mood = request.url.queryParameters['mood'] ?? 'for_you';
      final all = hydratedTracks();
      final recent = recentTrackIds
          .map((id) => all.where((t) => t['id'] == id).firstOrNull)
          .whereType<Map<String, dynamic>>()
          .toList();
      final topDl = all.where((t) => (t['downloadCount'] as int? ?? 0) > 0).toList();
      return ok({
        'moods': [
          {'id': 'for_you', 'label': 'Dành cho bạn', 'active': mood == 'for_you'},
          {'id': 'relax', 'label': 'Thư giãn', 'active': mood == 'relax'},
          {'id': 'focus', 'label': 'Tập trung', 'active': mood == 'focus'},
          {'id': 'energy', 'label': 'Năng lượng', 'active': mood == 'energy'},
        ],
        'heroMix': null,
        'tasteMatches': playlists,
        'featuredTracks': all,
        'recentlyPlayed': recent,
        'recommendedTracks': all,
        'topDownloadedTracks': topDl,
      });
    }
    if (path.startsWith('/api/v1/genres/')) {
      final slug = path.split('/').last;
      return ok({
        'genre': {
          'slug': slug,
          'name': 'Indie Việt',
          'subtitle': 'TỰ DO & MỘNG MƠ',
          'accentColor': '#DDF2A9',
          'indexLabel': '01',
        },
        'tracks': hydratedTracks().where((t) => t['genreSlug'] == slug).toList(),
        'playlists': const [],
      });
    }
    if (path == '/api/v1/genres') {
      return ok({
        'items': [
          {
            'slug': 'indie-viet',
            'name': 'Indie Việt',
            'subtitle': 'TỰ DO & MỘNG MƠ',
            'accentColor': '#DDF2A9',
            'indexLabel': '01',
          },
        ],
      });
    }
    if (path == '/api/v1/search/recent') {
      return ok({'items': const []});
    }
    if (path == '/api/v1/search') {
      return ok({
        'tracks': hydratedTracks(),
        'playlists': playlists,
        'chartTracks': [
          {
            'id': 'dz_2830386932',
            'ownerUserId': 'deezer_chart',
            'isOwner': false,
            'title': 'Đừng Làm Trái Tim Anh Đau',
            'artistName': 'Sơn Tùng M-TP',
            'albumTitle': 'Single',
            'durationMs': 279000,
            'coverUrl': '',
            'genreSlug': 'v-pop',
            'originalFilename': 'deezer_2830386932.mp3',
            'mimeType': 'audio/mpeg',
            'fileSizeBytes': 0,
            'visibility': 'public',
            'isLiked': false,
            'isDownloaded': false,
            'sourceType': 'deezer',
            'externalStreamUrl': 'https://cdnt-preview.dzcdn.net/demo.mp3',
            'externalUrl': 'https://www.deezer.com/track/2830386932',
          },
        ],
        'audiusTracks': [
          {
            'id': 'aud_ZOWv4G4',
            'ownerUserId': 'audius_open',
            'isOwner': false,
            'title': 'Trap Jumpin',
            'artistName': 'RXPHY',
            'albumTitle': 'Audius Full',
            'durationMs': 164000,
            'coverUrl': '',
            'genreSlug': 'electronic',
            'originalFilename': 'audius_ZOWv4G4.mp3',
            'mimeType': 'audio/mpeg',
            'fileSizeBytes': 0,
            'visibility': 'public',
            'isLiked': false,
            'isDownloaded': false,
            'sourceType': 'audius',
            'externalStreamUrl':
                'https://api.audius.co/v1/tracks/ZOWv4G4/stream?app_name=DreamMusic',
            'externalUrl': 'https://audius.co/rxphy/trap-jumpin',
          },
        ],
        'spotifyTracks': [
          {
            'id': 'sp_6rqhFgbbKwnb9MLmUQDhG6',
            'ownerUserId': 'spotify_catalog',
            'isOwner': false,
            'title': 'Nơi Này Có Anh',
            'artistName': 'Sơn Tùng M-TP',
            'albumTitle': 'm-tp M-TP',
            'durationMs': 260000,
            'coverUrl': '',
            'genreSlug': 'v-pop',
            'originalFilename': 'spotify_6rqhFgbbKwnb9MLmUQDhG6.mp3',
            'mimeType': 'audio/mpeg',
            'fileSizeBytes': 0,
            'visibility': 'public',
            'isLiked': false,
            'isDownloaded': false,
            'sourceType': 'spotify',
            'externalStreamUrl': '',
            'externalUrl': 'https://open.spotify.com/track/6rqhFgbbKwnb9MLmUQDhG6',
          },
        ],
        'globalTracks': const <Map<String, dynamic>>[],
      });
    }
    if (path == '/api/v1/catalog/charts' && request.method == 'GET') {
      return ok({
        'configured': true,
        'provider': 'deezer_itunes',
        'items': [
          {
            'id': 'dz_2830386932',
            'ownerUserId': 'deezer_chart',
            'isOwner': false,
            'title': 'Đừng Làm Trái Tim Anh Đau',
            'artistName': 'Sơn Tùng M-TP',
            'albumTitle': 'Single',
            'durationMs': 279000,
            'coverUrl': '',
            'genreSlug': 'v-pop',
            'originalFilename': 'deezer_2830386932.mp3',
            'mimeType': 'audio/mpeg',
            'fileSizeBytes': 0,
            'visibility': 'public',
            'isLiked': false,
            'isDownloaded': false,
            'sourceType': 'deezer',
            'externalStreamUrl': 'https://cdnt-preview.dzcdn.net/demo.mp3',
            'externalUrl': 'https://www.deezer.com/track/2830386932',
          },
        ],
      });
    }
    if (path == '/api/v1/catalog/audius' && request.method == 'GET') {
      return ok({
        'configured': true,
        'provider': 'audius',
        'items': [
          {
            'id': 'aud_ZOWv4G4',
            'ownerUserId': 'audius_open',
            'isOwner': false,
            'title': 'Trap Jumpin',
            'artistName': 'RXPHY',
            'albumTitle': 'Audius Full',
            'durationMs': 164000,
            'coverUrl': '',
            'genreSlug': 'electronic',
            'originalFilename': 'audius_ZOWv4G4.mp3',
            'mimeType': 'audio/mpeg',
            'fileSizeBytes': 0,
            'visibility': 'public',
            'isLiked': false,
            'isDownloaded': false,
            'sourceType': 'audius',
            'externalStreamUrl':
                'https://api.audius.co/v1/tracks/ZOWv4G4/stream?app_name=DreamMusic',
            'externalUrl': 'https://audius.co/rxphy/trap-jumpin',
          },
        ],
      });
    }
    if (path == '/api/v1/catalog/spotify' && request.method == 'GET') {
      return ok({
        'configured': true,
        'provider': 'spotify',
        'market': 'VN',
        'items': [
          {
            'id': 'sp_6rqhFgbbKwnb9MLmUQDhG6',
            'ownerUserId': 'spotify_catalog',
            'isOwner': false,
            'title': 'Nơi Này Có Anh',
            'artistName': 'Sơn Tùng M-TP',
            'albumTitle': 'm-tp M-TP',
            'durationMs': 260000,
            'coverUrl': '',
            'genreSlug': 'v-pop',
            'originalFilename': 'spotify_6rqhFgbbKwnb9MLmUQDhG6.mp3',
            'mimeType': 'audio/mpeg',
            'fileSizeBytes': 0,
            'visibility': 'public',
            'isLiked': false,
            'isDownloaded': false,
            'sourceType': 'spotify',
            'externalStreamUrl': '',
            'externalUrl': 'https://open.spotify.com/track/6rqhFgbbKwnb9MLmUQDhG6',
          },
        ],
      });
    }
    if (path == '/api/v1/catalog/global' && request.method == 'GET') {
      final jamTracks = jamendoConfigured
          ? [
              {
                'id': 'jam_1848357',
                'ownerUserId': 'jamendo_cc',
                'isOwner': false,
                'title': 'mañana será tarde',
                'artistName': 'fankel',
                'albumTitle': 'Jamendo Global',
                'durationMs': 272000,
                'coverUrl': '',
                'genreSlug': 'global-cc',
                'originalFilename': 'jamendo_1848357.mp3',
                'mimeType': 'audio/mpeg',
                'fileSizeBytes': 0,
                'visibility': 'public',
                'isLiked': false,
                'isDownloaded': false,
                'sourceType': 'jamendo',
                'externalStreamUrl': 'https://prod-1.storage.jamendo.com/?trackid=1848357&format=mp32',
              },
            ]
          : <Map<String, dynamic>>[];
      return ok({
        'configured': jamendoConfigured,
        'provider': 'jamendo',
        'items': jamTracks,
      });
    }
    if (path == '/api/v1/catalog/global/config' && request.method == 'POST') {
      jamendoConfigured = true;
      return ok({
        'configured': true,
        'provider': 'jamendo',
        'items': [
          {
            'id': 'jam_1848357',
            'ownerUserId': 'jamendo_cc',
            'isOwner': false,
            'title': 'mañana será tarde',
            'artistName': 'fankel',
            'albumTitle': 'Jamendo Global',
            'durationMs': 272000,
            'coverUrl': '',
            'genreSlug': 'global-cc',
            'originalFilename': 'jamendo_1848357.mp3',
            'mimeType': 'audio/mpeg',
            'fileSizeBytes': 0,
            'visibility': 'public',
            'isLiked': false,
            'isDownloaded': false,
            'sourceType': 'jamendo',
            'externalStreamUrl': 'https://prod-1.storage.jamendo.com/?trackid=1848357&format=mp32',
          },
        ],
      });
    }
    if (path == '/api/v1/tracks/upload' && request.method == 'POST') {
      final seq = tracks.length + 1;
      final created = {
        'id': 'trk_uploaded_$seq',
        'ownerUserId': 'usr_minhanh',
        'isOwner': true,
        'title': seq == 1 ? 'Bài hát của tôi' : 'Bài hát thứ $seq',
        'artistName': 'Minh Anh',
        'albumTitle': 'Tải lên cá nhân',
        'durationMs': 180000,
        'coverUrl': '',
        'genreSlug': 'indie-viet',
        'originalFilename': 'my_song_$seq.mp3',
        'mimeType': 'audio/mpeg',
        'fileSizeBytes': 1024,
        'visibility': 'private',
        'isLiked': false,
        'isDownloaded': false,
      };
      tracks.add(created);
      return ok(created, status: 201);
    }
    if (path == '/api/v1/tracks/mine') {
      return ok({'items': hydratedTracks()});
    }
    if (path.startsWith('/api/v1/tracks/') && request.method == 'PATCH') {
      final id = path.split('/')[4];
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final idx = tracks.indexWhere((t) => t['id'] == id);
      if (idx != -1 && body['visibility'] != null) {
        tracks[idx]['visibility'] = body['visibility'];
      }
      return ok(hydratedTracks()[idx]);
    }
    if (path.startsWith('/api/v1/users/') && path.endsWith('/profile')) {
      return ok({
        'userId': 'usr_minhanh',
        'displayName': displayName,
        'handle': handle,
        'avatarUrl': avatarUrl,
        'planTier': isPlus ? 'plus' : 'free',
        'isSelf': true,
        'publicTrackCount': hydratedTracks().where((t) => t['visibility'] == 'public').length,
        'tracks': hydratedTracks(),
      });
    }
    if (path == '/api/v1/rooms' && request.method == 'GET') {
      return ok({'items': rooms});
    }
    if (path == '/api/v1/rooms' && request.method == 'POST') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final room = <String, dynamic>{
        'id': 'room_mock_1',
        'code': 'DRM101',
        'name': body['name'] ?? 'Phòng nghe Dream',
        'hostUserId': 'usr_minhanh',
        'hostDisplayName': displayName,
        'isActive': true,
        'isJoined': true,
        'isPlaying': false,
        'positionMs': 0,
        'updatedAt': DateTime.now().toUtc().toIso8601String(),
        'memberCount': 1,
        'currentTrack': null,
        'queue': <Map<String, dynamic>>[],
        'availableTracks':
            hydratedTracks().where((t) => t['visibility'] == 'public').toList(),
        'members': [
          {
            'userId': 'usr_minhanh',
            'displayName': displayName,
            'handle': handle,
            'avatarUrl': avatarUrl,
            'isHost': true,
            'publicTrackCount':
                hydratedTracks().where((t) => t['visibility'] == 'public').length,
          },
        ],
        'messages': <Map<String, dynamic>>[],
      };
      rooms
        ..clear()
        ..add(room);
      return ok(room, status: 201);
    }
    if (path == '/api/v1/rooms/join' && request.method == 'POST') {
      return ok(rooms.first);
    }
    if (path.startsWith('/api/v1/rooms/') && path.endsWith('/leave') && request.method == 'POST') {
      rooms.clear();
      return ok({'left': true});
    }
    if (path.startsWith('/api/v1/rooms/') && path.endsWith('/queue') && request.method == 'POST') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final room = rooms.first;
      final t = hydratedTracks().firstWhere((e) => e['id'] == body['trackId']);
      final q = room['queue'] as List<Map<String, dynamic>>;
      if (!q.any((e) => e['id'] == t['id'])) q.add(t);
      room['currentTrack'] ??= t;
      room['availableTracks'] =
          hydratedTracks().where((e) => e['visibility'] == 'public').toList();
      return ok(room);
    }
    if (path.startsWith('/api/v1/rooms/') && path.endsWith('/playback') && request.method == 'POST') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final room = rooms.first;
      if (body['trackId'] != null) {
        final t = hydratedTracks().firstWhere((e) => e['id'] == body['trackId']);
        room['currentTrack'] = t;
        final q = room['queue'] as List<Map<String, dynamic>>;
        if (!q.any((e) => e['id'] == t['id'])) q.add(t);
      }
      if (body['isPlaying'] != null) room['isPlaying'] = body['isPlaying'];
      if (body['positionMs'] != null) room['positionMs'] = body['positionMs'];
      room['availableTracks'] =
          hydratedTracks().where((e) => e['visibility'] == 'public').toList();
      return ok(room);
    }
    if (path.startsWith('/api/v1/rooms/') && path.endsWith('/messages') && request.method == 'POST') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final room = rooms.first;
      (room['messages'] as List<Map<String, dynamic>>).add({
        'id': 'rmsg_1',
        'userId': 'usr_minhanh',
        'displayName': displayName,
        'message': body['message'] ?? '',
        'createdAt': DateTime.now().toUtc().toIso8601String(),
      });
      room['availableTracks'] =
          hydratedTracks().where((e) => e['visibility'] == 'public').toList();
      return ok(room);
    }
    if (path.startsWith('/api/v1/rooms/') && request.method == 'GET') {
      final room = rooms.first;
      room['availableTracks'] =
          hydratedTracks().where((e) => e['visibility'] == 'public').toList();
      return ok(room);
    }
    if (path == '/api/v1/library') {
      return ok({
        'likedCount': likedIds.length,
        'downloadedCount': downloadedIds.length,
        'playlists': playlists.map(hydratePlaylist).toList(),
        'likedTracks': hydratedTracks().where((t) => likedIds.contains(t['id'])).toList(),
        'downloadedTracks':
            hydratedTracks().where((t) => downloadedIds.contains(t['id'])).toList(),
        'artists': const [],
        'albums': const [],
      });
    }
    if (path == '/api/v1/library/likes') {
      return ok({
        'items': hydratedTracks().where((t) => likedIds.contains(t['id'])).toList(),
      });
    }
    if (path.startsWith('/api/v1/library/likes/')) {
      final id = path.split('/').last;
      if (request.method == 'PUT') {
        likedIds.add(id);
      } else {
        likedIds.remove(id);
      }
      return ok({'isLiked': likedIds.contains(id)});
    }
    if (path == '/api/v1/library/downloads') {
      return ok({
        'items': hydratedTracks().where((t) => downloadedIds.contains(t['id'])).toList(),
      });
    }
    if (path.startsWith('/api/v1/library/downloads/') && path.endsWith('/authorize')) {
      final id = path.split('/')[5];
      downloadedIds.add(id);
      return ok({'isDownloaded': true});
    }
    if (path.startsWith('/api/v1/library/downloads/') && request.method == 'DELETE') {
      final id = path.split('/').last;
      downloadedIds.remove(id);
      return ok({'isDownloaded': false});
    }
    if (path == '/api/v1/playlists' && request.method == 'POST') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final created = <String, dynamic>{
        'id': 'pl_custom_1',
        'ownerId': 'usr_minhanh',
        'title': body['title'] ?? 'Playlist mới',
        'description': '',
        'curator': 'Của bạn',
        'badge': '',
        'genreLabel': 'Của bạn',
        'trackCount': 0,
        'coverUrl': '',
        'isDownloaded': false,
        'isEditorial': false,
        'isPublic': true,
        'trackIds': <String>[],
      };
      playlists.insert(0, created);
      return ok(hydratePlaylist(created), status: 201);
    }
    if (path.startsWith('/api/v1/playlists/') && path.endsWith('/tracks') && request.method == 'POST') {
      final plId = path.split('/')[4];
      final pl = playlists.firstWhere((p) => p['id'] == plId);
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final trackId = body['trackId'] as String;
      final ids = (pl['trackIds'] as List<dynamic>);
      if (!ids.contains(trackId)) ids.add(trackId);
      return ok(hydratePlaylist(pl));
    }
    if (path.contains('/tracks/') && path.startsWith('/api/v1/playlists/') && request.method == 'DELETE') {
      final parts = path.split('/');
      final plId = parts[4];
      final trackId = parts[6];
      final pl = playlists.firstWhere((p) => p['id'] == plId);
      (pl['trackIds'] as List<dynamic>).remove(trackId);
      return ok(hydratePlaylist(pl));
    }
    if (path.startsWith('/api/v1/playlists/') && request.method == 'GET') {
      final plId = path.split('/')[4];
      final pl = playlists.firstWhere((p) => p['id'] == plId);
      return ok(hydratePlaylist(pl));
    }
    if (path == '/api/v1/subscriptions/plans') {
      return ok({
        'items': [
          {
            'code': 'dream_plus_yearly',
            'name': 'Dream.plus Năm',
            'priceVnd': 590000,
            'interval': 'year',
            'badge': 'Tiết kiệm 17%',
            'features': ['Lossless FLAC'],
          },
        ],
      });
    }
    if (path == '/api/v1/subscriptions/qr-orders') {
      return ok({
        'id': 'ord_mock_1',
        'planCode': 'dream_plus_yearly',
        'planName': 'Dream.plus Năm',
        'amountVnd': 590000,
        'paymentMethod': 'vietqr',
        'qrPayload': '00020101021238540010A000000727DREAMPLUSORDMOCK1',
        'bankName': 'MB Bank',
        'accountNumber': '088820269999',
        'accountName': 'DREAM MUSIC JSC',
        'transferContent': 'DREAMPLUS ORDMOCK1',
        'status': 'pending',
        'expiresAt': DateTime.now().toUtc().add(const Duration(minutes: 15)).toIso8601String(),
      }, status: 201);
    }
    if (path == '/api/v1/subscriptions/qr-orders/ord_mock_1/confirm') {
      isPlus = true;
      return ok({
        'order': {
          'id': 'ord_mock_1',
          'planCode': 'dream_plus_yearly',
          'planName': 'Dream.plus Năm',
          'amountVnd': 590000,
          'paymentMethod': 'vietqr',
          'qrPayload': '00020101021238540010A000000727DREAMPLUSORDMOCK1',
          'bankName': 'MB Bank',
          'accountNumber': '088820269999',
          'accountName': 'DREAM MUSIC JSC',
          'transferContent': 'DREAMPLUS ORDMOCK1',
          'status': 'paid',
          'expiresAt': DateTime.now().toUtc().add(const Duration(minutes: 15)).toIso8601String(),
        },
        'user': userJson(),
      });
    }
    if (path.endsWith('/stream')) {
      return ok({
        'streamUrl': 'http://localhost:8080/api/v1/tracks/trk_uploaded_1/audio',
        'downloadUrl': 'http://localhost:8080/api/v1/tracks/trk_uploaded_1/download',
        'grantedQuality': isPlus ? 'lossless' : 'high',
      });
    }
    if (path.endsWith('/lyrics')) {
      return ok({
        'lines': [
          {'timeMs': 0, 'line': 'Dòng mở đầu Dream'},
          {'timeMs': 10000, 'line': 'Giai điệu vang lên'},
        ],
      });
    }
    if (path.endsWith('/radio')) {
      return ok({'items': hydratedTracks()});
    }
    return ok({});
  });
}

void main() {
  testWidgets(
      'Dream App auth flow, clean catalog, user track upload, playback, interactive Library, and QR payment',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final api = DreamApiClient(
      baseUrl: 'http://localhost:8080',
      httpClient: _buildMockHttpClient(),
    );
    final controller = DreamAppController(
      api: api,
      audioPlayer: NoopDreamAudioPlayer(),
      sessionStorage: MemoryDreamSessionStorage(),
      autoLoginDemo: false,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(DreamMusicApp(controller: controller));
    await tester.pumpAndSettle();

    // 1. Auth screen appears first -> sign in via demo button
    expect(find.byKey(const Key('auth_demo_login_btn')), findsOneWidget);
    await tester.tap(find.byKey(const Key('auth_demo_login_btn')));
    await tester.pumpAndSettle();

    final discoverScrollable = find
        .descendant(
          of: find.byKey(const Key('discover_scroll_view')),
          matching: find.byType(Scrollable),
        )
        .first;
    Future<void> scrollDiscoverTo(Finder target, {double delta = 260}) async {
      await tester.scrollUntilVisible(
        target,
        delta,
        scrollable: discoverScrollable,
        maxScrolls: 15,
      );
      await tester.pumpAndSettle();
    }

    // 2. Clean Discover screen shows upload CTA at top and zero sample tracks when scrolled
    expect(find.byKey(const Key('discover_upload_cta_btn')), findsOneWidget);
    await scrollDiscoverTo(find.text('Chưa có bài nhạc nào.'));
    expect(find.text('Chưa có bài nhạc nào.'), findsOneWidget);

    // 3. Verify rounded pill nav bar & upload track -> appears + plays
    expect(find.byKey(const Key('rounded_bottom_nav_bar')), findsOneWidget);
    // Navigation bar contains strictly 4 tabs: Khám phá, Tìm kiếm, Thư viện, Cá nhân (no Nghe chung)
    expect(
      find.descendant(
        of: find.byKey(const Key('rounded_bottom_nav_bar')),
        matching: find.text('Nghe chung'),
      ),
      findsNothing,
    );
    final uploaded = await controller.uploadTrackFile(
      bytes: [0x49, 0x44, 0x33, 0x03],
      filename: 'my_song.mp3',
      title: 'Bài hát của tôi',
      artistName: 'Minh Anh',
      albumTitle: 'Tải lên cá nhân',
      genreSlug: 'indie-viet',
      visibility: 'private',
    );
    await tester.pumpAndSettle();
    await scrollDiscoverTo(find.byKey(Key('discover_track_${uploaded.id}')));
    expect(find.byKey(Key('discover_track_${uploaded.id}')), findsOneWidget);

    await tester.tap(find.byKey(Key('discover_track_${uploaded.id}')));
    await tester.pumpAndSettle();
    expect(controller.isPlaying, isTrue);
    // Selecting a song plays cleanly WITHOUT auto-popping FullPlayerSheet
    expect(find.byKey(const Key('full_player_drag_surface')), findsNothing);
    await scrollDiscoverTo(find.byKey(const Key('discover_recent_carousel')), delta: -260);
    expect(find.byKey(const Key('discover_recent_carousel')), findsOneWidget);
    expect(find.byKey(Key('recent_track_${uploaded.id}')), findsOneWidget);
    await scrollDiscoverTo(find.byKey(const Key('discover_genres_list')));
    expect(find.byKey(const Key('discover_genres_list')), findsOneWidget);

    // 3.1 Drag up MiniPlayerBar to open FullPlayerSheet, verify 5-button Shuffle/Repeat + Queue,
    // drag up for Lyrics, drag down to collapse Lyrics, and drag down again to close player
    await tester.drag(find.byKey(const Key('mini_player_drag_zone')), const Offset(0, -100));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('full_player_drag_surface')), findsOneWidget);
    expect(find.byKey(const Key('player_shuffle_btn')), findsOneWidget);
    expect(find.byKey(const Key('player_prev_btn')), findsOneWidget);
    expect(find.byKey(const Key('player_play_pause_btn')), findsOneWidget);
    expect(find.byKey(const Key('player_next_btn')), findsOneWidget);
    expect(find.byKey(const Key('player_repeat_btn')), findsOneWidget);
    expect(find.byIcon(Icons.keyboard_arrow_down_rounded), findsNothing);

    await tester.tap(find.byKey(const Key('player_shuffle_btn')));
    await tester.pumpAndSettle();
    expect(controller.isShuffleEnabled, isTrue);
    await tester.tap(find.byKey(const Key('player_shuffle_btn')));
    await tester.pumpAndSettle();
    expect(controller.isShuffleEnabled, isFalse);

    await tester.tap(find.byKey(const Key('player_repeat_btn')));
    await tester.pumpAndSettle();
    expect(controller.repeatMode, DreamRepeatMode.all);
    await tester.tap(find.byKey(const Key('player_repeat_btn')));
    await tester.pumpAndSettle();
    expect(controller.repeatMode, DreamRepeatMode.one);
    await tester.tap(find.byKey(const Key('player_repeat_btn')));
    await tester.pumpAndSettle();
    expect(controller.repeatMode, DreamRepeatMode.off);

    // Open Up Next Queue sheet
    await tester.tap(find.byKey(const Key('player_queue_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('player_queue_sheet')), findsOneWidget);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    // Drag up to reveal Lyrics
    await tester.drag(find.byKey(const Key('full_player_drag_surface')), const Offset(0, -160));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('expanded_lyrics_view')), findsOneWidget);
    expect(find.text('Dòng mở đầu Dream'), findsOneWidget);

    // Drag down to collapse Lyrics back to track detail
    await tester.drag(find.byKey(const Key('player_drag_handle')), const Offset(0, 150));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('expanded_lyrics_view')), findsNothing);
    expect(find.byKey(const Key('player_shuffle_btn')), findsOneWidget);

    // Drag down again to dismiss FullPlayerSheet
    await tester.drag(find.byKey(const Key('player_drag_handle')), const Offset(0, 240));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('full_player_drag_surface')), findsNothing);

    // 3.2 Open TrackActionSheet via more button
    await scrollDiscoverTo(find.byKey(Key('track_more_${uploaded.id}')).last);
    await tester.tap(find.byKey(Key('track_more_${uploaded.id}')).last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('action_play_next')), findsOneWidget);
    await tester.tap(find.byKey(const Key('action_play_next')));
    await tester.pumpAndSettle();

    // 3a. Open Genre detail sheet on Discover
    await scrollDiscoverTo(find.byKey(const Key('discover_genre_indie-viet')), delta: -260);
    await tester.tap(find.byKey(const Key('discover_genre_indie-viet')));
    await tester.pumpAndSettle();
    expect(find.text('Phát hết'), findsOneWidget);
    await tester.tapAt(const Offset(20, 40));
    await tester.pumpAndSettle();

    // 3b. All API key inputs are hidden from BOTH Discover & Settings -> open Settings & toggle Dark Mode
    expect(find.byKey(const Key('jamendo_client_id_input')), findsNothing);
    await scrollDiscoverTo(find.byKey(const Key('discover_settings_btn')), delta: -260);
    await tester.tap(find.byKey(const Key('discover_settings_btn')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('settings_dark_mode_switch')), findsOneWidget);
    expect(find.byKey(const Key('jamendo_client_id_input')), findsNothing);
    await tester.tap(find.byKey(const Key('settings_dark_mode_switch')));
    await tester.pumpAndSettle();
    expect(controller.isDarkMode, isTrue);

    await tester.pageBack();
    await tester.pumpAndSettle();
    // Deezer/iTunes charts + Audius Full tracks appear automatically in Discover
    await scrollDiscoverTo(find.byKey(const Key('chart_track_dz_2830386932')));
    expect(find.byKey(const Key('chart_track_dz_2830386932')), findsOneWidget);
    await scrollDiscoverTo(find.byKey(const Key('audius_track_aud_ZOWv4G4')));
    expect(find.byKey(const Key('audius_track_aud_ZOWv4G4')), findsOneWidget);
    await tester.tap(find.byKey(const Key('audius_track_aud_ZOWv4G4')));
    await tester.pumpAndSettle();
    expect(
      controller.currentStreamUrl,
      'https://api.audius.co/v1/tracks/ZOWv4G4/stream?app_name=DreamMusic',
    );
    expect(find.byKey(const Key('full_player_drag_surface')), findsNothing);

    // 4. Library tab -> switching tabs keeps tab widgets alive without destroying scroll state
    final epochsBeforeTabSwitch = List<int>.from(controller.tabRefreshEpochs);
    await tester.tap(find.text('Thư viện').last);
    await tester.pumpAndSettle();
    expect(controller.tabRefreshEpochs, epochsBeforeTabSwitch);
    expect(find.byKey(Key('uploaded_track_${uploaded.id}')), findsOneWidget);

    // 4b. Search tab regression: typing query -> switch away -> return restores initial Search UI
    await tester.tap(find.text('Tìm kiếm').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('search_input_field')), 'bài hát');
    await tester.pumpAndSettle();
    expect(find.text('Kết quả tìm kiếm'), findsOneWidget);
    expect(find.byKey(const Key('chart_search_dz_2830386932')), findsOneWidget);
    expect(find.byKey(const Key('audius_search_aud_ZOWv4G4')), findsOneWidget);
    expect(find.byKey(const Key('spotify_search_sp_6rqhFgbbKwnb9MLmUQDhG6')), findsOneWidget);
    await tester.tap(find.text('Thư viện').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tìm kiếm').last);
    await tester.pumpAndSettle();
    expect(find.text('Tìm kiếm gần đây'), findsOneWidget);
    expect(find.text('Kết quả tìm kiếm'), findsNothing);
    expect(controller.searchQuery, isEmpty);

    await tester.tap(find.text('Thư viện').last);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('create_playlist_btn')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('create_playlist_input')), 'Đêm mưa Sài Gòn');
    await tester.tap(find.byKey(const Key('create_playlist_confirm')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('playlist_row_pl_custom_1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('playlist_add_track_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thêm').first);
    await tester.pumpAndSettle();
    expect(find.byKey(Key('playlist_track_${uploaded.id}')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // 5. Profile tab -> Profile Public/Private track toggle -> Listen Together room -> Dream.plus QR -> Account & Security -> Logout
    await tester.tap(find.text('Cá nhân').last);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('header_logout_btn')), findsOneWidget);
    expect(find.byKey(const Key('logout_btn')), findsOneWidget);
    expect(find.byKey(const Key('profile_profile_tracks_card')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('open_wrapped_btn')));
    await tester.tap(find.byKey(const Key('open_wrapped_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('wrapped_total_minutes')), findsOneWidget);
    expect(find.text('18 phút'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(Key('profile_visibility_toggle_${uploaded.id}')));
    await tester.tap(find.byKey(Key('profile_visibility_toggle_${uploaded.id}')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Công khai: 1'), findsOneWidget);

    // 5b. Open Nghe cùng nhau (Nhóm) from inside Cá nhân (Profile)
    await tester.ensureVisible(find.byKey(const Key('profile_wallpaper_row')));
    expect(find.byKey(const Key('profile_wallpaper_row')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('profile_listen_together_row')));
    await tester.tap(find.byKey(const Key('profile_listen_together_row')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('create_room_btn')));
    await tester.tap(find.byKey(const Key('create_room_btn')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('create_room_name_input')), 'Chill tối nay');
    await tester.tap(find.byKey(const Key('create_room_confirm_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Chill tối nay'), findsOneWidget);
    expect(find.text('Mã: DRM101'), findsOneWidget);
    expect(find.byKey(const Key('room_invite_code_card')), findsOneWidget);
    await tester.tap(find.byKey(const Key('share_room_code_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('share_room_sheet')), findsOneWidget);
    await tester.tap(find.byKey(const Key('copy_room_invite_btn')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('room_subtab_2')));
    await tester.tap(find.byKey(const Key('room_subtab_2')));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('room_profile_room_play_${uploaded.id}')), findsOneWidget);
    await tester.ensureVisible(find.byKey(Key('room_profile_room_play_${uploaded.id}')));
    await tester.tap(find.byKey(Key('room_profile_room_play_${uploaded.id}')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('room_subtab_0')));
    await tester.tap(find.byKey(const Key('room_subtab_0')));
    await tester.pumpAndSettle(const Duration(seconds: 3));
    await tester.drag(find.byType(SingleChildScrollView).last, const Offset(0, -450));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('room_chat_input')), 'Cùng chill nhé!');
    await tester.tap(find.byKey(const Key('room_chat_send_btn')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Cùng chill nhé!'), findsOneWidget);

    // Regression: switching tracks on Discover while in a room stays on the new track
    final secondTrack = await controller.uploadTrackFile(
      bytes: [0x49, 0x44, 0x33, 0x03],
      filename: 'second_song.mp3',
      title: 'Bài hát thứ 2',
      artistName: 'Minh Anh',
      albumTitle: 'Tải lên cá nhân',
      genreSlug: 'indie-viet',
      visibility: 'private',
    );
    await tester.tap(find.byKey(const Key('listen_together_back_btn')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('rounded_bottom_nav_bar')),
        matching: find.byIcon(Icons.home_outlined),
      ),
    );
    await tester.pumpAndSettle();
    await scrollDiscoverTo(find.byKey(Key('discover_track_${secondTrack.id}')), delta: -260);
    await tester.tap(find.byKey(Key('discover_track_${secondTrack.id}')));
    await tester.pumpAndSettle();
    if (find.byKey(const Key('full_player_minimize_btn')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const Key('full_player_minimize_btn')));
      await tester.pumpAndSettle();
    }
    await controller.syncActiveRoom();
    await tester.pumpAndSettle();
    expect(controller.currentTrack?.id, secondTrack.id);
    expect(controller.isSyncingWithRoom, isFalse);

    // Return to Nghe chung via Cá nhân -> explicit sync resumes room track, then leave room
    await tester.tap(
      find.descendant(
        of: find.byKey(const Key('rounded_bottom_nav_bar')),
        matching: find.byIcon(Icons.person_outline_rounded),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('profile_wallpaper_row')));
    expect(find.byKey(const Key('profile_wallpaper_row')), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('profile_listen_together_row')));
    await tester.tap(find.byKey(const Key('profile_listen_together_row')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('sync_room_btn')));
    await tester.tap(find.byKey(const Key('sync_room_btn')));
    await tester.pumpAndSettle();
    expect(controller.currentTrack?.id, uploaded.id);
    expect(controller.isSyncingWithRoom, isTrue);

    // Toggling secondTrack to Public inside room automatically adds it to room queue & public pool
    await tester.ensureVisible(find.byKey(const Key('room_subtab_2')));
    await tester.tap(find.byKey(const Key('room_subtab_2')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(
      find.byKey(Key('room_profile_visibility_toggle_${secondTrack.id}')),
    );
    await tester.tap(
      find.byKey(Key('room_profile_visibility_toggle_${secondTrack.id}')),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('room_subtab_0')));
    await tester.tap(find.byKey(const Key('room_subtab_0')));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('room_queue_track_${secondTrack.id}')), findsOneWidget);
    expect(find.byKey(Key('room_public_pool_${secondTrack.id}')), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('leave_room_btn')));
    await tester.tap(find.byKey(const Key('leave_room_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('create_room_btn')), findsOneWidget);

    // Return to Cá nhân for Dream.plus QR & Account & Security & Logout
    await tester.tap(find.byKey(const Key('listen_together_back_btn')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('upgrade_plus_btn')));
    await tester.tap(find.byKey(const Key('upgrade_plus_btn')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('generate_qr_order_btn')));
    await tester.tap(find.byKey(const Key('generate_qr_order_btn')));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('confirm_qr_payment_btn')));
    await tester.tap(find.byKey(const Key('confirm_qr_payment_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('qr_done_back_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Đã kích hoạt Plus ✓'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('account_security_row')));
    await tester.tap(find.byKey(const Key('account_security_row')));
    await tester.pumpAndSettle();
    expect(find.text('Tài khoản & bảo mật'), findsOneWidget);
    expect(find.text('Dream Flutter Client (Current)'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('account_display_name_input')),
      'Minh Anh Pro',
    );
    await tester.ensureVisible(find.byKey(const Key('save_profile_btn')));
    await tester.tap(find.byKey(const Key('save_profile_btn')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('current_password_input')));
    await tester.enterText(
      find.byKey(const Key('current_password_input')),
      'dream1234',
    );
    await tester.enterText(
      find.byKey(const Key('new_password_input')),
      'dream5678',
    );
    await tester.enterText(
      find.byKey(const Key('confirm_password_input')),
      'dream5678',
    );
    await tester.ensureVisible(find.byKey(const Key('change_password_btn')));
    await tester.tap(find.byKey(const Key('change_password_btn')));
    await tester.pumpAndSettle();

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Minh Anh Pro'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('logout_btn')));
    await tester.tap(find.byKey(const Key('logout_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('auth_demo_login_btn')), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('DreamAppController restores session with refresh rotation, isolates position ticks, and triggers sleep timer', () async {
    final storage = MemoryDreamSessionStorage();
    await storage.saveDarkMode(true);
    await storage.saveBaseUrl('http://192.168.1.50:8080');
    await storage.saveTokens(accessToken: 'expired_jwt', refreshToken: 'valid_rf');

    final api = DreamApiClient(
      baseUrl: 'http://localhost:8080',
      httpClient: _buildMockHttpClient(failExpiredJwt: true),
    );

    final posStreamCtrl = StreamController<Duration>.broadcast();
    var pauseCount = 0;
    final fakePlayer = _TestAudioPlayer(
      positionStream: posStreamCtrl.stream,
      onPause: () => pauseCount++,
    );

    final controller = DreamAppController(
      api: api,
      audioPlayer: fakePlayer,
      sessionStorage: storage,
    );
    addTearDown(() async {
      await posStreamCtrl.close();
      controller.dispose();
    });

    await controller.initialize();
    expect(controller.isAuthenticated, isTrue);
    expect(controller.isDarkMode, isTrue);
    expect(api.baseUrl, 'http://192.168.1.50:8080');
    expect(api.accessToken, 'mock_jwt_2');
    expect((await storage.readTokens()).refreshToken, 'mock_rf_2');

    // Wait for background lazy-load (_loadSecondaryWorkspace) to finish before counting tick rebuilds
    await Future<void>.delayed(const Duration(milliseconds: 25));

    // Position updates go to positionMsNotifier without rebuilding the whole controller
    var controllerNotifications = 0;
    controller.addListener(() => controllerNotifications++);
    posStreamCtrl.add(const Duration(seconds: 12));
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(controller.positionMs, 12000);
    expect(controllerNotifications, 0);

    // Real Sleep Timer countdown pauses playback when expired
    controller.isPlaying = true;
    controller.sleepTimerDurationOverride = const Duration(milliseconds: 40);
    await controller.updateSleepTimer(15);
    await Future<void>.delayed(const Duration(milliseconds: 90));
    expect(controller.isPlaying, isFalse);
    expect(pauseCount, 1);
  });

  test('DreamAppController Shuffle, Repeat modes, completedStream auto-advance, and smart skipPrevious', () async {
    final storage = MemoryDreamSessionStorage();
    await storage.saveShuffleEnabled(true);
    await storage.saveRepeatMode('all');

    final api = DreamApiClient(
      baseUrl: 'http://localhost:8080',
      httpClient: _buildMockHttpClient(),
    );
    final player = NoopDreamAudioPlayer();
    final controller = DreamAppController(
      api: api,
      audioPlayer: player,
      sessionStorage: storage,
    );
    addTearDown(controller.dispose);

    await controller.initialize();
    expect(controller.isShuffleEnabled, isTrue);
    expect(controller.repeatMode, DreamRepeatMode.all);

    const t1 = DreamTrack(
      id: 'trk_1',
      title: 'Track One',
      artistName: 'Artist A',
      albumTitle: 'Album',
      durationMs: 180000,
      coverUrl: '',
      genreSlug: 'indie-viet',
      isLiked: false,
      isDownloaded: false,
    );
    const t2 = DreamTrack(
      id: 'trk_2',
      title: 'Track Two',
      artistName: 'Artist B',
      albumTitle: 'Album',
      durationMs: 180000,
      coverUrl: '',
      genreSlug: 'indie-viet',
      isLiked: false,
      isDownloaded: false,
    );
    const t3 = DreamTrack(
      id: 'trk_3',
      title: 'Track Three',
      artistName: 'Artist C',
      albumTitle: 'Album',
      durationMs: 180000,
      coverUrl: '',
      genreSlug: 'indie-viet',
      isLiked: false,
      isDownloaded: false,
    );

    // Disable shuffle -> original order restored cleanly
    await controller.playTrack(t1, newQueue: const [t1, t2, t3]);
    expect(controller.queue.first.id, 'trk_1');
    await controller.toggleShuffle();
    expect(controller.isShuffleEnabled, isFalse);
    expect(controller.queue.map((t) => t.id).toList(), ['trk_1', 'trk_2', 'trk_3']);

    // Repeat All wraps from last track back to first on completion
    await controller.playTrack(t3);
    player.emitCompleted();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(controller.currentTrack?.id, 'trk_1');

    // Repeat One stays on same track and seeks to 0 on completion
    await controller.cycleRepeatMode(); // all -> one
    expect(controller.repeatMode, DreamRepeatMode.one);
    controller.positionMs = 95000;
    player.emitCompleted();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(controller.currentTrack?.id, 'trk_1');
    expect(controller.positionMs, 0);

    // Repeat Off stops at end of queue
    await controller.cycleRepeatMode(); // one -> off
    expect(controller.repeatMode, DreamRepeatMode.off);
    await controller.playTrack(t3);
    player.emitCompleted();
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(controller.currentTrack?.id, 'trk_3');
    expect(controller.isPlaying, isFalse);

    // Smart skipPrevious: >3s seeks to 0, <=3s moves to previous track
    await controller.playTrack(t2);
    controller.positionMs = 12000;
    await controller.skipPrevious();
    expect(controller.currentTrack?.id, 'trk_2');
    expect(controller.positionMs, 0);
    await controller.skipPrevious();
    expect(controller.currentTrack?.id, 'trk_1');
  });

  test('DreamApiClient resolves relative URLs, upgrades same-host HTTP to HTTPS, and detects insecure public HTTP', () async {
    final httpsClient = DreamApiClient(
      baseUrl: 'https://music.dream.vn/',
      httpClient: MockClient((req) async {
        if (req.url.path == '/health') {
          return http.Response(
            jsonEncode({'success': true, 'data': {'status': 'ok'}}),
            200,
            headers: {'content-type': 'application/json'},
          );
        }
        return http.Response('Not found', 404);
      }),
    );
    expect(httpsClient.baseUrl, 'https://music.dream.vn');
    expect(
      DreamApiClient.normalizeServerUrl('demo.trycloudflare.com/'),
      'https://demo.trycloudflare.com',
    );
    expect(
      DreamApiClient.normalizeServerUrl('localhost:8080/'),
      'http://localhost:8080',
    );
    final health = await httpsClient.checkServerHealth('demo.trycloudflare.com/');
    expect(health.ok, isTrue);
    expect(health.normalizedUrl, 'https://demo.trycloudflare.com');
    expect(
      httpsClient.resolveMediaUrl('/api/v1/tracks/trk_1/cover'),
      'https://music.dream.vn/api/v1/tracks/trk_1/cover',
    );
    expect(
      httpsClient.resolveMediaUrl('http://music.dream.vn:8080/api/v1/tracks/trk_1/audio'),
      'https://music.dream.vn/api/v1/tracks/trk_1/audio',
    );
    expect(DreamApiClient.isInsecurePublicHttp('http://music.dream.vn'), isTrue);
    expect(DreamApiClient.isInsecurePublicHttp('https://music.dream.vn'), isFalse);
    expect(DreamApiClient.isInsecurePublicHttp('http://localhost:8080'), isFalse);
    expect(DreamApiClient.isInsecurePublicHttp('http://192.168.1.10:8080'), isFalse);
  });

  test('DreamAppController persists custom uploaded wallpapers and ATK glass tuning', () async {
    final storage = MemoryDreamSessionStorage();
    final api = DreamApiClient(baseUrl: 'http://localhost:8080', httpClient: _buildMockHttpClient());
    final controller = DreamAppController(
      api: api,
      audioPlayer: NoopDreamAudioPlayer(),
      sessionStorage: storage,
    );

    expect(controller.isWallpaperActive, isFalse);

    final err = await controller.addCustomWallpaper(
      name: 'sunset_field.jpg',
      bytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]),
    );
    expect(err, isNull);
    expect(controller.isWallpaperActive, isTrue);
    expect(controller.customWallpapers.length, 1);
    final firstId = controller.activeCustomWallpaper!.id;
    expect(controller.activeCustomWallpaper?.name, 'sunset_field');

    // Update: Rename custom wallpaper + tune ATK glass settings
    await controller.renameCustomWallpaper(firstId, 'Hoàng hôn cánh đồng');
    expect(controller.activeCustomWallpaper?.name, 'Hoàng hôn cánh đồng');

    await controller.setWallpaperTone('warm');
    await controller.setWallpaperDim(0.22);
    await controller.setWallpaperBlur(4.0);
    await controller.setWallpaperGlass(0.38);

    // Add a second custom wallpaper
    await controller.addCustomWallpaper(
      name: 'atk_silver.jpg',
      bytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE1, 0x00, 0x11]),
    );
    expect(controller.customWallpapers.length, 2);
    final secondId = controller.activeCustomWallpaper!.id;

    // Reload from storage into a brand new controller instance (Read persisted CRUD state)
    final restored = DreamAppController(
      api: api,
      audioPlayer: NoopDreamAudioPlayer(),
      sessionStorage: storage,
    );
    await restored.initialize();
    expect(restored.isWallpaperActive, isTrue);
    expect(restored.customWallpapers.length, 2);
    expect(
      restored.customWallpapers.any((w) => w.name == 'Hoàng hôn cánh đồng'),
      isTrue,
    );
    expect(restored.wallpaperTone, 'warm');
    expect(restored.wallpaperDim, closeTo(0.22, 0.001));
    expect(restored.wallpaperBlur, closeTo(4.0, 0.01));
    expect(restored.wallpaperGlass, closeTo(0.38, 0.001));

    // Delete single active wallpaper -> falls back cleanly to remaining wallpaper
    await restored.removeCustomWallpaper(secondId);
    expect(restored.customWallpapers.length, 1);
    expect(restored.wallpaperId, firstId);

    // Clear all uploaded wallpapers -> resets back to default ('none')
    await restored.clearAllCustomWallpapers();
    expect(restored.customWallpapers, isEmpty);
    expect(restored.isWallpaperActive, isFalse);
    expect(restored.wallpaperId, 'none');

    // Video background preset (Tipsy Goddess 1080p): Static/Live toggle + Fill/Fit + persistence
    await restored.selectWallpaper(DreamAppController.presetTipsyGoddessId);
    expect(restored.isWallpaperActive, isTrue);
    expect(restored.isVideoPresetActive, isTrue);
    expect(restored.isCurrentWallpaperVideo, isTrue);
    expect(restored.wallpaperMotionEnabled, isTrue);
    expect(restored.wallpaperFit, 'cover');

    await restored.setWallpaperMotionEnabled(false); // Switch to Static mode
    await restored.setWallpaperFit('fill'); // Fill stretch mode
    expect(restored.wallpaperMotionEnabled, isFalse);
    expect(restored.wallpaperFit, 'fill');

    final restoredVideo = DreamAppController(
      api: api,
      audioPlayer: NoopDreamAudioPlayer(),
      sessionStorage: storage,
    );
    await restoredVideo.initialize();
    expect(restoredVideo.isVideoPresetActive, isTrue);
    expect(restoredVideo.wallpaperMotionEnabled, isFalse);
    expect(restoredVideo.wallpaperFit, 'fill');

    // Custom uploaded video CRUD (Create -> Rename -> Delete)
    final vidErr = await restoredVideo.addCustomVideoWallpaper(
      name: 'my_loop.mp4',
      bytes: Uint8List.fromList([0x00, 0x00, 0x00, 0x18, 0x66, 0x74, 0x79, 0x70]),
    );
    expect(vidErr, isNull);
    expect(restoredVideo.isCurrentWallpaperVideo, isTrue);
    expect(restoredVideo.wallpaperMotionEnabled, isTrue);
    final customVidId = restoredVideo.activeCustomWallpaper!.id;
    await restoredVideo.renameCustomWallpaper(customVidId, 'Nền Anime Động');
    expect(restoredVideo.activeCustomWallpaper?.name, 'Nền Anime Động');
    await restoredVideo.removeCustomWallpaper(customVidId);
    expect(restoredVideo.customWallpapers, isEmpty);

    controller.dispose();
    restored.dispose();
    restoredVideo.dispose();
  });

  test('Per-account wallpaper isolation keeps AuthScreen clean and prevents cross-user overlap', () async {
    final storage = MemoryDreamSessionStorage();
    final apiA = DreamApiClient(
      baseUrl: 'http://localhost:8080',
      httpClient: MockClient((req) async => http.Response('Not found', 404)),
    );
    final controller = DreamAppController(
      api: apiA,
      audioPlayer: NoopDreamAudioPlayer(),
      sessionStorage: storage,
    );

    DreamUser makeUser(String id, String name) => DreamUser(
          id: id,
          email: '$id@dreammusic.app',
          handle: id,
          displayName: name,
          avatarUrl: '',
          playlistCount: 0,
          likedTrackCount: 0,
          followingCount: 0,
          planTier: 'free',
          audioQuality: 'auto',
          sleepTimerMinutes: 0,
        );

    // 1. User A logs in and sets a personal wallpaper + tone
    controller.user = makeUser('usr_alice', 'Alice');
    await controller.addCustomWallpaper(
      name: 'alice_bg.jpg',
      bytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x01]),
    );
    await controller.setWallpaperTone('warm');
    final aliceWpId = controller.wallpaperId;
    expect(controller.isWallpaperActive, isTrue);
    expect(controller.activeCustomWallpaper?.name, 'alice_bg');

    // 2. User A logs out -> memory cleared, AuthScreen has NO background
    await controller.logout();
    expect(controller.isAuthenticated, isFalse);
    expect(controller.isWallpaperActive, isFalse);
    expect(controller.wallpaperId, 'none');
    expect(controller.customWallpapers, isEmpty);

    // 3. User B logs in on the SAME device -> starts clean with zero leak from User A
    controller.user = makeUser('usr_bob', 'Bob');
    await controller.selectWallpaper('none');
    // Simulate workspace restore for Bob (reads Bob's own namespace)
    final bobCtrl = DreamAppController(
      api: apiA,
      audioPlayer: NoopDreamAudioPlayer(),
      sessionStorage: storage,
    );
    bobCtrl.user = makeUser('usr_bob', 'Bob');
    await bobCtrl.addCustomWallpaper(
      name: 'bob_bg.jpg',
      bytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE1, 0x02]),
    );
    await bobCtrl.setWallpaperTone('violet');
    final bobWpId = bobCtrl.wallpaperId;
    expect(bobCtrl.activeCustomWallpaper?.name, 'bob_bg');
    expect(bobWpId, isNot(aliceWpId));

    // 4. Verify Alice's stored wallpaper was NEVER overwritten by Bob
    final aliceSavedRaw = await storage.readWallpaperConfigJson(userId: 'usr_alice');
    final bobSavedRaw = await storage.readWallpaperConfigJson(userId: 'usr_bob');
    expect(aliceSavedRaw, isNotNull);
    expect(bobSavedRaw, isNotNull);
    expect(aliceSavedRaw!, contains('alice_bg'));
    expect(aliceSavedRaw, isNot(contains('bob_bg')));
    expect(bobSavedRaw!, contains('bob_bg'));
    expect(bobSavedRaw, isNot(contains('alice_bg')));

    controller.dispose();
    bobCtrl.dispose();
  });

  testWidgets('Desktop mouse drag smoothly scrolls wallpaper gallery horizontally', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = DreamAppController(
      api: DreamApiClient(
        baseUrl: 'http://localhost:8080',
        httpClient: MockClient((req) async => http.Response('Not found', 404)),
      ),
      audioPlayer: NoopDreamAudioPlayer(),
      sessionStorage: MemoryDreamSessionStorage(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        scrollBehavior: const DreamScrollBehavior(),
        theme: buildDreamTheme(isDark: false),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: ProfileWallpaperCard(controller: controller),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final listFinder = find.byKey(const Key('wallpaper_gallery_list'));
    expect(listFinder, findsOneWidget);
    // On mobile width (420px), horizontal scrollbar & floating arrow buttons are hidden
    expect(find.byKey(const Key('wallpaper_scroll_right_btn')), findsNothing);
    expect(find.byType(Scrollbar), findsNothing);

    final scrollable = tester.state<ScrollableState>(
      find.descendant(of: listFinder, matching: find.byType(Scrollable)),
    );
    expect(scrollable.position.pixels, 0.0);
    expect(scrollable.position.maxScrollExtent, greaterThan(0.0));

    // Simulate real Desktop mouse drag horizontally from right to left
    final center = tester.getCenter(listFinder);
    final gesture = await tester.startGesture(
      center,
      kind: PointerDeviceKind.mouse,
    );
    await gesture.moveBy(const Offset(-40, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(const Offset(-80, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(const Offset(-80, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.up();
    await tester.pumpAndSettle();

    expect(scrollable.position.pixels, greaterThan(50.0));
  });

  testWidgets('Glass opacity supports 10% minimum and SearchScreen toggles category visibility', (tester) async {
    final storage = MemoryDreamSessionStorage();
    final controller = DreamAppController(
      api: DreamApiClient(
        baseUrl: 'http://localhost:8080',
        httpClient: MockClient((req) async => http.Response('Not found', 404)),
      ),
      audioPlayer: NoopDreamAudioPlayer(),
      sessionStorage: storage,
    );
    controller.genres = const [
      DreamGenre(
        slug: 'indie',
        name: 'Indie Việt',
        subtitle: 'TỰ DO & MỘNG MƠ',
        accentColor: '#6D28D9',
        indexLabel: '01',
      ),
    ];
    addTearDown(controller.dispose);

    // 1. Verify glass opacity can go down to 10% (0.10) instead of clamping at 22%
    await controller.setWallpaperGlass(0.10);
    expect(controller.wallpaperGlass, closeTo(0.10, 0.001));
    await controller.setWallpaperGlass(0.02);
    expect(controller.wallpaperGlass, closeTo(0.10, 0.001));

    // 2. Verify SearchScreen category toggle hides & restores categories
    await tester.pumpWidget(
      AnimatedBuilder(
        animation: controller,
        builder: (context, _) => MaterialApp(
          theme: buildDreamTheme(isDark: true),
          home: Scaffold(body: SearchScreen(controller: controller)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Ẩn danh mục'), findsOneWidget);
    expect(controller.hideSearchCategories, isFalse);

    await tester.tap(find.byKey(const Key('toggle_search_categories_btn')));
    await tester.pumpAndSettle();

    expect(controller.hideSearchCategories, isTrue);
    expect(find.text('Hiện danh mục'), findsOneWidget);

    await tester.tap(find.byKey(const Key('toggle_search_categories_btn')));
    await tester.pumpAndSettle();

    expect(controller.hideSearchCategories, isFalse);
    expect(find.text('Ẩn danh mục'), findsOneWidget);
  });

  testWidgets('Desktop Now Playing panel supports drag/toggle hide-show, interactive seek, and wide 2-column FullPlayer', (tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final api = DreamApiClient(
      baseUrl: 'http://localhost:8080',
      httpClient: _buildMockHttpClient(),
    );
    final controller = DreamAppController(
      api: api,
      audioPlayer: NoopDreamAudioPlayer(),
      sessionStorage: MemoryDreamSessionStorage(),
      autoLoginDemo: false,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(DreamMusicApp(controller: controller));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('auth_demo_login_btn')));
    await tester.pumpAndSettle();

    // Play a track so Desktop Now Playing panel renders with seek slider & full-bleed cover
    await controller.playTrack(
      const DreamTrack(
        id: 'dz_2830386932',
        title: 'Đừng Làm Trái Tim Anh Đau',
        artistName: 'Sơn Tùng M-TP',
        albumTitle: 'Single',
        durationMs: 240000,
        coverUrl: '',
        genreSlug: 'v-pop',
        isLiked: false,
        isDownloaded: false,
        sourceType: 'deezer',
        externalStreamUrl: 'https://cdnt-preview.dzcdn.net/demo.mp3',
      ),
    );
    await tester.pumpAndSettle();

    // 1. Desktop right-hand panel is visible with interactive seek slider
    expect(find.byKey(const Key('desktop_now_playing_panel')), findsOneWidget);
    expect(find.byKey(const Key('desktop_panel_seek_slider')), findsOneWidget);

    // 2. Drag/toggle handle hides the right-hand Now Playing panel
    await tester.tap(find.byKey(const Key('desktop_now_playing_toggle_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('desktop_now_playing_panel')), findsNothing);

    // 3. Drag left on the edge handle reveals it again
    await tester.drag(
      find.byKey(const Key('desktop_now_playing_drag_handle')),
      const Offset(-80, 0),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('desktop_now_playing_panel')), findsOneWidget);

    // 4. Expand to wide 2-column FullPlayerSheet with custom wallpaper bg, Lyrics card & seek slider
    await controller.selectWallpaper('obsidian');
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('desktop_now_playing_expand_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('full_player_drag_surface')), findsOneWidget);
    expect(find.byKey(const Key('full_player_custom_wallpaper_bg')), findsOneWidget);
    expect(find.byKey(const Key('desktop_synced_lyrics_card')), findsOneWidget);
    expect(find.byKey(const Key('full_player_seek_slider')), findsOneWidget);

    // Toggle Lyrics pill hides & restores right lyrics card
    await tester.tap(find.byKey(const Key('full_player_lyrics_pill')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('desktop_synced_lyrics_card')), findsNothing);

    // Minimize closes FullPlayerSheet
    await tester.tap(find.byKey(const Key('full_player_minimize_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('full_player_drag_surface')), findsNothing);
  });
}

class _TestAudioPlayer extends NoopDreamAudioPlayer {
  _TestAudioPlayer({
    required this.positionStream,
    required this.onPause,
  });

  @override
  final Stream<Duration> positionStream;
  final void Function() onPause;

  @override
  Future<void> pause() async => onPause();
}
