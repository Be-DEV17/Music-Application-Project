import 'dart:convert';
import 'package:dream_music/main.dart';
import 'package:dream_music/services/dream_api_client.dart';
import 'package:dream_music/state/dream_app_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

http.Client _buildMockHttpClient() {
  var isPlus = false;
  var isLiked = true;
  var isDownloaded = true;
  final List<Map<String, dynamic>> playlists = [
    {
      'id': 'pl_chieu_lo_dang',
      'ownerId': 'usr_mo_curator',
      'title': 'Một chiều lơ đãng',
      'description': 'Nhạc indie nhẹ nhàng',
      'curator': 'mơ.',
      'badge': 'INDIE VIỆT',
      'genreLabel': 'Indie Việt',
      'trackCount': 24,
      'coverUrl': '',
      'isDownloaded': true,
      'isEditorial': true,
      'isPublic': true,
      'trackIds': ['trk_buoc_qua_mua_co_don'],
    },
    {
      'id': 'pl_troi_giua_thanh_pho',
      'ownerId': 'usr_mo_curator',
      'title': 'Trôi giữa thành phố',
      'description': 'R&B đêm khuya',
      'curator': 'mơ.',
      'badge': 'LATE NIGHT',
      'genreLabel': 'R&B, Soul',
      'trackCount': 32,
      'coverUrl': '',
      'isDownloaded': true,
      'isEditorial': true,
      'isPublic': true,
      'trackIds': ['trk_buoc_qua_mua_co_don'],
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
        'isDownloaded': isDownloaded,
      };

  Map<String, dynamic> hydratePlaylist(Map<String, dynamic> p) {
    final ids = (p['trackIds'] as List<dynamic>? ?? const []);
    final tracks = ids.isNotEmpty ? [trackJson()] : <Map<String, dynamic>>[];
    return {
      ...p,
      'tracks': tracks,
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
        'likedCount': isLiked ? 1 : 0,
        'downloadedCount': isDownloaded ? 1 : 0,
        'playlists': playlists,
        'likedTracks': isLiked ? [trackJson()] : const [],
        'downloadedTracks': isDownloaded ? [trackJson()] : const [],
        'artists': const [],
        'albums': const [],
      });
    }
    if (path == '/api/v1/library/likes') {
      return ok({'items': isLiked ? [trackJson()] : const []});
    }
    if (path.startsWith('/api/v1/library/likes/')) {
      isLiked = request.method == 'PUT';
      return ok({'isLiked': isLiked});
    }
    if (path == '/api/v1/library/downloads') {
      return ok({'items': isDownloaded ? [trackJson()] : const []});
    }
    if (path.startsWith('/api/v1/library/downloads/') && path.endsWith('/authorize')) {
      isDownloaded = true;
      return ok({'isDownloaded': true});
    }
    if (path.startsWith('/api/v1/library/downloads/') && request.method == 'DELETE') {
      isDownloaded = false;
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
      pl['trackCount'] = ids.length;
      return ok(hydratePlaylist(pl));
    }
    if (path.contains('/tracks/') && path.startsWith('/api/v1/playlists/') && request.method == 'DELETE') {
      final parts = path.split('/');
      final plId = parts[4];
      final trackId = parts[6];
      final pl = playlists.firstWhere((p) => p['id'] == plId);
      final ids = (pl['trackIds'] as List<dynamic>);
      ids.remove(trackId);
      pl['trackCount'] = ids.length;
      return ok(hydratePlaylist(pl));
    }
    if (path.startsWith('/api/v1/playlists/') && request.method == 'PATCH') {
      final plId = path.split('/')[4];
      final pl = playlists.firstWhere((p) => p['id'] == plId);
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      if (body['title'] != null) pl['title'] = body['title'];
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
            'code': 'free',
            'name': 'Dream Free',
            'priceVnd': 0,
            'interval': 'forever',
            'badge': 'Mặc định',
            'features': ['Nghe nhạc chuẩn 256kbps'],
          },
          {
            'code': 'dream_plus_monthly',
            'name': 'Dream.plus Tháng',
            'priceVnd': 59000,
            'interval': 'month',
            'badge': 'Phổ biến',
            'features': ['Không quảng cáo', 'Nhạc Lossless FLAC'],
          },
          {
            'code': 'dream_plus_yearly',
            'name': 'Dream.plus Năm',
            'priceVnd': 590000,
            'interval': 'year',
            'badge': 'Tiết kiệm 17%',
            'features': ['Không quảng cáo', 'Nhạc Lossless FLAC'],
          },
        ],
      });
    }
    if (path == '/api/v1/subscriptions/qr-orders' && request.method == 'POST') {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      final planCode = body['planCode'] as String? ?? 'dream_plus_monthly';
      final isYearly = planCode == 'dream_plus_yearly';
      return ok({
        'id': 'ord_mock_1',
        'planCode': planCode,
        'planName': isYearly ? 'Dream.plus Năm' : 'Dream.plus Tháng',
        'amountVnd': isYearly ? 590000 : 59000,
        'paymentMethod': body['paymentMethod'] ?? 'vietqr',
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
  testWidgets(
      'Dream App renders 4 tabs, MiniPlayer, Search, interactive Library (Liked, Downloaded, Playlist CRUD), and Dream.plus QR payment',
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

    // 4. Navigate to Library tab -> open Liked, open Downloaded, create & manipulate Playlist
    await tester.tap(find.text('Thư viện').last);
    await tester.pumpAndSettle();
    expect(find.text('Playlist của bạn'), findsOneWidget);

    // 4a. Open Đã yêu thích
    await tester.tap(find.byKey(const Key('library_liked_card')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('collection_track_trk_buoc_qua_mua_co_don')), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // 4b. Open Đã tải xuống & remove download
    await tester.tap(find.byKey(const Key('library_downloaded_card')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('collection_download_trk_buoc_qua_mua_co_don')), findsOneWidget);
    await tester.tap(find.byKey(const Key('collection_download_trk_buoc_qua_mua_co_don')));
    await tester.pumpAndSettle();
    expect(find.text('Chưa có bài hát tải xuống ngoại tuyến.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // 4c. Create playlist & open Playlist Detail to add/remove track
    await tester.tap(find.byKey(const Key('create_playlist_btn')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('create_playlist_input')), 'Đêm mưa Sài Gòn');
    await tester.tap(find.byKey(const Key('create_playlist_confirm')));
    await tester.pumpAndSettle();
    expect(find.text('Đêm mưa Sài Gòn'), findsOneWidget);

    await tester.tap(find.byKey(const Key('playlist_row_pl_custom_1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('playlist_add_track_btn')), findsOneWidget);
    await tester.tap(find.byKey(const Key('playlist_add_track_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Thêm').first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('playlist_track_trk_buoc_qua_mua_co_don')), findsOneWidget);

    await tester.tap(find.byKey(const Key('remove_track_trk_buoc_qua_mua_co_don')));
    await tester.pumpAndSettle();
    expect(find.text('Playlist này chưa có bài hát nào.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // 5. Navigate to Profile tab -> open Dream.plus QR Payment page & complete checkout
    await tester.tap(find.text('Cá nhân').last);
    await tester.pumpAndSettle();
    expect(find.text('Minh Anh'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('upgrade_plus_btn')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('upgrade_plus_btn')));
    await tester.pumpAndSettle();

    expect(find.text('Nâng cấp Dream.plus'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('plan_card_dream_plus_yearly')));
    await tester.tap(find.byKey(const Key('plan_card_dream_plus_yearly')));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('generate_qr_order_btn')));
    await tester.tap(find.byKey(const Key('generate_qr_order_btn')));
    await tester.pumpAndSettle();

    expect(find.text('Quét mã QR để thanh toán'), findsOneWidget);
    expect(find.byKey(const Key('vietqr_code_widget')), findsOneWidget);
    expect(find.text('DREAMPLUS ORDMOCK1'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('confirm_qr_payment_btn')));
    await tester.tap(find.byKey(const Key('confirm_qr_payment_btn')));
    await tester.pumpAndSettle();

    expect(find.text('Thanh toán thành công!'), findsOneWidget);
    await tester.tap(find.byKey(const Key('qr_done_back_btn')));
    await tester.pumpAndSettle();
    expect(find.text('Đã kích hoạt Plus ✓'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
