import 'dart:convert';
import 'dart:io';
import 'package:dream_server/dream_server.dart';
import 'package:http/http.dart' as http;
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:test/test.dart';

void main() {
  late HttpServer server;
  late String baseUrl;
  late InMemoryMusicRepository repo;
  late JwtService jwt;

  setUp(() async {
    repo = InMemoryMusicRepository();
    jwt = JwtService(secret: 'test_secret_key_2026');
    final handler = createDreamServerHandler(repository: repo, jwtService: jwt);
    server = await shelf_io.serve(handler, InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://127.0.0.1:${server.port}';
  });

  tearDown(() async {
    await server.close(force: true);
  });

  Future<({String accessToken, String refreshToken})> loginSeedUser() async {
    final res = await http.post(
      Uri.parse('$baseUrl/api/v1/auth/login'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({
        'email': 'minhanh@dreammusic.app',
        'password': 'dream2026',
      }),
    );
    expect(res.statusCode, 200);
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    expect(decoded['success'], isTrue);
    final data = decoded['data'] as Map<String, dynamic>;
    return (
      accessToken: data['accessToken'] as String,
      refreshToken: data['refreshToken'] as String,
    );
  }

  test('health endpoint & malformed JSON handling', () async {
    final healthRes = await http.get(Uri.parse('$baseUrl/health'));
    expect(healthRes.statusCode, 200);
    final body = jsonDecode(healthRes.body) as Map<String, dynamic>;
    expect((body['data'] as Map<String, dynamic>)['status'], 'ok');

    final badJsonRes = await http.post(
      Uri.parse('$baseUrl/api/v1/auth/login'),
      headers: {'content-type': 'application/json'},
      body: '{invalid-json',
    );
    expect(badJsonRes.statusCode, 400);
    final err = (jsonDecode(badJsonRes.body) as Map<String, dynamic>)['error'] as Map<String, dynamic>;
    expect(err['code'], 'INVALID_JSON');
  });

  test('auth register, duplicate checks, token refresh rotation, logout, and password change', () async {
    final unauthRes = await http.get(Uri.parse('$baseUrl/api/v1/users/me'));
    expect(unauthRes.statusCode, 401);

    final regRes = await http.post(
      Uri.parse('$baseUrl/api/v1/auth/register'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({
        'email': 'newuser@dreammusic.app',
        'password': 'password123',
        'displayName': 'Lan Anh',
        'handle': 'lananh.mo',
      }),
    );
    expect(regRes.statusCode, 201);
    final regData = (jsonDecode(regRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    final token1 = regData['accessToken'] as String;
    final refresh1 = regData['refreshToken'] as String;

    // Duplicate email & duplicate handle rejected
    final dupEmail = await http.post(
      Uri.parse('$baseUrl/api/v1/auth/register'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({
        'email': 'newuser@dreammusic.app',
        'password': 'password123',
        'handle': 'other.handle',
      }),
    );
    expect(dupEmail.statusCode, 409);

    final dupHandle = await http.post(
      Uri.parse('$baseUrl/api/v1/auth/register'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({
        'email': 'another@dreammusic.app',
        'password': 'password123',
        'handle': 'lananh.mo',
      }),
    );
    expect(dupHandle.statusCode, 409);

    // Refresh token rotation
    final refreshRes = await http.post(
      Uri.parse('$baseUrl/api/v1/auth/refresh'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'refreshToken': refresh1}),
    );
    expect(refreshRes.statusCode, 200);
    final refreshData = (jsonDecode(refreshRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    final token2 = refreshData['accessToken'] as String;

    // Old refresh token is revoked
    final replayRefresh = await http.post(
      Uri.parse('$baseUrl/api/v1/auth/refresh'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'refreshToken': refresh1}),
    );
    expect(replayRefresh.statusCode, 401);

    // Password change
    final wrongPassRes = await http.patch(
      Uri.parse('$baseUrl/api/v1/users/me/password'),
      headers: {'authorization': 'Bearer $token2', 'content-type': 'application/json'},
      body: jsonEncode({'currentPassword': 'wrong', 'newPassword': 'newpassword99'}),
    );
    expect(wrongPassRes.statusCode, 400);

    final okPassRes = await http.patch(
      Uri.parse('$baseUrl/api/v1/users/me/password'),
      headers: {'authorization': 'Bearer $token2', 'content-type': 'application/json'},
      body: jsonEncode({'currentPassword': 'password123', 'newPassword': 'newpassword99'}),
    );
    expect(okPassRes.statusCode, 200);

    // Logout revokes token
    final logoutRes = await http.post(
      Uri.parse('$baseUrl/api/v1/auth/logout'),
      headers: {'authorization': 'Bearer $token2', 'content-type': 'application/json'},
      body: jsonEncode({}),
    );
    expect(logoutRes.statusCode, 200);

    final afterLogout = await http.get(
      Uri.parse('$baseUrl/api/v1/users/me'),
      headers: {'authorization': 'Bearer $token2'},
    );
    expect(afterLogout.statusCode, 401);
    expect(token1, isNotEmpty);
  });

  test('discover, moods, for-you pagination, and notifications read state', () async {
    final auth = await loginSeedUser();
    final headers = {'authorization': 'Bearer ${auth.accessToken}', 'content-type': 'application/json'};

    final discoverRes = await http.get(Uri.parse('$baseUrl/api/v1/discover?mood=for_you'));
    expect(discoverRes.statusCode, 200);
    final discoverData =
        (jsonDecode(discoverRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect((discoverData['moods'] as List).length, 4);
    expect((discoverData['heroMix'] as Map<String, dynamic>)['tag'], 'BẢN PHỐI MỖI NGÀY');

    final forYouRes = await http.get(Uri.parse('$baseUrl/api/v1/discover/for-you?limit=2&offset=0'));
    expect(forYouRes.statusCode, 200);
    final forYouItems =
        ((jsonDecode(forYouRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['items']
            as List;
    expect(forYouItems.length, 2);

    final ntfRes = await http.get(Uri.parse('$baseUrl/api/v1/notifications'), headers: headers);
    expect(ntfRes.statusCode, 200);
    final ntfItems =
        ((jsonDecode(ntfRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['items'] as List;
    expect(ntfItems.any((n) => (n as Map<String, dynamic>)['unread'] == true), isTrue);

    final markRes = await http.patch(
      Uri.parse('$baseUrl/api/v1/notifications/read'),
      headers: headers,
      body: jsonEncode({}),
    );
    expect(markRes.statusCode, 200);
    final updatedNtf =
        ((jsonDecode(markRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['items'] as List;
    expect(updatedNtf.every((n) => (n as Map<String, dynamic>)['unread'] == false), isTrue);
  });

  test('search, voice search, genres detail, recent history, and recognize', () async {
    final auth = await loginSeedUser();
    final headers = {'authorization': 'Bearer ${auth.accessToken}', 'content-type': 'application/json'};

    final searchRes = await http.get(Uri.parse('$baseUrl/api/v1/search?q=Vũ'));
    expect(searchRes.statusCode, 200);
    final searchData =
        (jsonDecode(searchRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect((searchData['tracks'] as List), isNotEmpty);
    expect((searchData['artists'] as List), isNotEmpty);
    expect((searchData['albums'] as List), isNotEmpty);

    final voiceRes = await http.post(
      Uri.parse('$baseUrl/api/v1/search/voice'),
      headers: headers,
      body: jsonEncode({'transcript': 'Mùa cô đơn'}),
    );
    expect(voiceRes.statusCode, 200);
    final voiceData = (jsonDecode(voiceRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(voiceData['transcript'], 'Mùa cô đơn');
    expect((voiceData['tracks'] as List), isNotEmpty);

    final genreDetailRes = await http.get(Uri.parse('$baseUrl/api/v1/genres/indie-viet'));
    expect(genreDetailRes.statusCode, 200);
    final genreDetail =
        (jsonDecode(genreDetailRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect((genreDetail['tracks'] as List), isNotEmpty);

    final missingGenreRes = await http.get(Uri.parse('$baseUrl/api/v1/genres/unknown-slug'));
    expect(missingGenreRes.statusCode, 404);

    // Recent search add & delete
    final addRecent = await http.post(
      Uri.parse('$baseUrl/api/v1/search/recent'),
      headers: headers,
      body: jsonEncode({
        'targetType': 'track',
        'targetId': 'trk_buoc_qua_mua_co_don',
        'title': 'Bước qua mùa cô đơn',
        'subtitle': 'Vũ.',
      }),
    );
    expect(addRecent.statusCode, 201);
    final addedId = ((jsonDecode(addRecent.body) as Map<String, dynamic>)['data']
        as Map<String, dynamic>)['id'] as String;

    final delItem = await http.delete(
      Uri.parse('$baseUrl/api/v1/search/recent/$addedId'),
      headers: headers,
    );
    expect(delItem.statusCode, 200);

    final recRes = await http.post(
      Uri.parse('$baseUrl/api/v1/recognize'),
      headers: headers,
      body: jsonEncode({'hint': 'Vũ'}),
    );
    expect(recRes.statusCode, 200);
    final recData = (jsonDecode(recRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(recData['matched'], isTrue);
  });

  test('artists follow/unfollow, albums, streaming 206, play history, and player state sync', () async {
    final auth = await loginSeedUser();
    final headers = {'authorization': 'Bearer ${auth.accessToken}', 'content-type': 'application/json'};

    // Artist & Follow
    final artistRes = await http.get(Uri.parse('$baseUrl/api/v1/artists/art_vu'), headers: headers);
    expect(artistRes.statusCode, 200);
    final artistData = (jsonDecode(artistRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(artistData['isFollowing'], isTrue);
    expect((artistData['topTracks'] as List), isNotEmpty);

    final followRes = await http.post(
      Uri.parse('$baseUrl/api/v1/artists/art_ngot/follow'),
      headers: headers,
    );
    expect(followRes.statusCode, 200);

    final albumRes = await http.get(Uri.parse('$baseUrl/api/v1/albums/alb_mot_van_nam'));
    expect(albumRes.statusCode, 200);
    final albumData = (jsonDecode(albumRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(albumData['title'], 'Một Vạn Năm');
    expect((albumData['tracks'] as List), isNotEmpty);

    // HTTP audio stream 200 & 206
    final streamMetaRes = await http.get(
      Uri.parse('$baseUrl/api/v1/tracks/trk_buoc_qua_mua_co_don/stream?quality=auto'),
      headers: headers,
    );
    expect(streamMetaRes.statusCode, 200);
    final streamUrl = ((jsonDecode(streamMetaRes.body) as Map<String, dynamic>)['data']
        as Map<String, dynamic>)['streamUrl'] as String;

    final rangeRes = await http.get(Uri.parse(streamUrl), headers: {'range': 'bytes=0-43'});
    expect(rangeRes.statusCode, 206);
    expect(String.fromCharCodes(rangeRes.bodyBytes.sublist(0, 4)), 'RIFF');

    // Play events & listening history
    final playRes = await http.post(
      Uri.parse('$baseUrl/api/v1/tracks/trk_buoc_qua_mua_co_don/play-events'),
      headers: headers,
      body: jsonEncode({'playedMs': 45000, 'source': 'discover'}),
    );
    expect(playRes.statusCode, 200);

    final historyRes = await http.get(Uri.parse('$baseUrl/api/v1/history'), headers: headers);
    expect(historyRes.statusCode, 200);
    final historyItems =
        ((jsonDecode(historyRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['items']
            as List;
    expect(historyItems.length, 1);

    // Player state sync
    final putPlayer = await http.put(
      Uri.parse('$baseUrl/api/v1/player/state'),
      headers: headers,
      body: jsonEncode({
        'currentTrackId': 'trk_troi_giua_thanh_pho',
        'positionMs': 91000,
        'isPlaying': true,
        'queueTrackIds': ['trk_troi_giua_thanh_pho', 'trk_buoc_qua_mua_co_don'],
      }),
    );
    expect(putPlayer.statusCode, 200);

    final getPlayer = await http.get(Uri.parse('$baseUrl/api/v1/player/state'), headers: headers);
    final playerState = (jsonDecode(getPlayer.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(playerState['currentTrackId'], 'trk_troi_giua_thanh_pho');
    expect(playerState['positionMs'], 91000);
  });

  test('library likes, downloads, playlist CRUD with ownership checks, and Dream.plus lifecycle', () async {
    final auth = await loginSeedUser();
    final headers = {'authorization': 'Bearer ${auth.accessToken}', 'content-type': 'application/json'};

    // 404 on unknown track like
    final unknownLike = await http.put(
      Uri.parse('$baseUrl/api/v1/library/likes/trk_does_not_exist'),
      headers: headers,
    );
    expect(unknownLike.statusCode, 404);

    // Create, update, add track, remove track, delete playlist
    final createPl = await http.post(
      Uri.parse('$baseUrl/api/v1/playlists'),
      headers: headers,
      body: jsonEncode({'title': 'Đêm mưa Hà Nội'}),
    );
    expect(createPl.statusCode, 201);
    final plId = ((jsonDecode(createPl.body) as Map<String, dynamic>)['data']
        as Map<String, dynamic>)['id'] as String;

    final patchPl = await http.patch(
      Uri.parse('$baseUrl/api/v1/playlists/$plId'),
      headers: headers,
      body: jsonEncode({'title': 'Đêm mưa Sài Gòn', 'description': 'Indie chill'}),
    );
    expect(patchPl.statusCode, 200);
    expect(
      ((jsonDecode(patchPl.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['title'],
      'Đêm mưa Sài Gòn',
    );

    final addTrack = await http.post(
      Uri.parse('$baseUrl/api/v1/playlists/$plId/tracks'),
      headers: headers,
      body: jsonEncode({'trackId': 'trk_buoc_qua_mua_co_don'}),
    );
    expect(addTrack.statusCode, 200);
    expect(
      (((jsonDecode(addTrack.body) as Map<String, dynamic>)['data']
          as Map<String, dynamic>)['tracks'] as List)
          .length,
      1,
    );

    // Download entire playlist
    final dlPl = await http.post(
      Uri.parse('$baseUrl/api/v1/playlists/$plId/download'),
      headers: headers,
      body: jsonEncode({}),
    );
    expect(dlPl.statusCode, 200);
    expect(
      ((jsonDecode(dlPl.body) as Map<String, dynamic>)['data']
          as Map<String, dynamic>)['isDownloaded'],
      isTrue,
    );

    final removeTrack = await http.delete(
      Uri.parse('$baseUrl/api/v1/playlists/$plId/tracks/trk_buoc_qua_mua_co_don'),
      headers: headers,
    );
    expect(removeTrack.statusCode, 200);
    expect(
      (((jsonDecode(removeTrack.body) as Map<String, dynamic>)['data']
          as Map<String, dynamic>)['tracks'] as List)
          .length,
      0,
    );

    // Editorial playlist cannot be deleted by user -> 403 Forbidden
    final forbiddenDel = await http.delete(
      Uri.parse('$baseUrl/api/v1/playlists/pl_daily_mood_01'),
      headers: headers,
    );
    expect(forbiddenDel.statusCode, 403);

    final okDel = await http.delete(
      Uri.parse('$baseUrl/api/v1/playlists/$plId'),
      headers: headers,
    );
    expect(okDel.statusCode, 200);

    // Subscriptions plans, checkout & cancel
    final plansRes = await http.get(Uri.parse('$baseUrl/api/v1/subscriptions/plans'));
    expect(plansRes.statusCode, 200);
    expect(
      (((jsonDecode(plansRes.body) as Map<String, dynamic>)['data']
          as Map<String, dynamic>)['items'] as List)
          .length,
      4,
    );

    final plusRes = await http.post(
      Uri.parse('$baseUrl/api/v1/subscriptions/checkout'),
      headers: headers,
      body: jsonEncode({'planCode': 'dream_plus_monthly'}),
    );
    expect(plusRes.statusCode, 200);

    final losslessStream = await http.get(
      Uri.parse('$baseUrl/api/v1/tracks/trk_buoc_qua_mua_co_don/stream?quality=lossless'),
      headers: headers,
    );
    expect(
      ((jsonDecode(losslessStream.body) as Map<String, dynamic>)['data']
          as Map<String, dynamic>)['grantedQuality'],
      'lossless',
    );

    final cancelRes = await http.post(
      Uri.parse('$baseUrl/api/v1/subscriptions/cancel'),
      headers: headers,
    );
    expect(cancelRes.statusCode, 200);
    expect(
      (((jsonDecode(cancelRes.body) as Map<String, dynamic>)['data']
          as Map<String, dynamic>)['subscription'] as Map<String, dynamic>)['tier'],
      'free',
    );
  });

  test('Dream.plus QR payment order lifecycle (create, status, confirm, cancel)', () async {
    final auth = await loginSeedUser();
    final headers = {'authorization': 'Bearer ${auth.accessToken}', 'content-type': 'application/json'};

    // Create VietQR order for yearly plan
    final createRes = await http.post(
      Uri.parse('$baseUrl/api/v1/subscriptions/qr-orders'),
      headers: headers,
      body: jsonEncode({'planCode': 'dream_plus_yearly', 'paymentMethod': 'vietqr'}),
    );
    expect(createRes.statusCode, 201);
    final order = (jsonDecode(createRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    final orderId = order['id'] as String;
    expect(order['amountVnd'], 590000);
    expect(order['status'], 'pending');
    expect(order['qrPayload'], contains('DREAMPLUS'));

    // Poll order status
    final getRes = await http.get(
      Uri.parse('$baseUrl/api/v1/subscriptions/qr-orders/$orderId'),
      headers: headers,
    );
    expect(getRes.statusCode, 200);
    expect(((jsonDecode(getRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['status'], 'pending');

    // Confirm QR payment -> activates Dream.plus + unlocks lossless
    final confirmRes = await http.post(
      Uri.parse('$baseUrl/api/v1/subscriptions/qr-orders/$orderId/confirm'),
      headers: headers,
      body: jsonEncode({}),
    );
    expect(confirmRes.statusCode, 200);
    final confirmData = (jsonDecode(confirmRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect((confirmData['order'] as Map<String, dynamic>)['status'], 'paid');
    expect(((confirmData['user'] as Map<String, dynamic>)['subscription'] as Map<String, dynamic>)['tier'], 'plus');

    // Cancel a fresh order -> confirming cancelled order returns 409 Conflict
    final order2Res = await http.post(
      Uri.parse('$baseUrl/api/v1/subscriptions/qr-orders'),
      headers: headers,
      body: jsonEncode({'planCode': 'dream_plus_student', 'paymentMethod': 'momo_qr'}),
    );
    final order2Id =
        ((jsonDecode(order2Res.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['id']
            as String;

    final cancelOrderRes = await http.post(
      Uri.parse('$baseUrl/api/v1/subscriptions/qr-orders/$order2Id/cancel'),
      headers: headers,
      body: jsonEncode({}),
    );
    expect(cancelOrderRes.statusCode, 200);
    expect(
      ((jsonDecode(cancelOrderRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['status'],
      'cancelled',
    );

    final confirmCancelledRes = await http.post(
      Uri.parse('$baseUrl/api/v1/subscriptions/qr-orders/$order2Id/confirm'),
      headers: headers,
      body: jsonEncode({}),
    );
    expect(confirmCancelledRes.statusCode, 409);
  });
}
