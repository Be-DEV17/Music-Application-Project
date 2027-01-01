import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show PointerDeviceKind;
import 'package:dream_music/main.dart';
import 'package:dream_music/models/dream_models.dart';
import 'package:dream_music/screens/admin_panel_screen.dart';
import 'package:dream_music/screens/auth_screen.dart';
import 'package:dream_music/screens/library_screen.dart';
import 'package:dream_music/screens/listen_together_screen.dart';
import 'package:dream_music/screens/plus_payment_screen.dart';
import 'package:dream_music/screens/profile_screen.dart';
import 'package:dream_music/screens/search_screen.dart';
import 'package:dream_music/services/dream_api_client.dart';
import 'package:dream_music/services/dream_audio_player.dart';
import 'package:dream_music/services/dream_offline_vault.dart';
import 'package:dream_music/services/dream_session_storage.dart';
import 'package:dream_music/state/dream_app_controller.dart';
import 'package:dream_music/theme/dream_theme.dart';
import 'package:dream_music/widgets/full_player_sheet.dart';
import 'package:dream_music/widgets/profile_wallpaper_card.dart';
import 'package:dream_music/widgets/spotify_embed_sheet.dart';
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
    if (path == '/api/v1/config/public') {
      return ok({
        'appEnv': 'development',
        'demoLoginEnabled': true,
        'googleAuthEnabled': false,
        'googleOAuthRedirectEnabled': false,
        'billingEnabled': true,
        'adminDashboardEnabled': false,
        'mockPaymentEnabled': true,
      });
    }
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
    await tester.pump(const Duration(milliseconds: 220));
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

    await tester.drag(find.byType(SingleChildScrollView).last, const Offset(0, -320));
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

  testWidgets('Incremental live search shows matching songs immediately on each keystroke (Vietnamese accent-insensitive)', (tester) async {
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

    await tester.ensureVisible(find.byKey(const Key('auth_demo_login_btn')));
    await tester.tap(find.byKey(const Key('auth_demo_login_btn')));
    await tester.pumpAndSettle();

    // Go to Search tab
    await tester.tap(find.text('Tìm kiếm').last);
    await tester.pumpAndSettle();

    // 1. Type partial accentless Vietnamese prefix "du" -> matches "Đừng Làm Trái Tim Anh Đau" IMMEDIATELY (0ms, before 180ms debounce!)
    await tester.enterText(find.byKey(const Key('search_input_field')), 'du');
    await tester.pump();
    expect(find.text('Kết quả tìm kiếm'), findsOneWidget);
    expect(find.byKey(const Key('chart_search_dz_2830386932')), findsOneWidget);
    expect(controller.chartSearchTracks.any((t) => t.id == 'dz_2830386932'), isTrue);

    // 2. Continue typing "tr" -> immediately matches Audius "Trap Jumpin" at 0ms
    await tester.enterText(find.byKey(const Key('search_input_field')), 'tr');
    await tester.pump();
    expect(find.byKey(const Key('audius_search_aud_ZOWv4G4')), findsOneWidget);
    expect(controller.audiusSearchTracks.any((t) => t.id == 'aud_ZOWv4G4'), isTrue);

    // 3. Let 180ms debounced backend search complete and merge remote results cleanly
    await tester.pump(const Duration(milliseconds: 220));
    await tester.pumpAndSettle();
    expect(controller.isSearching, isFalse);
    expect(find.byKey(const Key('audius_search_aud_ZOWv4G4')), findsOneWidget);

    // 4. Clearing search cancels pending timers and restores initial Search view
    await tester.enterText(find.byKey(const Key('search_input_field')), '');
    await tester.pumpAndSettle();
    expect(controller.searchQuery, isEmpty);
    expect(find.text('Tìm kiếm gần đây'), findsOneWidget);
  });

  testWidgets('P0 Production Auth (hide demo, show Google, Forgot Password OTP), MoMo Proof & Admin QR CRUD', (tester) async {
    var forgotCalled = false;
    var resetCalled = false;
    var approvedOrderId = '';
    var hasCustomQr = true;
    var walletName = 'KIET MOMO';
    var orderStatus = 'pending';

    final p0Mock = MockClient((req) async {
      final path = req.url.path;
      Map<String, dynamic> wrap(dynamic data) => {'success': true, 'data': data, 'error': null};
      http.Response jsonOk(dynamic data, {int code = 200}) => http.Response(
            jsonEncode(wrap(data)),
            code,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );

      if (path == '/api/v1/config/public') {
        return jsonOk({
          'appEnv': 'production',
          'demoLoginEnabled': false,
          'googleAuthEnabled': true,
          'googleClientId': 'prod-google-id',
          'momoMode': 'personal_qr',
          'mockPaymentEnabled': false,
        });
      }
      if (path == '/api/v1/auth/forgot-password') {
        forgotCalled = true;
        return jsonOk({'sent': true, 'message': 'OTP 6 số đã được gửi.'});
      }
      if (path == '/api/v1/auth/reset-password') {
        resetCalled = true;
        return jsonOk({'passwordReset': true, 'message': 'Đã đặt lại mật khẩu.'});
      }
      if (path == '/api/v1/subscriptions/plans') {
        return jsonOk({
          'items': [
            {
              'code': 'dream_plus_monthly',
              'name': 'Dream.plus Tháng',
              'priceVnd': 59000,
              'interval': 'month',
              'badge': 'Phổ biến',
              'features': ['Không quảng cáo'],
            },
          ],
        });
      }
      if (path == '/api/v1/subscriptions/momo-config') {
        return jsonOk({
          'mode': 'personal_qr',
          'walletName': walletName,
          'walletPhone': '0912345678',
          'instructions': 'Quét QR MoMo',
          'hasCustomQrImage': hasCustomQr,
          'hasQrImage': false,
          'qrImageUrl': '',
        });
      }
      if (path == '/api/v1/subscriptions/orders') {
        return jsonOk({'items': []});
      }
      if (path == '/api/v1/subscriptions/qr-orders' && req.method == 'POST') {
        orderStatus = 'pending';
        return jsonOk({
          'id': 'ord_momo_1',
          'planCode': 'dream_plus_monthly',
          'planName': 'Dream.plus Tháng',
          'amountVnd': 59000,
          'paymentMethod': 'momo_qr',
          'qrPayload': '2|99|0912345678|DREAM',
          'bankName': 'Ví MoMo',
          'accountNumber': '0912345678',
          'accountName': walletName,
          'transferContent': 'DREAM ORDMOMO1',
          'status': orderStatus,
          'expiresAt': DateTime.now().toUtc().add(const Duration(minutes: 15)).toIso8601String(),
        }, code: 201);
      }
      if (path == '/api/v1/subscriptions/qr-orders/ord_momo_1/submit-proof') {
        orderStatus = 'awaiting_review';
        return jsonOk({
          'id': 'ord_momo_1',
          'planCode': 'dream_plus_monthly',
          'planName': 'Dream.plus Tháng',
          'amountVnd': 59000,
          'paymentMethod': 'momo_qr',
          'qrPayload': '2|99|0912345678|DREAM',
          'bankName': 'Ví MoMo',
          'accountNumber': '0912345678',
          'accountName': walletName,
          'transferContent': 'DREAM ORDMOMO1',
          'status': orderStatus,
          'proofReference': 'TX889900',
          'expiresAt': DateTime.now().toUtc().add(const Duration(minutes: 15)).toIso8601String(),
        });
      }
      if (path == '/api/v1/admin/dashboard') {
        return jsonOk({
          'totalTracks': 12,
          'uploadedTracksCount': 4,
          'publicUploadedTracksCount': 3,
          'privateUploadedTracksCount': 1,
          'externalTracksCount': 8,
          'tracksBySource': {'upload': 4, 'audius': 5, 'deezer': 3},
          'tracksByGenre': {'v-pop': 7, 'indie-viet': 5},
          'totalUsers': 15,
          'plusUsers': 3,
          'verifiedUsers': 10,
          'adminUsers': 1,
          'totalPlaylists': 9,
          'activeRoomsCount': 2,
          'activeWsConnections': 4,
          'pendingPaymentOrdersCount': 1,
          'paidOrdersCount': 3,
          'totalRevenueVnd': 177000,
          'totalReportsCount': 0,
          'totalAudioBytes': 12582912,
          'totalWallpaperBytes': 3145728,
          'totalPlays': 420,
          'totalDownloads': 55,
          'recentUploadedTracks': [],
        });
      }
      if (path == '/api/v1/admin/payment-orders') {
        return jsonOk({
          'items': [
            {
              'id': 'ord_momo_1',
              'planCode': 'dream_plus_monthly',
              'planName': 'Dream.plus Tháng',
              'amountVnd': 59000,
              'paymentMethod': 'momo_qr',
              'qrPayload': '2|99|0912345678|DREAM',
              'bankName': 'Ví MoMo',
              'accountNumber': '0912345678',
              'accountName': walletName,
              'transferContent': 'DREAM ORDMOMO1',
              'status': orderStatus,
              'proofReference': 'TX889900',
              'userEmail': 'buyer@dreammusic.app',
              'userDisplayName': 'Buyer',
              'expiresAt': DateTime.now().toUtc().add(const Duration(minutes: 15)).toIso8601String(),
            },
          ],
        });
      }
      if (path == '/api/v1/admin/payment-orders/ord_momo_1/approve') {
        approvedOrderId = 'ord_momo_1';
        orderStatus = 'paid';
        return jsonOk({
          'order': {
            'id': 'ord_momo_1',
            'planCode': 'dream_plus_monthly',
            'planName': 'Dream.plus Tháng',
            'amountVnd': 59000,
            'paymentMethod': 'momo_qr',
            'qrPayload': '',
            'bankName': 'Ví MoMo',
            'accountNumber': '0912345678',
            'accountName': walletName,
            'transferContent': 'DREAM ORDMOMO1',
            'status': 'paid',
            'expiresAt': DateTime.now().toUtc().add(const Duration(minutes: 15)).toIso8601String(),
          },
        });
      }
      if (path == '/api/v1/users/me') {
        return jsonOk({
          'id': 'usr_admin',
          'email': 'admin@dreammusic.app',
          'handle': 'admin',
          'displayName': 'Admin',
          'avatarUrl': '',
          'role': 'admin',
          'isAdmin': true,
          'stats': {'playlistCount': 0, 'likedTrackCount': 0, 'followingCount': 0},
          'subscription': {'tier': 'plus'},
          'settings': {'audioQuality': 'auto', 'sleepTimerMinutes': 0},
        });
      }
      if (path == '/api/v1/admin/momo-config' && req.method == 'PUT') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        walletName = body['walletName'] as String? ?? walletName;
        return jsonOk({
          'mode': 'personal_qr',
          'walletName': walletName,
          'walletPhone': '0912345678',
          'instructions': 'Quét QR MoMo',
          'hasCustomQrImage': hasCustomQr,
          'hasQrImage': false,
          'qrImageUrl': '',
        });
      }
      if (path == '/api/v1/admin/momo-qr' && req.method == 'DELETE') {
        hasCustomQr = false;
        return jsonOk({
          'mode': 'personal_qr',
          'walletName': walletName,
          'walletPhone': '0912345678',
          'instructions': 'Quét QR MoMo',
          'hasCustomQrImage': false,
          'hasQrImage': false,
          'qrImageUrl': '',
        });
      }
      return jsonOk({});
    });

    final api = DreamApiClient(baseUrl: 'http://localhost:8080', httpClient: p0Mock);
    final controller = DreamAppController(
      api: api,
      audioPlayer: NoopDreamAudioPlayer(),
      sessionStorage: MemoryDreamSessionStorage(),
      autoLoginDemo: false,
    );
    addTearDown(controller.dispose);

    // 1. AuthScreen in production hides Demo button, shows Google button, and completes Forgot Password OTP
    await tester.pumpWidget(
      AnimatedBuilder(
        animation: controller,
        builder: (context, _) => MaterialApp(
          theme: buildDreamTheme(isDark: true),
          home: AuthScreen(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('auth_demo_login_btn')), findsNothing);
    expect(find.byKey(const Key('auth_google_login_btn')), findsOneWidget);

    await tester.tap(find.byKey(const Key('auth_forgot_password_btn')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('forgot_email_input')), 'buyer@dreammusic.app');
    await tester.tap(find.byKey(const Key('forgot_send_otp_btn')));
    await tester.pumpAndSettle();
    expect(forgotCalled, isTrue);

    await tester.enterText(find.byKey(const Key('forgot_otp_input')), '123456');
    await tester.enterText(find.byKey(const Key('forgot_new_password_input')), 'newpass789');
    await tester.tap(find.byKey(const Key('forgot_reset_confirm_btn')));
    await tester.pumpAndSettle();
    expect(resetCalled, isTrue);

    // 2. MoMo Checkout in production hides Sandbox Confirm & submits customer proof
    controller.isConnected = true;
    controller.user = const DreamUser(
      id: 'usr_admin',
      email: 'admin@dreammusic.app',
      handle: 'admin',
      displayName: 'Admin',
      avatarUrl: '',
      playlistCount: 0,
      likedTrackCount: 0,
      followingCount: 0,
      planTier: 'free',
      audioQuality: 'auto',
      sleepTimerMinutes: 0,
      role: 'admin',
    );
    await tester.pumpWidget(
      AnimatedBuilder(
        animation: controller,
        builder: (context, _) => MaterialApp(
          theme: buildDreamTheme(isDark: true),
          home: PlusPaymentScreen(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('generate_qr_order_btn')));
    await tester.tap(find.byKey(const Key('generate_qr_order_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('confirm_qr_payment_btn')), findsNothing);

    await tester.ensureVisible(find.byKey(const Key('momo_proof_ref_input')));
    await tester.enterText(find.byKey(const Key('momo_proof_ref_input')), 'TX889900');
    await tester.ensureVisible(find.byKey(const Key('submit_momo_proof_btn')));
    await tester.tap(find.byKey(const Key('submit_momo_proof_btn')));
    await tester.pumpAndSettle();
    expect(controller.activeQrOrder?.isAwaitingReview, isTrue);

    // 3. AdminPanelScreen shows Dashboard total tracks (12 bài hát), approves order & runs MoMo QR CRUD
    await tester.pumpWidget(
      AnimatedBuilder(
        animation: controller,
        builder: (context, _) => MaterialApp(
          theme: buildDreamTheme(isDark: true),
          home: AdminPanelScreen(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('admin_dashboard_total_tracks_card')), findsOneWidget);
    expect(find.text('12 bài hát'), findsOneWidget);

    await tester.tap(find.byKey(const Key('admin_tab_orders')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin_approve_order_ord_momo_1')));
    await tester.pumpAndSettle();
    expect(approvedOrderId, 'ord_momo_1');

    await tester.tap(find.byKey(const Key('admin_tab_momo_qr')));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView).last, const Offset(0, -420));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('admin_momo_wallet_name_input')), 'NGUYEN KIET VIP');
    await tester.drag(find.byType(ListView).last, const Offset(0, -240));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin_save_momo_config_btn')));
    await tester.pumpAndSettle();
    expect(walletName, 'NGUYEN KIET VIP');

    await tester.drag(find.byType(ListView).last, const Offset(0, 660));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin_delete_momo_qr_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('admin_confirm_delete_momo_qr_btn')));
    await tester.pumpAndSettle();
    expect(hasCustomQr, isFalse);
    expect(find.byKey(const Key('admin_delete_momo_qr_btn')), findsNothing);
  });

  testWidgets('P1 Offline Vault CRUD (15-track Free cap) & Host Room CRUD (Rename, Member Control, Delete)', (tester) async {
    var roomName = 'Initial Room';
    var allowMember = false;
    var roomDeleted = false;

    final p1Mock = MockClient((req) async {
      final path = req.url.path;
      Map<String, dynamic> wrap(dynamic data) => {'success': true, 'data': data, 'error': null};
      http.Response jsonOk(dynamic data, {int code = 200}) => http.Response(
            jsonEncode(wrap(data)),
            code,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );

      Map<String, dynamic> roomJson() => {
            'id': 'room_p1',
            'code': 'DRM777',
            'name': roomName,
            'hostUserId': 'usr_host',
            'hostDisplayName': 'Host User',
            'isActive': !roomDeleted,
            'isJoined': !roomDeleted,
            'allowMemberControl': allowMember,
            'isPlaying': false,
            'positionMs': 0,
            'updatedAt': DateTime.now().toUtc().toIso8601String(),
            'memberCount': 1,
            'currentTrack': null,
            'queue': [],
            'availableTracks': [],
            'members': [
              {
                'userId': 'usr_host',
                'displayName': 'Host User',
                'handle': 'hostuser',
                'avatarUrl': '',
                'isHost': true,
                'publicTrackCount': 0,
              },
            ],
            'messages': [],
          };

      if (path == '/api/v1/rooms' && req.method == 'GET') {
        return jsonOk({'items': roomDeleted ? [] : [roomJson()]});
      }
      if (path == '/api/v1/rooms/room_p1' && req.method == 'PATCH') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        roomName = body['name'] as String? ?? roomName;
        allowMember = body['allowMemberControl'] as bool? ?? allowMember;
        return jsonOk(roomJson());
      }
      if (path == '/api/v1/rooms/room_p1' && req.method == 'DELETE') {
        roomDeleted = true;
        return jsonOk({'deleted': true, 'roomId': 'room_p1'});
      }
      return jsonOk({});
    });

    final vault = MemoryDreamOfflineVault();
    final controller = DreamAppController(
      api: DreamApiClient(baseUrl: 'http://localhost:8080', httpClient: p1Mock),
      audioPlayer: NoopDreamAudioPlayer(),
      sessionStorage: MemoryDreamSessionStorage(),
      offlineVault: vault,
      autoLoginDemo: false,
    );
    addTearDown(controller.dispose);

    // 1. Offline Audio Vault CRUD + 15-track Free cap (when billing flag is enabled)
    controller.isConnected = true;
    controller.publicConfig = const DreamPublicConfig(billingEnabled: true);
    controller.user = const DreamUser(
      id: 'usr_host',
      email: 'host@dreammusic.app',
      handle: 'hostuser',
      displayName: 'Host User',
      avatarUrl: '',
      playlistCount: 0,
      likedTrackCount: 0,
      followingCount: 0,
      planTier: 'free',
      audioQuality: 'standard',
      sleepTimerMinutes: 0,
    );

    DreamTrack makeTrack(int idx) => DreamTrack(
          id: 'trk_off_$idx',
          title: 'Offline Song $idx',
          artistName: 'Artist $idx',
          albumTitle: 'Album',
          durationMs: 180000,
          coverUrl: '',
          genreSlug: 'v-pop',
          isLiked: false,
          isDownloaded: false,
        );

    for (var i = 1; i <= 15; i++) {
      await controller.downloadTrackToOfflineVault(
        makeTrack(i),
        preloadedBytes: [1, 2, 3, 4],
      );
    }
    expect(controller.offlineEntries.length, 15);
    expect(controller.offlineTotalBytes, 60);

    // 16th track MUST be blocked for Free user
    await expectLater(
      () => controller.downloadTrackToOfflineVault(
        makeTrack(16),
        preloadedBytes: [1, 2, 3, 4],
      ),
      throwsA(isA<DreamApiException>()),
    );

    // Delete 1 track -> count drops to 14 -> clear all -> count drops to 0
    await controller.removeOfflineTrack('trk_off_1');
    expect(controller.offlineEntries.length, 14);
    await controller.clearOfflineVault();
    expect(controller.offlineEntries, isEmpty);

    // 2. Host Room CRUD UI (Rename + Toggle Member Control + Delete with confirmation)
    controller.activeRoom = DreamListeningRoom(
      id: 'room_p1',
      code: 'DRM777',
      name: roomName,
      hostUserId: 'usr_host',
      hostDisplayName: 'Host User',
      isActive: true,
      isJoined: true,
      allowMemberControl: false,
      isPlaying: false,
      positionMs: 0,
      updatedAt: DateTime.now().toUtc().toIso8601String(),
      memberCount: 1,
      currentTrack: null,
      queue: const [],
      members: const [
        DreamRoomMember(
          userId: 'usr_host',
          displayName: 'Host User',
          handle: 'hostuser',
          avatarUrl: '',
          isHost: true,
          publicTrackCount: 0,
        ),
      ],
      messages: const [],
    );

    await tester.pumpWidget(
      AnimatedBuilder(
        animation: controller,
        builder: (context, _) => MaterialApp(
          theme: buildDreamTheme(isDark: true),
          home: ListenTogetherScreen(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('room_settings_btn')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('room_rename_input')), 'Jam Night Pro');
    await tester.tap(find.byKey(const Key('room_allow_member_control_switch')));
    await tester.tap(find.byKey(const Key('room_settings_save_btn')));
    await tester.pumpAndSettle();
    expect(roomName, 'Jam Night Pro');
    expect(allowMember, isTrue);
    expect(find.text('Jam Night Pro'), findsOneWidget);

    await tester.tap(find.byKey(const Key('room_settings_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('room_delete_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('room_confirm_delete_btn')));
    await tester.pumpAndSettle();
    expect(roomDeleted, isTrue);
    expect(controller.activeRoom, isNull);
  });

  testWidgets('P2/P3 Personalized Mode hides Billing & Admin UI, unlocks >15 Offline tracks, and always shows Google Login', (tester) async {
    final personalizedMock = MockClient((req) async {
      Map<String, dynamic> wrap(dynamic data) => {'success': true, 'data': data, 'error': null};
      http.Response jsonOk(dynamic data) => http.Response(
            jsonEncode(wrap(data)),
            200,
            headers: {'content-type': 'application/json; charset=utf-8'},
          );
      if (req.url.path == '/api/v1/config/public') {
        return jsonOk({
          'appEnv': 'development',
          'demoLoginEnabled': true,
          'googleAuthEnabled': false,
          'googleOAuthRedirectEnabled': false,
          'billingEnabled': false,
          'adminDashboardEnabled': false,
        });
      }
      return jsonOk({});
    });

    final controller = DreamAppController(
      api: DreamApiClient(baseUrl: 'http://localhost:8080', httpClient: personalizedMock),
      audioPlayer: NoopDreamAudioPlayer(),
      sessionStorage: MemoryDreamSessionStorage(),
      offlineVault: MemoryDreamOfflineVault(),
      autoLoginDemo: false,
    );
    addTearDown(controller.dispose);

    // 1. AuthScreen ALWAYS visibly displays "Đăng nhập bằng Google Email" button
    await tester.pumpWidget(
      AnimatedBuilder(
        animation: controller,
        builder: (context, _) => MaterialApp(
          theme: buildDreamTheme(isDark: true),
          home: AuthScreen(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('auth_google_login_btn')), findsOneWidget);
    expect(find.text('Đăng nhập bằng Google Email'), findsOneWidget);

    // 2. Personalized Mode unlocks > 15 offline tracks even for free tier
    controller.isConnected = true;
    controller.user = const DreamUser(
      id: 'usr_personal',
      email: 'kiet@dreammusic.app',
      handle: 'kiet',
      displayName: 'Kiệt',
      avatarUrl: '',
      playlistCount: 0,
      likedTrackCount: 0,
      followingCount: 0,
      planTier: 'free',
      audioQuality: 'lossless',
      sleepTimerMinutes: 0,
      role: 'admin',
    );
    for (var i = 1; i <= 16; i++) {
      await controller.downloadTrackToOfflineVault(
        DreamTrack(
          id: 'trk_unlim_$i',
          title: 'Song $i',
          artistName: 'Artist',
          albumTitle: 'Album',
          durationMs: 180000,
          coverUrl: '',
          genreSlug: 'v-pop',
          isLiked: false,
          isDownloaded: false,
        ),
        preloadedBytes: [1, 2, 3],
      );
    }
    expect(controller.offlineEntries.length, 16);

    // 3. ProfileScreen cleanly hides BOTH Dream.plus card & Admin Dashboard row
    await tester.pumpWidget(
      AnimatedBuilder(
        animation: controller,
        builder: (context, _) => MaterialApp(
          theme: buildDreamTheme(isDark: true),
          home: Scaffold(body: ProfileScreen(controller: controller)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('upgrade_plus_btn')), findsNothing);
    expect(find.byKey(const Key('profile_admin_panel_row')), findsNothing);
    expect(find.byKey(const Key('open_wrapped_btn')), findsOneWidget);
  });

  testWidgets('Dream Sanctuary Library full CRUD, 0ms Vietnamese filter, Vinyl/List toggle & Recent collection', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final uploadedTracks = <Map<String, dynamic>>[
      {
        'id': 'trk_sanctuary_1',
        'ownerUserId': 'usr_kiet',
        'isOwner': true,
        'title': 'Đêm Mưa Hà Nội',
        'artistName': 'Kiệt Nguyễn',
        'albumTitle': 'Demo Tape',
        'durationMs': 210000,
        'coverUrl': '',
        'genreSlug': 'indie-viet',
        'originalFilename': 'dem_mua.mp3',
        'mimeType': 'audio/mpeg',
        'fileSizeBytes': 4 * 1024 * 1024,
        'visibility': 'public',
        'downloadCount': 0,
        'isLiked': true,
        'isDownloaded': false,
        'sourceType': 'upload',
      },
    ];
    final playlists = <Map<String, dynamic>>[];

    http.Response ok(dynamic data, {int status = 200}) => http.Response(
          jsonEncode({'success': true, 'data': data, 'error': null}),
          status,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );

    final mockClient = MockClient((req) async {
      final path = req.url.path;
      if (path == '/api/v1/users/me') {
        return ok({
          'id': 'usr_kiet',
          'email': 'kiet@dream.app',
          'handle': 'kiet',
          'displayName': 'Kiệt',
          'avatarUrl': '',
          'stats': {
            'playlistCount': playlists.length,
            'likedTrackCount': uploadedTracks.where((t) => t['isLiked'] == true).length,
            'followingCount': 0,
          },
          'subscription': {'tier': 'free'},
          'settings': {'audioQuality': 'lossless', 'sleepTimerMinutes': 0},
        });
      }
      if (path == '/api/v1/library') {
        return ok({
          'likedCount': uploadedTracks.where((t) => t['isLiked'] == true).length,
          'downloadedCount': 0,
          'playlists': playlists,
          'albums': const [],
          'artists': const [],
          'likedTracks': uploadedTracks.where((t) => t['isLiked'] == true).toList(),
          'downloadedTracks': const [],
        });
      }
      if (path == '/api/v1/tracks/mine') {
        return ok({'items': uploadedTracks});
      }
      if (path == '/api/v1/discover') {
        return ok({
          'moods': const [],
          'tasteMatches': playlists,
          'featuredTracks': uploadedTracks,
          'recentlyPlayed': uploadedTracks,
          'recommendedTracks': uploadedTracks,
          'topDownloadedTracks': const [],
        });
      }
      if (path == '/api/v1/history') {
        return ok({
          'items': uploadedTracks
              .map((t) => {
                    'track': t,
                    'playedMs': 60000,
                    'source': 'library',
                    'playedAt': '2027-01-01T00:00:00Z',
                  })
              .toList(),
        });
      }
      if (path == '/api/v1/genres') return ok({'items': const []});
      if (path == '/api/v1/search/recent') return ok({'items': const []});
      if (path == '/api/v1/rooms') return ok({'items': const []});
      if (path == '/api/v1/playlists' && req.method == 'POST') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        final created = {
          'id': 'pl_sanc_1',
          'ownerId': 'usr_kiet',
          'title': body['title'] ?? 'Playlist mới',
          'description': body['description'] ?? '',
          'curator': 'Kiệt',
          'badge': '',
          'genreLabel': 'Của bạn',
          'trackCount': 0,
          'coverUrl': '',
          'isDownloaded': false,
          'isEditorial': false,
          'isPublic': body['isPublic'] ?? false,
          'tracks': const [],
        };
        playlists.insert(0, created);
        return ok(created, status: 201);
      }
      if (path == '/api/v1/playlists/pl_sanc_1' && req.method == 'PATCH') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        final pl = playlists.firstWhere((p) => p['id'] == 'pl_sanc_1');
        if (body['title'] != null) pl['title'] = body['title'];
        if (body['description'] != null) pl['description'] = body['description'];
        if (body['isPublic'] != null) pl['isPublic'] = body['isPublic'];
        return ok(pl);
      }
      if (path == '/api/v1/playlists/pl_sanc_1' && req.method == 'DELETE') {
        playlists.removeWhere((p) => p['id'] == 'pl_sanc_1');
        return ok({'deleted': true});
      }
      if (path == '/api/v1/tracks/trk_sanctuary_1' && req.method == 'PATCH') {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        final t = uploadedTracks.first;
        if (body['title'] != null) t['title'] = body['title'];
        if (body['artistName'] != null) t['artistName'] = body['artistName'];
        if (body['albumTitle'] != null) t['albumTitle'] = body['albumTitle'];
        if (body['genreSlug'] != null) t['genreSlug'] = body['genreSlug'];
        if (body['visibility'] != null) t['visibility'] = body['visibility'];
        return ok(t);
      }
      if (path == '/api/v1/tracks/trk_sanctuary_1' && req.method == 'DELETE') {
        uploadedTracks.removeWhere((t) => t['id'] == 'trk_sanctuary_1');
        return ok({'deleted': true});
      }
      return ok({});
    });

    final controller = DreamAppController(
      api: DreamApiClient(baseUrl: 'http://localhost:8080', httpClient: mockClient),
      audioPlayer: NoopDreamAudioPlayer(),
      sessionStorage: MemoryDreamSessionStorage(),
      offlineVault: MemoryDreamOfflineVault(),
      autoLoginDemo: false,
    );
    addTearDown(controller.dispose);
    controller.isConnected = true;
    controller.user = const DreamUser(
      id: 'usr_kiet',
      email: 'kiet@dream.app',
      handle: 'kiet',
      displayName: 'Kiệt',
      avatarUrl: '',
      playlistCount: 0,
      likedTrackCount: 1,
      followingCount: 0,
      planTier: 'free',
      audioQuality: 'lossless',
      sleepTimerMinutes: 0,
    );
    await controller.refreshAll(force: true);

    await tester.pumpWidget(
      AnimatedBuilder(
        animation: controller,
        builder: (context, _) => MaterialApp(
          theme: buildDreamTheme(isDark: true),
          home: Scaffold(body: LibraryScreen(controller: controller)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Bento cards visible (Liked + Offline Vault + Recently Played)
    expect(find.byKey(const Key('library_liked_card')), findsOneWidget);
    expect(find.byKey(const Key('library_downloaded_card')), findsOneWidget);
    expect(find.byKey(const Key('library_recent_card')), findsOneWidget);

    // 2. Create Playlist (with description) -> Read -> Toggle Vinyl/List -> Update -> Delete (confirmed)
    await tester.tap(find.byKey(const Key('create_playlist_btn')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('create_playlist_input')), 'Góc Chill Đêm');
    await tester.enterText(find.byKey(const Key('create_playlist_desc_input')), 'Nhạc lo-fi');
    await tester.tap(find.byKey(const Key('create_playlist_confirm')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('playlist_row_pl_sanc_1')), findsOneWidget);

    // Toggle Vinyl Sleeve Shelf <-> Compact List
    expect(controller.libraryVinylGrid, isTrue);
    await tester.ensureVisible(find.byKey(const Key('library_view_toggle_btn')));
    await tester.tap(find.byKey(const Key('library_view_toggle_btn')));
    await tester.pumpAndSettle();
    expect(controller.libraryVinylGrid, isFalse);

    // 0ms Vietnamese accent-insensitive filter
    await tester.enterText(find.byKey(const Key('library_filter_input')), 'dem mua');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('uploaded_track_trk_sanctuary_1')), findsOneWidget);
    expect(find.byKey(const Key('playlist_row_pl_sanc_1')), findsNothing);
    await tester.tap(find.byKey(const Key('library_filter_clear_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('playlist_row_pl_sanc_1')), findsOneWidget);

    // Update Playlist via menu
    await tester.ensureVisible(find.byKey(const Key('playlist_menu_pl_sanc_1')));
    await tester.tap(find.byKey(const Key('playlist_menu_pl_sanc_1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('playlist_menu_edit_pl_sanc_1')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('library_edit_playlist_title_input')),
      'Góc Chill Đêm V2',
    );
    await tester.tap(find.byKey(const Key('library_edit_playlist_save_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Góc Chill Đêm V2'), findsOneWidget);

    // Delete Playlist with confirmation
    await tester.ensureVisible(find.byKey(const Key('playlist_menu_pl_sanc_1')));
    await tester.tap(find.byKey(const Key('playlist_menu_pl_sanc_1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('playlist_menu_delete_pl_sanc_1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('library_confirm_delete_playlist_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('playlist_row_pl_sanc_1')), findsNothing);

    // 3. Uploaded Track Update CRUD (Edit title/artist/album) + Delete with confirmation
    await tester.ensureVisible(find.byKey(const Key('edit_track_trk_sanctuary_1')));
    await tester.tap(find.byKey(const Key('edit_track_trk_sanctuary_1')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('edit_track_title_input')),
      'Đêm Mưa Hà Nội (Acoustic)',
    );
    await tester.tap(find.byKey(const Key('edit_track_save_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Đêm Mưa Hà Nội (Acoustic)'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('delete_track_trk_sanctuary_1')));
    await tester.tap(find.byKey(const Key('delete_track_trk_sanctuary_1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_delete_uploaded_track_btn')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('uploaded_track_trk_sanctuary_1')), findsNothing);
  });

  testWidgets('Auto-Synced Lyrics for external tracks: auto-fetch, tap-to-seek, ±0.5s offset & full CRUD', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    var storedLines = <Map<String, dynamic>>[
      {'timeMs': 2000, 'line': 'Em là ai từ đâu bước đến nơi đây'},
      {'timeMs': 8000, 'line': 'Em là ai tựa như ánh nắng ban mai'},
    ];
    Duration? lastSeek;

    http.Response ok(dynamic data) => http.Response(
          jsonEncode({'success': true, 'data': data, 'error': null}),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );

    final mockClient = MockClient((req) async {
      if (req.url.path == '/api/v1/tracks/dz_song_1/lyrics' && req.method == 'GET') {
        return ok({
          'trackId': 'dz_song_1',
          'source': storedLines.isEmpty ? 'none' : 'lrclib_synced',
          'isSynced': storedLines.isNotEmpty,
          'lines': storedLines,
        });
      }
      if (req.url.path == '/api/v1/tracks/dz_song_1/lyrics' && req.method == 'PUT') {
        storedLines = [
          {'timeMs': 3000, 'line': 'Lời bài hát đã chỉnh sửa'},
        ];
        return ok({
          'trackId': 'dz_song_1',
          'source': 'custom',
          'isSynced': true,
          'lines': storedLines,
        });
      }
      if (req.url.path == '/api/v1/tracks/dz_song_1/lyrics' && req.method == 'DELETE') {
        storedLines = [];
        return ok({'trackId': 'dz_song_1', 'deleted': true, 'lines': const []});
      }
      return ok({});
    });

    final player = _SeekTrackingAudioPlayer(onSeek: (d) => lastSeek = d);
    final controller = DreamAppController(
      api: DreamApiClient(baseUrl: 'http://localhost:8080', httpClient: mockClient),
      audioPlayer: player,
      sessionStorage: MemoryDreamSessionStorage(),
      offlineVault: MemoryDreamOfflineVault(),
      fileSaver: ({
        required List<int> bytes,
        required String filename,
        required String mimeType,
      }) async =>
          '/downloads/$filename',
      autoLoginDemo: false,
    );
    addTearDown(controller.dispose);
    controller.isConnected = true;

    // 1. Play external Deezer track -> automatically fetches synced lyrics (no longer wiped!)
    const extTrack = DreamTrack(
      id: 'dz_song_1',
      title: 'Nơi Này Có Anh',
      artistName: 'Sơn Tùng M-TP',
      albumTitle: 'Single',
      durationMs: 260000,
      coverUrl: '',
      genreSlug: 'v-pop',
      isLiked: false,
      isDownloaded: false,
      sourceType: 'deezer',
      externalStreamUrl: 'https://cdnt-preview.dzcdn.net/demo.mp3',
    );
    await controller.playTrack(extTrack, newQueue: const [extTrack]);
    await tester.pumpWidget(
      AnimatedBuilder(
        animation: controller,
        builder: (context, _) => MaterialApp(
          theme: buildDreamTheme(isDark: true),
          home: Scaffold(body: FullPlayerSheet(controller: controller)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Đồng bộ LRCLIB'), findsOneWidget);
    expect(find.text('Em là ai từ đâu bước đến nơi đây'), findsOneWidget);
    expect(find.text('Em là ai tựa như ánh nắng ban mai'), findsOneWidget);

    // 2. Tap 2nd lyric line -> seeks player to 8000ms
    await tester.tap(find.byKey(const Key('lyric_line_1')));
    await tester.pumpAndSettle();
    expect(lastSeek, const Duration(milliseconds: 8000));

    // 3. Adjust sync offset (+0.5s / reset)
    await tester.tap(find.byKey(const Key('lyric_offset_plus_btn')));
    await tester.pumpAndSettle();
    expect(controller.lyricOffsetMs, 500);
    expect(
      find.descendant(
        of: find.byKey(const Key('lyric_offset_reset_btn')),
        matching: find.text('+0.5s'),
      ),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('lyric_offset_reset_btn')));
    await tester.pumpAndSettle();
    expect(controller.lyricOffsetMs, 0);

    // 4. Update lyrics (CRUD Update)
    await tester.tap(find.byKey(const Key('edit_lyrics_btn')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('edit_lyrics_dialog_input')),
      '[00:03.00] Lời bài hát đã chỉnh sửa',
    );
    await tester.tap(find.byKey(const Key('save_lyrics_dialog_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Lời bài hát đã chỉnh sửa'), findsOneWidget);

    // 5. Delete lyrics with confirmation (CRUD Delete)
    await tester.tap(find.byKey(const Key('delete_lyrics_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('confirm_delete_lyrics_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Bài hát này chưa có lời đồng bộ.'), findsOneWidget);
  });

  testWidgets('Full Player downloads external track and stays synced with external play/pause & duration updates', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final playingCtrl = StreamController<bool>.broadcast();
    final durationCtrl = StreamController<Duration?>.broadcast();
    addTearDown(playingCtrl.close);
    addTearDown(durationCtrl.close);

    var downloadRequestedWithExternalUrl = false;
    final mockClient = MockClient((req) async {
      if (req.url.path == '/api/v1/tracks/aud_ext_1/download') {
        downloadRequestedWithExternalUrl =
            (req.url.queryParameters['externalUrl'] ?? '').contains('audius.co');
        return http.Response.bytes(
          List<int>.filled(512, 9),
          200,
          headers: {'content-type': 'audio/mpeg'},
        );
      }
      return http.Response(
        jsonEncode({'success': true, 'data': const {}, 'error': null}),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final player = _SyncTestAudioPlayer(
      playingStream: playingCtrl.stream,
      durationStream: durationCtrl.stream,
    );
    final controller = DreamAppController(
      api: DreamApiClient(baseUrl: 'http://localhost:8080', httpClient: mockClient),
      audioPlayer: player,
      sessionStorage: MemoryDreamSessionStorage(),
      offlineVault: MemoryDreamOfflineVault(),
      fileSaver: ({
        required List<int> bytes,
        required String filename,
        required String mimeType,
      }) async =>
          '/downloads/$filename',
      autoLoginDemo: false,
    );
    addTearDown(controller.dispose);
    controller.isConnected = true;

    const extTrack = DreamTrack(
      id: 'aud_ext_1',
      title: 'Midnight Drift',
      artistName: 'Audius Artist',
      albumTitle: 'Single',
      durationMs: 180000,
      coverUrl: '',
      genreSlug: 'electronic',
      isLiked: false,
      isDownloaded: false,
      sourceType: 'audius',
      externalStreamUrl: 'https://api.audius.co/v1/tracks/aud_ext_1/stream',
    );
    await controller.playTrack(extTrack, newQueue: const [extTrack]);

    // 1. Duration stream update MUST preserve sourceType & externalStreamUrl
    durationCtrl.add(const Duration(seconds: 195));
    await tester.pump();
    expect(controller.currentTrack?.durationMs, 195000);
    expect(controller.currentTrack?.sourceType, 'audius');
    expect(controller.currentTrack?.externalStreamUrl, extTrack.externalStreamUrl);

    await tester.pumpWidget(
      AnimatedBuilder(
        animation: controller,
        builder: (context, _) => MaterialApp(
          theme: buildDreamTheme(isDark: true),
          home: Scaffold(body: FullPlayerSheet(controller: controller)),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 2. External pause event (e.g. OS/headphone/browser media bar) syncs UI immediately
    expect(controller.isPlaying, isTrue);
    playingCtrl.add(false);
    await tester.pumpAndSettle();
    expect(controller.isPlaying, isFalse);

    // Resuming from external play event syncs back to true
    playingCtrl.add(true);
    await tester.pumpAndSettle();
    expect(controller.isPlaying, isTrue);

    // 3. Full Player Download button downloads external track via backend proxy & updates state
    await tester.tap(find.byKey(const Key('full_player_download_btn')));
    await tester.pumpAndSettle();
    expect(downloadRequestedWithExternalUrl, isTrue);
    expect(controller.currentTrack?.isDownloaded, isTrue);
    expect(controller.offlineEntries.any((e) => e.trackId == 'aud_ext_1'), isTrue);

    // 4. Tapping download again lets user remove download cleanly
    await tester.tap(find.byKey(const Key('full_player_download_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('full_player_remove_download_opt')));
    await tester.pumpAndSettle();
    expect(controller.currentTrack?.isDownloaded, isFalse);
    expect(controller.offlineEntries.any((e) => e.trackId == 'aud_ext_1'), isFalse);

    // 5. Tapping the currently playing track card outside Full Player (e.g. Phát gần đây) pauses instead of restarting!
    expect(controller.isPlaying, isTrue);
    final ctx = tester.element(find.byType(FullPlayerSheet));
    await playOrOpenTrack(ctx, controller, extTrack, newQueue: const [extTrack]);
    await tester.pumpAndSettle();
    expect(controller.isPlaying, isFalse);
    await playOrOpenTrack(ctx, controller, extTrack, newQueue: const [extTrack]);
    await tester.pumpAndSettle();
    expect(controller.isPlaying, isTrue);
  });
}

class _SyncTestAudioPlayer extends NoopDreamAudioPlayer {
  _SyncTestAudioPlayer({
    required this.playingStream,
    required this.durationStream,
  });

  @override
  final Stream<bool> playingStream;

  @override
  final Stream<Duration?> durationStream;
}

class _SeekTrackingAudioPlayer extends NoopDreamAudioPlayer {
  _SeekTrackingAudioPlayer({required this.onSeek});

  final void Function(Duration position) onSeek;

  @override
  Future<void> seek(Duration position) async {
    onSeek(position);
    await super.seek(position);
  }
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
