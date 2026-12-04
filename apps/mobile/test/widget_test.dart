import 'dart:convert';
import 'package:dream_music/main.dart';
import 'package:dream_music/services/dream_api_client.dart';
import 'package:dream_music/state/dream_app_controller.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

http.Client _buildMockHttpClient() {
  var isPlus = false;
  var isLiked = true;
  final List<Map<String, dynamic>> playlists = [
    {
      'id': 'pl_chieu_lo_dang',
      'title': 'Một chiều lơ đãng',
      'description': '',
      'curator': 'mơ.',
      'badge': 'INDIE VIỆT',
      'genreLabel': 'Indie Việt',
      'trackCount': 24,
      'coverUrl': '',
      'isDownloaded': true,
    },
    {
      'id': 'pl_troi_giua_thanh_pho',
      'title': 'Trôi giữa thành phố',
      'description': '',
      'curator': 'mơ.',
      'badge': 'LATE NIGHT',
      'genreLabel': 'R&B, Soul',
      'trackCount': 32,
      'coverUrl': '',
      'isDownloaded': true,
    },
  ];

  Map<String, dynamic> userJson() => {
        'id': 'usr_minhanh',
        'email': 'minhanh@dreammusic.app',
        'handle': 'minhanh.mo',
        'displayName': 'Minh Anh',
        'avatarUrl': '',
        'stats': {
          'playlistCount': playlists.length + 3,
          'likedTrackCount': isLiked ? 128 : 127,
          'followingCount': 12,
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

  Map<String, dynamic> trackJson() => {
        'id': 'trk_buoc_qua_mua_co_don',
        'title': 'Bước qua mùa cô đơn',
        'artistName': 'Vũ.',
        'albumTitle': 'Một Vạn Năm',
        'durationMs': 278000,
        'coverUrl': '',
        'genreSlug': 'indie-viet',
        'isLiked': isLiked,
        'isDownloaded': true,
      };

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
      return ok({'accessToken': 'mock_jwt', 'user': userJson()});
    }
    if (path == '/api/v1/users/me') {
      return ok(userJson());
    }
    if (path == '/api/v1/discover') {
      final mood = request.url.queryParameters['mood'] ?? 'for_you';
      return ok({
        'moods': [
          {'id': 'for_you', 'label': 'Dành cho bạn', 'active': mood == 'for_you'},
          {'id': 'relax', 'label': 'Thư giãn', 'active': mood == 'relax'},
          {'id': 'focus', 'label': 'Tập trung', 'active': mood == 'focus'},
          {'id': 'energy', 'label': 'Năng lượng', 'active': mood == 'energy'},
        ],
        'heroMix': {
          'id': 'pl_daily_mood_01',
          'tag': 'BẢN PHỐI MỖI NGÀY',
          'title': 'Bật mood.\nChạm cảm xúc.',
          'subtitle': 'Một chút indie, một trời tự do.',
          'coverUrl': '',
        },
        'tasteMatches': playlists,
        'featuredTracks': [trackJson()],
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
          {
            'slug': 'rnb-soul',
            'name': 'R&B / Soul',
            'subtitle': 'ÊM ÁI & SÂU LẮNG',
            'accentColor': '#DCD3F8',
            'indexLabel': '02',
          },
        ],
      });
    }
    if (path == '/api/v1/search/recent') {
      return ok({
        'items': [
          {
            'id': 'sh_1',
            'targetType': 'playlist',
            'targetId': 'pl_chieu_lo_dang',
            'title': 'Một chiều lơ đãng',
            'subtitle': 'Playlist • mơ.',
            'coverUrl': '',
          },
        ],
      });
    }
    if (path == '/api/v1/search') {
      return ok({
        'tracks': [trackJson()],
        'playlists': const [],
      });
    }
    if (path == '/api/v1/recognize') {
      return ok({'matched': true, 'track': trackJson()});
    }
    if (path == '/api/v1/library') {
      return ok({
        'likedCount': isLiked ? 128 : 127,
        'downloadedCount': 36,
        'playlists': playlists,
        'likedTracks': [trackJson()],
        'downloadedTracks': [trackJson()],
      });
    }
    if (path.startsWith('/api/v1/library/likes/')) {
      isLiked = request.method == 'PUT';
      return ok({'isLiked': isLiked});
    }
    if (path == '/api/v1/playlists' && request.method == 'POST') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final created = {
        'id': 'pl_custom_1',
        'title': body['title'] ?? 'Playlist mới',
        'description': '',
        'curator': 'Của bạn',
        'badge': '',
        'genreLabel': 'Của bạn',
        'trackCount': 0,
        'coverUrl': '',
        'isDownloaded': false,
      };
      playlists.insert(0, created);
      return ok(created, status: 201);
    }
    if (path == '/api/v1/subscriptions/checkout') {
      isPlus = true;
      return ok(userJson());
    }
    if (path.endsWith('/stream')) {
      return ok({
        'streamUrl': 'http://localhost:8080/api/v1/tracks/trk_buoc_qua_mua_co_don/audio',
        'grantedQuality': isPlus ? 'lossless' : 'high',
      });
    }
    if (path.endsWith('/lyrics')) {
      return ok({
        'lines': [
          {'timeMs': 0, 'line': 'Mùa thu đi qua phố vắng...'},
        ],
      });
    }
    return ok({});
  });
}

void main() {
  testWidgets('Dream App renders 4 tabs, MiniPlayer, Search, Library playlist creation, and Dream.plus',
      (WidgetTester tester) async {
    final api = DreamApiClient(
      baseUrl: 'http://localhost:8080',
      httpClient: _buildMockHttpClient(),
    );
    final controller = DreamAppController(api: api);
    addTearDown(controller.dispose);

    await tester.pumpWidget(DreamMusicApp(controller: controller));
    await tester.pumpAndSettle();

    // 1. Verify Discover tab & persistent Mini-Player
    expect(find.text('Bật mood.\nChạm cảm xúc.'), findsOneWidget);
    expect(find.text('Đúng gu của bạn'), findsOneWidget);
    expect(find.text('Bước qua mùa cô đơn'), findsOneWidget);
    expect(controller.isConnected, isTrue);

    // 2. Toggle Play/Pause on Mini-Player
    await tester.tap(find.byKey(const Key('mini_player_play_btn')));
    await tester.pump();
    expect(controller.isPlaying, isFalse);

    // 3. Navigate to Search tab & test audio recognition
    await tester.tap(find.text('Tìm kiếm').last);
    await tester.pumpAndSettle();
    expect(find.text('Khám phá theo gu'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('recognize_melody_card')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('recognize_melody_card')));
    await tester.pumpAndSettle();
    expect(find.text('Đã nhận diện giai điệu'), findsOneWidget);
    await tester.tap(find.text('Đóng'));
    await tester.pumpAndSettle();

    // 4. Navigate to Library tab & create playlist
    await tester.tap(find.text('Thư viện').last);
    await tester.pumpAndSettle();
    expect(find.text('Playlist của bạn'), findsOneWidget);
    await tester.tap(find.byKey(const Key('create_playlist_btn')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('create_playlist_input')), 'Đêm mưa Sài Gòn');
    await tester.tap(find.byKey(const Key('create_playlist_confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Đêm mưa Sài Gòn'), findsOneWidget);

    // 5. Navigate to Profile tab & upgrade to Dream.plus
    await tester.tap(find.text('Cá nhân').last);
    await tester.pumpAndSettle();
    expect(find.text('Minh Anh'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('upgrade_plus_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('upgrade_plus_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Đã kích hoạt Plus ✓'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
