import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:dream_server/dream_server.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:test/test.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

Uint8List _fakeMp3Bytes([int length = 2048]) {
  final bytes = Uint8List(length);
  bytes[0] = 0x49; // 'I'
  bytes[1] = 0x44; // 'D'
  bytes[2] = 0x33; // '3'
  for (var i = 3; i < length; i++) {
    bytes[i] = (i * 17) & 0xFF;
  }
  return bytes;
}

void main() {
  late HttpServer server;
  late String baseUrl;
  late InMemoryMusicRepository repo;
  late JwtService jwt;
  late Directory tempStorageDir;
  late LocalAudioFileStorage storage;

  setUp(() async {
    tempStorageDir = await Directory.systemTemp.createTemp('dream_audio_test_');
    storage = LocalAudioFileStorage(baseDir: tempStorageDir.path);
    repo = InMemoryMusicRepository();
    jwt = JwtService(secret: 'test_secret_key_2026');
    final jamendoMock = JamendoCatalogService(
      httpClient: MockClient((request) async {
        final cid = request.url.queryParameters['client_id'] ?? '';
        if (cid == 'bad_id') {
          return http.Response(
            jsonEncode({
              'headers': {'status': 'failed', 'error_message': 'Invalid client_id'},
              'results': const [],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'headers': {'status': 'success', 'code': 0, 'results_count': 1},
            'results': [
              {
                'id': '1848357',
                'name': 'mañana será tarde',
                'duration': 272,
                'artist_id': '421168',
                'artist_name': 'fankel',
                'album_id': '368084',
                'album_name': 'mañana será tarde',
                'image': 'https://usercontent.jamendo.com?id=368084',
                'audio': 'https://prod-1.storage.jamendo.com/?trackid=1848357&format=mp32',
              },
            ],
          }),
          200,
        );
      }),
    );
    final audiusMock = AudiusCatalogService(
      httpClient: MockClient((_) async => http.Response(jsonEncode({'data': const []}), 200)),
    );
    final chartMock = DeezerItunesCatalogService(
      httpClient: MockClient((_) async => http.Response(jsonEncode({'data': const [], 'results': const []}), 200)),
    );
    final handler = createDreamServerHandler(
      repository: repo,
      jwtService: jwt,
      audioStorage: storage,
      jamendoService: jamendoMock,
      audiusService: audiusMock,
      chartService: chartMock,
    );
    server = await shelf_io.serve(handler, InternetAddress.loopbackIPv4, 0);
    baseUrl = 'http://127.0.0.1:${server.port}';
  });

  tearDown(() async {
    await server.close(force: true);
    if (await tempStorageDir.exists()) {
      await tempStorageDir.delete(recursive: true);
    }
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
    final data = (jsonDecode(res.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    return (
      accessToken: data['accessToken'] as String,
      refreshToken: data['refreshToken'] as String,
    );
  }

  Future<({String accessToken, String refreshToken})> registerUser(
    String email,
    String handle,
    String displayName,
  ) async {
    final res = await http.post(
      Uri.parse('$baseUrl/api/v1/auth/register'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({
        'email': email,
        'password': 'password123',
        'displayName': displayName,
        'handle': handle,
      }),
    );
    expect(res.statusCode, 201);
    final data = (jsonDecode(res.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    return (
      accessToken: data['accessToken'] as String,
      refreshToken: data['refreshToken'] as String,
    );
  }

  Future<Map<String, dynamic>> uploadAudio(
    String accessToken, {
    required String filename,
    required List<int> bytes,
    String title = 'My Real Song',
    String artistName = 'Minh Anh',
    String visibility = 'private',
    String genreSlug = 'indie-viet',
  }) async {
    final req = http.MultipartRequest(
      'POST',
      Uri.parse('$baseUrl/api/v1/tracks/upload'),
    );
    req.headers['authorization'] = 'Bearer $accessToken';
    req.fields['title'] = title;
    req.fields['artistName'] = artistName;
    req.fields['visibility'] = visibility;
    req.fields['genreSlug'] = genreSlug;
    req.files.add(http.MultipartFile.fromBytes('file', bytes, filename: filename));

    final streamed = await req.send();
    final res = await http.Response.fromStream(streamed);
    return {'status': res.statusCode, 'body': jsonDecode(res.body) as Map<String, dynamic>};
  }

  test('clean startup has zero sample tracks and handles malformed JSON', () async {
    final healthRes = await http.get(Uri.parse('$baseUrl/health'));
    expect(healthRes.statusCode, 200);

    final discoverRes = await http.get(Uri.parse('$baseUrl/api/v1/discover?mood=for_you'));
    expect(discoverRes.statusCode, 200);
    final discoverData =
        (jsonDecode(discoverRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(discoverData['heroMix'], isNull);
    expect((discoverData['featuredTracks'] as List), isEmpty);
    expect((discoverData['tasteMatches'] as List), isEmpty);

    final badJsonRes = await http.post(
      Uri.parse('$baseUrl/api/v1/auth/login'),
      headers: {'content-type': 'application/json'},
      body: '{invalid-json',
    );
    expect(badJsonRes.statusCode, 400);
  });

  test('account DB sessions: register, duplicate checks, refresh rotation, list/revoke sessions, password change', () async {
    final unauthRes = await http.get(Uri.parse('$baseUrl/api/v1/users/me'));
    expect(unauthRes.statusCode, 401);

    final userA = await registerUser('lananh@dreammusic.app', 'lananh.mo', 'Lan Anh');
    final token1 = userA.accessToken;
    final refresh1 = userA.refreshToken;

    // List active DB sessions
    final sessRes = await http.get(
      Uri.parse('$baseUrl/api/v1/auth/sessions'),
      headers: {'authorization': 'Bearer $token1'},
    );
    expect(sessRes.statusCode, 200);
    expect(
      (((jsonDecode(sessRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['items']
              as List)
          .length,
      1,
    );

    // Refresh token rotation
    final refreshRes = await http.post(
      Uri.parse('$baseUrl/api/v1/auth/refresh'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'refreshToken': refresh1}),
    );
    expect(refreshRes.statusCode, 200);
    final refreshData =
        (jsonDecode(refreshRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    final token2 = refreshData['accessToken'] as String;

    // Replay old refresh token fails (session revoked in DB)
    final replayRes = await http.post(
      Uri.parse('$baseUrl/api/v1/auth/refresh'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'refreshToken': refresh1}),
    );
    expect(replayRes.statusCode, 401);

    // Password change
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
      body: jsonEncode({'refreshToken': refreshData['refreshToken']}),
    );
    expect(logoutRes.statusCode, 200);
    final afterLogout = await http.get(
      Uri.parse('$baseUrl/api/v1/users/me'),
      headers: {'authorization': 'Bearer $token2'},
    );
    expect(afterLogout.statusCode, 401);
  });

  test('per-user audio file upload, byte-range 206 streaming, file download, isolation, and delete', () async {
    final userA = await loginSeedUser();
    final userB = await registerUser('userb@dreammusic.app', 'userb.mo', 'User B');
    final mp3Bytes = _fakeMp3Bytes(4096);

    // Reject unsupported extension
    final badUpload = await uploadAudio(
      userA.accessToken,
      filename: 'notes.txt',
      bytes: utf8.encode('hello'),
    );
    expect(badUpload['status'], 400);

    // User A uploads a PRIVATE track
    final privUpload = await uploadAudio(
      userA.accessToken,
      filename: 'dem_mua.mp3',
      bytes: mp3Bytes,
      title: 'Đêm mưa riêng tư',
      visibility: 'private',
    );
    expect(privUpload['status'], 201);
    final privTrack =
        (privUpload['body'] as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    final privId = privTrack['id'] as String;
    expect(privTrack['visibility'], 'private');
    expect(privTrack['fileSizeBytes'], 4096);
    expect(privTrack['isOwner'], isTrue);

    // User A uploads a PUBLIC track
    final pubUpload = await uploadAudio(
      userA.accessToken,
      filename: 'nang_chieu.mp3',
      bytes: mp3Bytes,
      title: 'Nắng chiều công khai',
      visibility: 'public',
    );
    expect(pubUpload['status'], 201);
    final pubId = ((pubUpload['body'] as Map<String, dynamic>)['data']
        as Map<String, dynamic>)['id'] as String;

    // User A sees 2 uploaded tracks in /tracks/mine
    final mineRes = await http.get(
      Uri.parse('$baseUrl/api/v1/tracks/mine'),
      headers: {'authorization': 'Bearer ${userA.accessToken}'},
    );
    expect(mineRes.statusCode, 200);
    expect(
      (((jsonDecode(mineRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['items']
              as List)
          .length,
      2,
    );

    // Stream metadata + real 206 Partial Content byte-range from disk
    final streamMetaRes = await http.get(
      Uri.parse('$baseUrl/api/v1/tracks/$privId/stream'),
      headers: {'authorization': 'Bearer ${userA.accessToken}'},
    );
    expect(streamMetaRes.statusCode, 200);
    final streamData =
        (jsonDecode(streamMetaRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    final streamUrl = streamData['streamUrl'] as String;
    expect(streamData['format'], 'audio/mpeg');

    final headRes = await http.head(Uri.parse(streamUrl));
    expect(headRes.statusCode, 200);
    expect(headRes.headers['content-length'], '4096');
    expect(headRes.headers['accept-ranges'], 'bytes');
    expect(headRes.headers['cache-control'], 'no-transform');
    expect(headRes.bodyBytes, isEmpty);

    final rangeRes = await http.get(
      Uri.parse(streamUrl),
      headers: {'range': 'bytes=0-127'},
    );
    expect(rangeRes.statusCode, 206);
    expect(rangeRes.bodyBytes, mp3Bytes.sublist(0, 128));
    expect(rangeRes.headers['content-type'], 'audio/mpeg');
    expect(rangeRes.headers['content-range'], 'bytes 0-127/4096');
    expect(rangeRes.headers['cache-control'], 'no-transform');

    final openRangeRes = await http.get(
      Uri.parse(streamUrl),
      headers: {'range': 'bytes=0-'},
    );
    expect(openRangeRes.statusCode, 206);
    expect(openRangeRes.bodyBytes, mp3Bytes);
    expect(openRangeRes.headers['content-range'], 'bytes 0-4095/4096');

    // Download file attachment & verify added to User A's downloads
    final dlRes = await http.get(
      Uri.parse('$baseUrl/api/v1/tracks/$privId/download'),
      headers: {'authorization': 'Bearer ${userA.accessToken}'},
    );
    expect(dlRes.statusCode, 200);
    expect(dlRes.bodyBytes, mp3Bytes);
    expect(dlRes.headers['content-disposition'], contains('dem_mua.mp3'));

    final myDlsRes = await http.get(
      Uri.parse('$baseUrl/api/v1/library/downloads'),
      headers: {'authorization': 'Bearer ${userA.accessToken}'},
    );
    expect(
      (((jsonDecode(myDlsRes.body) as Map<String, dynamic>)['data']
          as Map<String, dynamic>)['items'] as List)
          .length,
      1,
    );

    // User B CANNOT see or stream User A's PRIVATE track
    final userBGetPriv = await http.get(
      Uri.parse('$baseUrl/api/v1/tracks/$privId'),
      headers: {'authorization': 'Bearer ${userB.accessToken}'},
    );
    expect(userBGetPriv.statusCode, 404);

    // User B CAN see and stream User A's PUBLIC track, but CANNOT edit or delete it (403)
    final userBGetPub = await http.get(
      Uri.parse('$baseUrl/api/v1/tracks/$pubId'),
      headers: {'authorization': 'Bearer ${userB.accessToken}'},
    );
    expect(userBGetPub.statusCode, 200);
    final userBTrackData =
        (jsonDecode(userBGetPub.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(userBTrackData['isOwner'], isFalse);

    final userBDelPub = await http.delete(
      Uri.parse('$baseUrl/api/v1/tracks/$pubId'),
      headers: {'authorization': 'Bearer ${userB.accessToken}'},
    );
    expect(userBDelPub.statusCode, 403);

    // User A edits visibility and deletes private track -> physical file & DB removed
    final patchRes = await http.patch(
      Uri.parse('$baseUrl/api/v1/tracks/$privId'),
      headers: {'authorization': 'Bearer ${userA.accessToken}', 'content-type': 'application/json'},
      body: jsonEncode({'title': 'Đêm mưa đổi tên', 'visibility': 'public'}),
    );
    expect(patchRes.statusCode, 200);

    final delRes = await http.delete(
      Uri.parse('$baseUrl/api/v1/tracks/$privId'),
      headers: {'authorization': 'Bearer ${userA.accessToken}'},
    );
    expect(delRes.statusCode, 200);

    final afterDelStream = await http.get(
      Uri.parse('$baseUrl/api/v1/tracks/$privId/audio'),
      headers: {'authorization': 'Bearer ${userA.accessToken}'},
    );
    expect(afterDelStream.statusCode, 404);
  });

  test('library playlists, likes, Dream.plus QR payment, and play history on uploaded track', () async {
    final userA = await loginSeedUser();
    final headers = {'authorization': 'Bearer ${userA.accessToken}', 'content-type': 'application/json'};

    final upload = await uploadAudio(
      userA.accessToken,
      filename: 'track_1.wav',
      bytes: _fakeMp3Bytes(1024),
      title: 'Giai điệu đầu tiên',
      visibility: 'public',
    );
    final trackId =
        ((upload['body'] as Map<String, dynamic>)['data'] as Map<String, dynamic>)['id'] as String;

    // Like & Create playlist & add/download/remove track
    final likeRes = await http.put(
      Uri.parse('$baseUrl/api/v1/library/likes/$trackId'),
      headers: headers,
    );
    expect(likeRes.statusCode, 200);

    final createPl = await http.post(
      Uri.parse('$baseUrl/api/v1/playlists'),
      headers: headers,
      body: jsonEncode({'title': 'Playlist Thật'}),
    );
    expect(createPl.statusCode, 201);
    final plId = ((jsonDecode(createPl.body) as Map<String, dynamic>)['data']
        as Map<String, dynamic>)['id'] as String;

    final addTrack = await http.post(
      Uri.parse('$baseUrl/api/v1/playlists/$plId/tracks'),
      headers: headers,
      body: jsonEncode({'trackId': trackId}),
    );
    expect(addTrack.statusCode, 200);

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

    // QR Payment order -> Confirm -> Lossless
    final qrRes = await http.post(
      Uri.parse('$baseUrl/api/v1/subscriptions/qr-orders'),
      headers: headers,
      body: jsonEncode({'planCode': 'dream_plus_yearly', 'paymentMethod': 'vietqr'}),
    );
    expect(qrRes.statusCode, 201);
    final orderId =
        ((jsonDecode(qrRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['id']
            as String;

    final confirmRes = await http.post(
      Uri.parse('$baseUrl/api/v1/subscriptions/qr-orders/$orderId/confirm'),
      headers: headers,
      body: jsonEncode({}),
    );
    expect(confirmRes.statusCode, 200);

    final losslessStream = await http.get(
      Uri.parse('$baseUrl/api/v1/tracks/$trackId/stream?quality=lossless'),
      headers: headers,
    );
    expect(
      ((jsonDecode(losslessStream.body) as Map<String, dynamic>)['data']
          as Map<String, dynamic>)['grantedQuality'],
      'lossless',
    );
  });

  test('per-user isolation + listen together rooms + public/private profile tracks', () async {
    Future<({String userId, String accessToken})> loginOrRegister(
      String email,
      String handle,
      String displayName,
    ) async {
      final res = await http.post(
        Uri.parse('$baseUrl/api/v1/auth/register'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({
          'email': email,
          'password': 'password123',
          'displayName': displayName,
          'handle': handle,
        }),
      );
      expect(res.statusCode, 201);
      final data =
          (jsonDecode(res.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      final user = data['user'] as Map<String, dynamic>;
      return (
        userId: user['id'] as String,
        accessToken: data['accessToken'] as String,
      );
    }

    final userA = await loginOrRegister('hosta@dreammusic.app', 'hosta', 'Host A');
    final userB = await loginOrRegister('guestb@dreammusic.app', 'guestb', 'Guest B');
    final mp3 = _fakeMp3Bytes(2048);

    // User A uploads 1 private & 1 public track and downloads 1 track
    final privUp = await uploadAudio(
      userA.accessToken,
      filename: 'a_priv.mp3',
      bytes: mp3,
      title: 'Nhạc riêng của A',
      visibility: 'private',
    );
    final pubUp = await uploadAudio(
      userA.accessToken,
      filename: 'a_pub.mp3',
      bytes: mp3,
      title: 'Nhạc công khai của A',
      visibility: 'public',
    );
    final privId =
        ((privUp['body'] as Map<String, dynamic>)['data'] as Map<String, dynamic>)['id'] as String;
    final pubId =
        ((pubUp['body'] as Map<String, dynamic>)['data'] as Map<String, dynamic>)['id'] as String;

    // User A creates a playlist & downloads privId -> strictly isolated from User B
    await http.post(
      Uri.parse('$baseUrl/api/v1/playlists'),
      headers: {'authorization': 'Bearer ${userA.accessToken}', 'content-type': 'application/json'},
      body: jsonEncode({'title': 'Playlist Riêng A'}),
    );
    await http.post(
      Uri.parse('$baseUrl/api/v1/library/downloads/$privId/authorize'),
      headers: {'authorization': 'Bearer ${userA.accessToken}'},
    );

    final discB = await http.get(
      Uri.parse('$baseUrl/api/v1/discover?mood=for_you'),
      headers: {'authorization': 'Bearer ${userB.accessToken}'},
    );
    final discBData =
        (jsonDecode(discB.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect((discBData['featuredTracks'] as List), isEmpty);
    expect((discBData['tasteMatches'] as List), isEmpty);

    final dlB = await http.get(
      Uri.parse('$baseUrl/api/v1/library/downloads'),
      headers: {'authorization': 'Bearer ${userB.accessToken}'},
    );
    expect(
      (((jsonDecode(dlB.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['items']
          as List),
      isEmpty,
    );

    // Public profile view: User A sees both (2), User B sees only public (1)
    final profSelf = await http.get(
      Uri.parse('$baseUrl/api/v1/users/${userA.userId}/profile'),
      headers: {'authorization': 'Bearer ${userA.accessToken}'},
    );
    expect(
      (((jsonDecode(profSelf.body) as Map<String, dynamic>)['data']
          as Map<String, dynamic>)['tracks'] as List)
          .length,
      2,
    );
    final profOther = await http.get(
      Uri.parse('$baseUrl/api/v1/users/${userA.userId}/profile'),
      headers: {'authorization': 'Bearer ${userB.accessToken}'},
    );
    final otherTracks = ((jsonDecode(profOther.body) as Map<String, dynamic>)['data']
        as Map<String, dynamic>)['tracks'] as List;
    expect(otherTracks.length, 1);
    expect((otherTracks.first as Map<String, dynamic>)['id'], pubId);

    // Listen Together Room: User A creates, User B joins by code
    final createRoom = await http.post(
      Uri.parse('$baseUrl/api/v1/rooms'),
      headers: {'authorization': 'Bearer ${userA.accessToken}', 'content-type': 'application/json'},
      body: jsonEncode({'name': 'Phòng Đêm Khuya'}),
    );
    expect(createRoom.statusCode, 201);
    final roomData =
        (jsonDecode(createRoom.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    final roomId = roomData['id'] as String;
    final code = roomData['code'] as String;

    final joinRoom = await http.post(
      Uri.parse('$baseUrl/api/v1/rooms/join'),
      headers: {'authorization': 'Bearer ${userB.accessToken}', 'content-type': 'application/json'},
      body: jsonEncode({'code': code}),
    );
    expect(joinRoom.statusCode, 200);

    // Private track rejected from group room
    final privEnqueue = await http.post(
      Uri.parse('$baseUrl/api/v1/rooms/$roomId/queue'),
      headers: {'authorization': 'Bearer ${userA.accessToken}', 'content-type': 'application/json'},
      body: jsonEncode({'trackId': privId}),
    );
    expect(privEnqueue.statusCode, 403);

    // User A switches track 1 from private -> public, plays in room & sends message
    await http.patch(
      Uri.parse('$baseUrl/api/v1/tracks/$privId'),
      headers: {'authorization': 'Bearer ${userA.accessToken}', 'content-type': 'application/json'},
      body: jsonEncode({'visibility': 'public'}),
    );
    final playRoom = await http.post(
      Uri.parse('$baseUrl/api/v1/rooms/$roomId/playback'),
      headers: {'authorization': 'Bearer ${userA.accessToken}', 'content-type': 'application/json'},
      body: jsonEncode({'trackId': privId, 'isPlaying': true, 'positionMs': 0}),
    );
    expect(playRoom.statusCode, 200);

    await http.post(
      Uri.parse('$baseUrl/api/v1/rooms/$roomId/messages'),
      headers: {'authorization': 'Bearer ${userA.accessToken}', 'content-type': 'application/json'},
      body: jsonEncode({'message': 'Nghe chung nào!'}),
    );

    // User B syncs room and sees shared public track + chat + 2 members
    final roomViewB = await http.get(
      Uri.parse('$baseUrl/api/v1/rooms/$roomId'),
      headers: {'authorization': 'Bearer ${userB.accessToken}'},
    );
    expect(roomViewB.statusCode, 200);
    final bData =
        (jsonDecode(roomViewB.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect((bData['members'] as List).length, 2);
    expect((bData['currentTrack'] as Map<String, dynamic>)['id'], privId);
    expect(bData['isPlaying'], isTrue);
    expect((bData['messages'] as List).length, 1);
    expect((bData['availableTracks'] as List).length, 2);

    // User A toggles track 1 back to private -> hidden in room automatically
    await http.patch(
      Uri.parse('$baseUrl/api/v1/tracks/$privId'),
      headers: {'authorization': 'Bearer ${userA.accessToken}', 'content-type': 'application/json'},
      body: jsonEncode({'visibility': 'private'}),
    );
    final afterPrivViewB = await http.get(
      Uri.parse('$baseUrl/api/v1/rooms/$roomId'),
      headers: {'authorization': 'Bearer ${userB.accessToken}'},
    );
    final afterPrivData =
        (jsonDecode(afterPrivViewB.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(afterPrivData['currentTrack'], isNull);
    expect((afterPrivData['availableTracks'] as List).length, 1);

    // Leave room
    await http.post(
      Uri.parse('$baseUrl/api/v1/rooms/$roomId/leave'),
      headers: {'authorization': 'Bearer ${userB.accessToken}'},
    );
    await http.post(
      Uri.parse('$baseUrl/api/v1/rooms/$roomId/leave'),
      headers: {'authorization': 'Bearer ${userA.accessToken}'},
    );
  });

  test('Jamendo global catalog proxy configures client_id and maps full CC tracks', () async {
    final user = await loginSeedUser();
    final headers = {
      'authorization': 'Bearer ${user.accessToken}',
      'content-type': 'application/json',
    };

    // Unconfigured returns configured=false cleanly
    final unconf = await http.get(
      Uri.parse('$baseUrl/api/v1/catalog/global'),
      headers: headers,
    );
    expect(unconf.statusCode, 200);
    expect(
      ((jsonDecode(unconf.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['configured'],
      isFalse,
    );

    // Invalid Client ID rejected cleanly
    final badCfg = await http.post(
      Uri.parse('$baseUrl/api/v1/catalog/global/config'),
      headers: headers,
      body: jsonEncode({'clientId': 'bad_id'}),
    );
    expect(badCfg.statusCode, 400);

    // Valid Client ID returns full-track Jamendo items
    final okCfg = await http.post(
      Uri.parse('$baseUrl/api/v1/catalog/global/config'),
      headers: headers,
      body: jsonEncode({'clientId': 'demo_jamendo_id'}),
    );
    expect(okCfg.statusCode, 200);
    final cfgData =
        (jsonDecode(okCfg.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(cfgData['configured'], isTrue);
    final items = cfgData['items'] as List;
    expect(items.length, 1);
    expect((items.first as Map<String, dynamic>)['sourceType'], 'jamendo');
    expect(
      (items.first as Map<String, dynamic>)['externalStreamUrl'],
      'https://prod-1.storage.jamendo.com/?trackid=1848357&format=mp32',
    );
  });

  test('JamendoCatalogService caches successful results within TTL and resets on clientId change', () async {
    var networkCalls = 0;
    var now = DateTime.utc(2026, 12, 6, 12, 0, 0);
    final service = JamendoCatalogService(
      initialClientId: 'id_one',
      cacheTtl: const Duration(minutes: 5),
      clock: () => now,
      httpClient: MockClient((request) async {
        networkCalls++;
        return http.Response(
          jsonEncode({
            'headers': {'status': 'success'},
            'results': [
              {
                'id': '101',
                'name': 'Call #$networkCalls',
                'artist_id': '1',
                'artist_name': 'Artist',
                'album_id': '1',
                'album_name': 'Album',
                'duration': 180,
                'audio': 'https://cdn.example/101.mp3',
                'album_image': 'https://cdn.example/101.jpg',
              }
            ],
          }),
          200,
        );
      }),
    );

    final first = await service.fetchTracks(tag: 'lofi', limit: 10);
    final second = await service.fetchTracks(tag: 'lofi', limit: 10);
    expect(networkCalls, 1);
    expect(first.tracks.first.title, 'Call #1');
    expect(second.tracks.first.title, 'Call #1');

    // Expire cache TTL
    now = now.add(const Duration(minutes: 6));
    final third = await service.fetchTracks(tag: 'lofi', limit: 10);
    expect(networkCalls, 2);
    expect(third.tracks.first.title, 'Call #2');

    // Changing Client ID invalidates cache immediately
    service.setClientId('id_two');
    final fourth = await service.fetchTracks(tag: 'lofi', limit: 10);
    expect(networkCalls, 3);
    expect(fourth.tracks.first.title, 'Call #3');
  });

  test('LocalAudioFileStorage.saveAudioStream enforces maxBytes and cleans up temp file', () async {
    await expectLater(
      storage.saveAudioStream(
        userId: 'usr_1',
        trackId: 'trk_over',
        extension: 'mp3',
        mimeType: 'audio/mpeg',
        stream: Stream.fromIterable([
          Uint8List(600),
          Uint8List(600),
        ]),
        maxBytes: 1000,
      ),
      throwsA(isA<AudioFileTooLargeException>()),
    );

    final userDir = Directory('${tempStorageDir.path}${Platform.pathSeparator}usr_1');
    if (await userDir.exists()) {
      expect(await userDir.list().toList(), isEmpty);
    }
  });

  test('discover returns per-user recentlyPlayed, preference-based recommendedTracks, and topDownloadedTracks', () async {
    final userA = await loginSeedUser();
    final userB = await registerUser('listenerb@dreammusic.app', 'listenerb', 'Listener B');

    final up1 = await uploadAudio(
      userA.accessToken,
      filename: 'indie_hit.mp3',
      bytes: _fakeMp3Bytes(1024),
      title: 'Bài Indie',
      visibility: 'public',
      genreSlug: 'indie-viet',
    );
    final trk1 = ((up1['body'] as Map<String, dynamic>)['data'] as Map<String, dynamic>)['id'] as String;

    final up2 = await uploadAudio(
      userA.accessToken,
      filename: 'chill_hit.mp3',
      bytes: _fakeMp3Bytes(1024),
      title: 'Bài Chill',
      visibility: 'public',
      genreSlug: 'chill-lofi',
    );
    final trk2 = ((up2['body'] as Map<String, dynamic>)['data'] as Map<String, dynamic>)['id'] as String;

    // User B likes trk2 (chill-lofi), downloads trk2 twice, and plays trk1 recently
    await http.put(
      Uri.parse('$baseUrl/api/v1/library/likes/$trk2'),
      headers: {'authorization': 'Bearer ${userB.accessToken}'},
    );
    await http.get(
      Uri.parse('$baseUrl/api/v1/tracks/$trk2/download'),
      headers: {'authorization': 'Bearer ${userB.accessToken}'},
    );
    await http.post(
      Uri.parse('$baseUrl/api/v1/library/downloads/$trk2/authorize'),
      headers: {'authorization': 'Bearer ${userB.accessToken}'},
    );
    await http.post(
      Uri.parse('$baseUrl/api/v1/tracks/$trk1/play-events'),
      headers: {'authorization': 'Bearer ${userB.accessToken}', 'content-type': 'application/json'},
      body: jsonEncode({'playedMs': 15000, 'source': 'discover'}),
    );

    final discB = await http.get(
      Uri.parse('$baseUrl/api/v1/discover?mood=for_you'),
      headers: {'authorization': 'Bearer ${userB.accessToken}'},
    );
    expect(discB.statusCode, 200);
    final dataB = (jsonDecode(discB.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    final recentB = dataB['recentlyPlayed'] as List;
    final recB = dataB['recommendedTracks'] as List;
    final topDlB = dataB['topDownloadedTracks'] as List;

    expect(recentB.length, 1);
    expect((recentB.first as Map<String, dynamic>)['id'], trk1);
    expect((recB.first as Map<String, dynamic>)['id'], trk2);
    expect((topDlB.first as Map<String, dynamic>)['id'], trk2);
    expect((topDlB.first as Map<String, dynamic>)['downloadCount'], greaterThanOrEqualTo(2));
  });

  test('upload defaults to public, supports cover art + synced LRC lyrics, radio, and report', () async {
    final user = await loginSeedUser();
    final req = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/v1/tracks/upload'));
    req.headers['authorization'] = 'Bearer ${user.accessToken}';
    req.fields['title'] = 'Sóng Đêm';
    req.fields['genreSlug'] = 'indie-viet';
    req.fields['lyrics'] = '[00:00.00] Đêm xuống thật êm\n[00:08.50] Nghe tiếng sóng vỗ';
    req.files.add(http.MultipartFile.fromBytes('file', _fakeMp3Bytes(1024), filename: 'song_dem.mp3'));
    req.files.add(http.MultipartFile.fromBytes('cover', [0xFF, 0xD8, 0xFF, 0xE0], filename: 'cover.jpg'));

    final streamed = await req.send();
    final upRes = await http.Response.fromStream(streamed);
    expect(upRes.statusCode, 201);
    final track = (jsonDecode(upRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    final id = track['id'] as String;
    expect(track['visibility'], 'public');
    expect((track['coverUrl'] as String), contains('/api/v1/tracks/$id/cover'));

    final coverRes = await http.get(Uri.parse('$baseUrl/api/v1/tracks/$id/cover'));
    expect(coverRes.statusCode, 200);
    expect(coverRes.headers['content-type'], 'image/jpeg');
    expect(coverRes.headers['cache-control'], contains('max-age=86400'));

    final lyricsRes = await http.get(
      Uri.parse('$baseUrl/api/v1/tracks/$id/lyrics'),
      headers: {'authorization': 'Bearer ${user.accessToken}'},
    );
    expect(lyricsRes.statusCode, 200);
    final lines = ((jsonDecode(lyricsRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['lines'] as List;
    expect(lines.length, 2);
    expect((lines[1] as Map<String, dynamic>)['timeMs'], 8500);

    final putLyrics = await http.put(
      Uri.parse('$baseUrl/api/v1/tracks/$id/lyrics'),
      headers: {'authorization': 'Bearer ${user.accessToken}', 'content-type': 'application/json'},
      body: jsonEncode({'lyricsText': 'Dòng một\nDòng hai\nDòng ba'}),
    );
    expect(putLyrics.statusCode, 200);
    expect((((jsonDecode(putLyrics.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['lines'] as List).length, 3);

    final radioRes = await http.get(
      Uri.parse('$baseUrl/api/v1/tracks/$id/radio'),
      headers: {'authorization': 'Bearer ${user.accessToken}'},
    );
    expect(radioRes.statusCode, 200);
    expect((((jsonDecode(radioRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['items'] as List).length, greaterThanOrEqualTo(1));

    final reportRes = await http.post(
      Uri.parse('$baseUrl/api/v1/tracks/$id/report'),
      headers: {'authorization': 'Bearer ${user.accessToken}', 'content-type': 'application/json'},
      body: jsonEncode({'reason': 'Spam test'}),
    );
    expect(reportRes.statusCode, 200);
  });

  test('discover Scoring v2 penalizes skipped tracks and diversifies consecutive artists', () async {
    final user = await loginSeedUser();

    Future<String> uploadOne(String title, String artist) async {
      final req = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/v1/tracks/upload'));
      req.headers['authorization'] = 'Bearer ${user.accessToken}';
      req.fields['title'] = title;
      req.fields['artistName'] = artist;
      req.fields['genreSlug'] = 'indie-viet';
      req.files.add(http.MultipartFile.fromBytes('file', _fakeMp3Bytes(512), filename: '$title.mp3'));
      final res = await http.Response.fromStream(await req.send());
      expect(res.statusCode, 201);
      return ((jsonDecode(res.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['id']
          as String;
    }

    final a1 = await uploadOne('ArtistA_Hit1', 'Artist Alpha');
    final a2 = await uploadOne('ArtistA_Hit2', 'Artist Alpha');
    final b1 = await uploadOne('ArtistB_Fresh', 'Artist Beta');

    // Like both Artist Alpha tracks so Artist Alpha has highest raw score,
    // and skip a2 repeatedly so a2 gets penalized below b1.
    await http.put(
      Uri.parse('$baseUrl/api/v1/library/likes/$a1'),
      headers: {'authorization': 'Bearer ${user.accessToken}'},
    );
    for (var i = 0; i < 4; i++) {
      await http.post(
        Uri.parse('$baseUrl/api/v1/tracks/$a2/play-events'),
        headers: {'authorization': 'Bearer ${user.accessToken}', 'content-type': 'application/json'},
        body: jsonEncode({'playedMs': 1500, 'source': 'discover', 'skipped': true}),
      );
    }

    final discRes = await http.get(
      Uri.parse('$baseUrl/api/v1/discover?mood=for_you'),
      headers: {'authorization': 'Bearer ${user.accessToken}'},
    );
    expect(discRes.statusCode, 200);
    final rec = ((jsonDecode(discRes.body) as Map<String, dynamic>)['data']
        as Map<String, dynamic>)['recommendedTracks'] as List;
    final recIds = rec.map((e) => (e as Map<String, dynamic>)['id'] as String).toList();
    expect(recIds.indexOf(a1), lessThan(recIds.indexOf(a2)));
    expect(recIds.indexOf(b1), lessThan(recIds.indexOf(a2)));
    // First two tracks should not repeat the same artist consecutively
    expect(
      (rec[0] as Map<String, dynamic>)['artistName'],
      isNot((rec[1] as Map<String, dynamic>)['artistName']),
    );
  });

  test('HTTPS reverse proxy headers produce https stream/cover/download URLs and HSTS header', () async {
    final user = await loginSeedUser();

    final healthRes = await http.get(
      Uri.parse('$baseUrl/health'),
      headers: {
        'x-forwarded-proto': 'https',
        'x-forwarded-host': 'music.dream.vn',
      },
    );
    expect(healthRes.statusCode, 200);
    expect(healthRes.headers['strict-transport-security'], contains('max-age=31536000'));
    expect(healthRes.headers['x-content-type-options'], 'nosniff');

    final req = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/v1/tracks/upload'));
    req.headers['authorization'] = 'Bearer ${user.accessToken}';
    req.headers['x-forwarded-proto'] = 'https';
    req.headers['x-forwarded-host'] = 'music.dream.vn';
    req.fields['title'] = 'HTTPS Track';
    req.files.add(http.MultipartFile.fromBytes('file', _fakeMp3Bytes(512), filename: 'https.mp3'));
    req.files.add(http.MultipartFile.fromBytes('cover', [0xFF, 0xD8, 0xFF, 0xE0], filename: 'cover.jpg'));

    final upRes = await http.Response.fromStream(await req.send());
    expect(upRes.statusCode, 201);
    final track = (jsonDecode(upRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    final trackId = track['id'] as String;
    expect(track['coverUrl'], 'https://music.dream.vn/api/v1/tracks/$trackId/cover');

    final streamRes = await http.get(
      Uri.parse('$baseUrl/api/v1/tracks/$trackId/stream'),
      headers: {
        'authorization': 'Bearer ${user.accessToken}',
        'x-forwarded-proto': 'https',
        'x-forwarded-host': 'music.dream.vn',
      },
    );
    expect(streamRes.statusCode, 200);
    final streamData = (jsonDecode(streamRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(streamData['streamUrl'], startsWith('https://music.dream.vn/api/v1/tracks/$trackId/audio'));
    expect(streamData['downloadUrl'], startsWith('https://music.dream.vn/api/v1/tracks/$trackId/download'));

    final authDlRes = await http.post(
      Uri.parse('$baseUrl/api/v1/library/downloads/$trackId/authorize'),
      headers: {
        'authorization': 'Bearer ${user.accessToken}',
        'x-forwarded-proto': 'https',
        'x-forwarded-host': 'music.dream.vn',
      },
    );
    expect(authDlRes.statusCode, 200);
    final authDlData = (jsonDecode(authDlRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(authDlData['downloadUrl'], startsWith('https://music.dream.vn/api/v1/tracks/$trackId/download'));
  });

  test('Android OTA APK info and download endpoints serve dream-music.apk when present', () async {
    final tmpReleases = await Directory.systemTemp.createTemp('dream_apk_rel_');
    final localRepo = InMemoryMusicRepository();
    final localServer = await shelf_io.serve(
      createDreamServerHandler(
        repository: localRepo,
        jwtService: JwtService(secret: 'test_apk_secret'),
        releasesDir: tmpReleases.path,
      ),
      InternetAddress.loopbackIPv4,
      0,
    );
    final url = 'http://127.0.0.1:${localServer.port}';
    try {
      final beforeInfo = await http.get(Uri.parse('$url/api/v1/app/android-info'));
      expect(beforeInfo.statusCode, 200);
      expect(
        ((jsonDecode(beforeInfo.body) as Map<String, dynamic>)['data']
            as Map<String, dynamic>)['available'],
        isFalse,
      );

      final apkBytes = <int>[0x50, 0x4B, 0x03, 0x04, 0x14, 0x00, 0x08, 0x08];
      await File('${tmpReleases.path}${Platform.pathSeparator}dream-music.apk')
          .writeAsBytes(apkBytes);

      final afterInfo = await http.get(
        Uri.parse('$url/api/v1/app/android-info'),
        headers: {
          'x-forwarded-proto': 'https',
          'x-forwarded-host': 'demo.trycloudflare.com',
        },
      );
      expect(afterInfo.statusCode, 200);
      final data = (jsonDecode(afterInfo.body) as Map<String, dynamic>)['data']
          as Map<String, dynamic>;
      expect(data['available'], isTrue);
      expect(data['sizeBytes'], apkBytes.length);
      expect(data['downloadUrl'], 'https://demo.trycloudflare.com/api/v1/app/android.apk');

      final dlRes = await http.get(Uri.parse('$url/api/v1/app/android.apk'));
      expect(dlRes.statusCode, 200);
      expect(dlRes.headers['content-type'], 'application/vnd.android.package-archive');
      expect(dlRes.bodyBytes, apkBytes);
    } finally {
      await localServer.close(force: true);
      if (await tmpReleases.exists()) {
        await tmpReleases.delete(recursive: true);
      }
    }
  });

  test('GET /api/v1/users/me/insights returns Dream Wrapped listening stats', () async {
    final user = await loginSeedUser();
    final req = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/v1/tracks/upload'));
    req.headers['authorization'] = 'Bearer ${user.accessToken}';
    req.fields['title'] = 'Đêm Hà Nội';
    req.fields['artistName'] = 'Thịnh Suy';
    req.fields['genreSlug'] = 'indie-viet';
    req.files.add(http.MultipartFile.fromBytes('file', _fakeMp3Bytes(512), filename: 'dem_hn.mp3'));
    final upRes = await http.Response.fromStream(await req.send());
    expect(upRes.statusCode, 201);
    final trackId =
        ((jsonDecode(upRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['id']
            as String;

    // Record 2 plays (120s each)
    for (var i = 0; i < 2; i++) {
      await http.post(
        Uri.parse('$baseUrl/api/v1/tracks/$trackId/play-events'),
        headers: {'authorization': 'Bearer ${user.accessToken}', 'content-type': 'application/json'},
        body: jsonEncode({'playedMs': 120000, 'source': 'discover'}),
      );
    }

    final res = await http.get(
      Uri.parse('$baseUrl/api/v1/users/me/insights?days=30'),
      headers: {'authorization': 'Bearer ${user.accessToken}'},
    );
    expect(res.statusCode, 200);
    final data =
        (jsonDecode(res.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(data['totalPlays'], greaterThanOrEqualTo(2));
    expect(data['totalMinutes'], greaterThanOrEqualTo(4));
    expect(data['topGenre'], 'indie-viet');
    expect((data['topArtists'] as List).isNotEmpty, isTrue);
    expect((data['topTracks'] as List).isNotEmpty, isTrue);
  });

  test('User wallpapers multi-device sync supports full CRUD + Range video streaming', () async {
    final user = await loginSeedUser();

    // 1. Create image wallpaper
    final upImg = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/v1/users/me/wallpapers'));
    upImg.headers['authorization'] = 'Bearer ${user.accessToken}';
    upImg.fields['name'] = 'Hoàng hôn cánh đồng';
    upImg.files.add(http.MultipartFile.fromBytes(
      'file',
      [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10, 0x4A, 0x46],
      filename: 'sunset.jpg',
    ));
    final imgRes = await http.Response.fromStream(await upImg.send());
    expect(imgRes.statusCode, 201);
    final imgData = (jsonDecode(imgRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    final imgId = (imgData['item'] as Map<String, dynamic>)['id'] as String;
    expect((imgData['item'] as Map<String, dynamic>)['mediaType'], 'image');
    expect((imgData['settings'] as Map<String, dynamic>)['activeWallpaperId'], imgId);

    // 2. Create video wallpaper
    final upVid = http.MultipartRequest('POST', Uri.parse('$baseUrl/api/v1/users/me/wallpapers'));
    upVid.headers['authorization'] = 'Bearer ${user.accessToken}';
    upVid.fields['name'] = 'Anime 60fps';
    upVid.files.add(http.MultipartFile.fromBytes(
      'file',
      List<int>.generate(256, (i) => i % 256),
      filename: 'loop.mp4',
    ));
    final vidRes = await http.Response.fromStream(await upVid.send());
    expect(vidRes.statusCode, 201);
    final vidData = (jsonDecode(vidRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    final vidId = (vidData['item'] as Map<String, dynamic>)['id'] as String;
    expect((vidData['item'] as Map<String, dynamic>)['isVideo'], isTrue);

    // 3. Read list + Stream video media with HTTP 206 Partial Content
    final listRes = await http.get(
      Uri.parse('$baseUrl/api/v1/users/me/wallpapers'),
      headers: {'authorization': 'Bearer ${user.accessToken}'},
    );
    expect(listRes.statusCode, 200);
    final listData = (jsonDecode(listRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect((listData['items'] as List).length, 2);

    final mediaRes = await http.get(
      Uri.parse('$baseUrl/api/v1/wallpapers/$vidId/media'),
      headers: {'range': 'bytes=0-63'},
    );
    expect(mediaRes.statusCode, 206);
    expect(mediaRes.headers['content-type'], 'video/mp4');
    expect(mediaRes.bodyBytes.length, 64);

    // 4. Update: Rename wallpaper + Update settings (tone, fitMode, motionEnabled)
    final renameRes = await http.patch(
      Uri.parse('$baseUrl/api/v1/users/me/wallpapers/$imgId'),
      headers: {'authorization': 'Bearer ${user.accessToken}', 'content-type': 'application/json'},
      body: jsonEncode({'name': 'Đồng hoa chiều tà'}),
    );
    expect(renameRes.statusCode, 200);
    expect(
      (((jsonDecode(renameRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['item']
          as Map<String, dynamic>)['name'],
      'Đồng hoa chiều tà',
    );

    final settingsRes = await http.patch(
      Uri.parse('$baseUrl/api/v1/users/me/wallpapers/settings'),
      headers: {'authorization': 'Bearer ${user.accessToken}', 'content-type': 'application/json'},
      body: jsonEncode({
        'tone': 'warm',
        'fitMode': 'cover',
        'motionEnabled': false,
        'dimOpacity': 0.25,
        'blurSigma': 3.5,
        'glassOpacity': 0.48,
      }),
    );
    expect(settingsRes.statusCode, 200);
    final updatedSettings =
        ((jsonDecode(settingsRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['settings']
            as Map<String, dynamic>;
    expect(updatedSettings['tone'], 'warm');
    expect(updatedSettings['motionEnabled'], isFalse);

    // 5. Delete single active video -> falls back cleanly to remaining image
    final delOne = await http.delete(
      Uri.parse('$baseUrl/api/v1/users/me/wallpapers/$vidId'),
      headers: {'authorization': 'Bearer ${user.accessToken}'},
    );
    expect(delOne.statusCode, 200);
    final afterDelOne =
        (jsonDecode(delOne.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect((afterDelOne['items'] as List).length, 1);
    expect((afterDelOne['settings'] as Map<String, dynamic>)['activeWallpaperId'], imgId);

    // 6. Delete all -> cleans DB + disk and resets activeWallpaperId to 'none'
    final clearAll = await http.delete(
      Uri.parse('$baseUrl/api/v1/users/me/wallpapers'),
      headers: {'authorization': 'Bearer ${user.accessToken}'},
    );
    expect(clearAll.statusCode, 200);
    final afterClear =
        (jsonDecode(clearAll.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect((afterClear['items'] as List), isEmpty);
    expect((afterClear['settings'] as Map<String, dynamic>)['activeWallpaperId'], 'none');
  });

  test('Spotify catalog syncs into DB and integrates into unified search & genres', () async {
    var tokenCalls = 0;
    var searchCalls = 0;
    final spotifyMockClient = MockClient((req) async {
      if (req.url.host == 'accounts.spotify.com' && req.url.path == '/api/token') {
        tokenCalls++;
        return http.Response(
          jsonEncode({'access_token': 'sp_test_token_1', 'expires_in': 3600}),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (req.url.host == 'api.spotify.com' && req.url.path == '/v1/search') {
        searchCalls++;
        final q = req.url.queryParameters['q'] ?? '';
        return http.Response(
          jsonEncode({
            'tracks': {
              'items': [
                {
                  'id': '6rqhFgbbKwnb9MLmUQDhG6',
                  'name': q.isEmpty ? 'Nơi Này Có Anh' : 'Spotify Match: $q',
                  'duration_ms': 260000,
                  'popularity': 88,
                  'preview_url': null,
                  'external_urls': {
                    'spotify': 'https://open.spotify.com/track/6rqhFgbbKwnb9MLmUQDhG6',
                  },
                  'artists': [
                    {'id': 'art_mtp', 'name': 'Sơn Tùng M-TP'},
                  ],
                  'album': {
                    'id': 'alb_mtp',
                    'name': 'm-tp M-TP',
                    'images': [
                      {'url': 'https://i.scdn.co/image/ab67616d0000b273demo'},
                    ],
                  },
                },
              ],
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('Not found', 404);
    });

    final spRepo = InMemoryMusicRepository();
    final spService = SpotifyCatalogService(
      clientId: 'demo_sp_id',
      clientSecret: 'demo_sp_secret',
      defaultMarket: 'VN',
      httpClient: spotifyMockClient,
    );
    final spHandler = createDreamServerHandler(
      repository: spRepo,
      jwtService: JwtService(secret: 'spotify-test-secret'),
      spotifyService: spService,
      audiusService: AudiusCatalogService(
        httpClient: MockClient((_) async => http.Response(jsonEncode({'data': const []}), 200)),
      ),
      chartService: DeezerItunesCatalogService(
        httpClient: MockClient((_) async => http.Response(jsonEncode({'data': const [], 'results': const []}), 200)),
      ),
    );
    final spServer = await shelf_io.serve(spHandler, InternetAddress.loopbackIPv4, 0);
    final spBase = 'http://127.0.0.1:${spServer.port}';
    addTearDown(() => spServer.close(force: true));

    // 1. Fetch Spotify catalog -> syncs tracks into DB external_tracks_cache
    final catRes = await http.get(Uri.parse('$spBase/api/v1/catalog/spotify?genre=v-pop'));
    expect(catRes.statusCode, 200);
    final catData = (jsonDecode(catRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(catData['configured'], isTrue);
    expect(catData['market'], 'VN');
    final catItems = catData['items'] as List<dynamic>;
    expect(catItems.length, 1);
    final firstSp = catItems.first as Map<String, dynamic>;
    expect(firstSp['id'], 'sp_6rqhFgbbKwnb9MLmUQDhG6');
    expect(firstSp['sourceType'], 'spotify');
    expect(firstSp['externalUrl'], 'https://open.spotify.com/track/6rqhFgbbKwnb9MLmUQDhG6');
    expect(tokenCalls, 1);

    // Verify synced into repository DB cache
    final dbCached = await spRepo.searchExternalTracks(
      query: 'Sơn Tùng',
      sourceType: 'spotify',
    );
    expect(dbCached.length, 1);
    expect(dbCached.first.artistName, 'Sơn Tùng M-TP');

    // 2. Unified search returns BOTH DB tracks and live/cached Spotify tracks
    final searchRes = await http.get(Uri.parse('$spBase/api/v1/search?q=Lac+Troi'));
    expect(searchRes.statusCode, 200);
    final searchData = (jsonDecode(searchRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    final spSearchItems = searchData['spotifyTracks'] as List<dynamic>;
    expect(spSearchItems, isNotEmpty);
    expect((spSearchItems.first as Map<String, dynamic>)['title'], contains('Lac Troi'));
    expect(searchCalls, greaterThanOrEqualTo(2));

    // 3. Genre detail includes synced/live Spotify tracks seamlessly
    final genreRes = await http.get(Uri.parse('$spBase/api/v1/genres/v-pop'));
    expect(genreRes.statusCode, 200);
    final genreData = (jsonDecode(genreRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    final genreTracks = genreData['tracks'] as List<dynamic>;
    expect(genreTracks.any((t) => (t as Map<String, dynamic>)['sourceType'] == 'spotify'), isTrue);
  });

  test('Audius full-track + Deezer/iTunes chart catalogs sync into DB and return in unified search', () async {
    final mockHttp = MockClient((req) async {
      if (req.url.host == 'api.audius.co') {
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 'gated_1',
                'title': 'Blocked Gated Track',
                'duration': 200,
                'is_streamable': true,
                'is_stream_gated': true,
                'user': {'id': 'u1', 'name': 'Gated Artist'},
              },
              {
                'id': 'ZOWv4G4',
                'title': 'Trap Jumpin',
                'duration': 164,
                'play_count': 5400,
                'genre': 'Electronic',
                'permalink': '/rxphy/trap-jumpin',
                'is_streamable': true,
                'is_stream_gated': false,
                'user': {'id': 'u2', 'name': 'RXPHY'},
                'artwork': {'480x480': 'https://cdn.audius.co/art/480.jpg'},
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (req.url.host == 'api.deezer.com') {
        final q = req.url.queryParameters['q'] ?? '';
        if (q.contains('fallback_itunes')) {
          return http.Response(jsonEncode({'data': const []}), 200);
        }
        return http.Response(
          jsonEncode({
            'data': [
              {
                'id': 2830386932,
                'title': 'Đừng Làm Trái Tim Anh Đau',
                'duration': 279,
                'rank': 157296,
                'link': 'https://www.deezer.com/track/2830386932',
                'preview': 'https://cdnt-preview.dzcdn.net/demo.mp3',
                'artist': {'id': 1, 'name': 'Sơn Tùng M-TP'},
                'album': {
                  'id': 2,
                  'title': 'Single',
                  'cover_big': 'https://cdn-images.dzcdn.net/cover/500.jpg',
                },
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (req.url.host == 'itunes.apple.com') {
        return http.Response(
          jsonEncode({
            'results': [
              {
                'trackId': 1749963740,
                'trackName': 'iTunes Fallback Song',
                'artistId': 99,
                'artistName': 'Vũ.',
                'collectionId': 100,
                'collectionName': 'Museum',
                'artworkUrl100': 'https://is1-ssl.mzstatic.com/image/100x100bb.jpg',
                'trackTimeMillis': 240000,
                'previewUrl': 'https://audio-ssl.itunes.apple.com/demo.m4a',
                'trackViewUrl': 'https://music.apple.com/vn/album/1749963740',
              },
            ],
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      return http.Response('Not found', 404);
    });

    final testRepo = InMemoryMusicRepository();
    final testHandler = createDreamServerHandler(
      repository: testRepo,
      jwtService: JwtService(secret: 'audius-deezer-test-secret'),
      audiusService: AudiusCatalogService(httpClient: mockHttp),
      chartService: DeezerItunesCatalogService(httpClient: mockHttp),
    );
    final testServer = await shelf_io.serve(testHandler, InternetAddress.loopbackIPv4, 0);
    final testBase = 'http://127.0.0.1:${testServer.port}';
    addTearDown(() => testServer.close(force: true));

    // 1. Audius filters out gated tracks and returns full playable stream URL
    final audRes = await http.get(Uri.parse('$testBase/api/v1/catalog/audius?genre=all'));
    expect(audRes.statusCode, 200);
    final audItems = ((jsonDecode(audRes.body) as Map<String, dynamic>)['data']
        as Map<String, dynamic>)['items'] as List<dynamic>;
    expect(audItems.length, 1);
    final audFirst = audItems.first as Map<String, dynamic>;
    expect(audFirst['id'], 'aud_ZOWv4G4');
    expect(audFirst['sourceType'], 'audius');
    expect(
      audFirst['externalStreamUrl'],
      'https://api.audius.co/v1/tracks/ZOWv4G4/stream?app_name=DreamMusic',
    );

    // 2. Charts returns Deezer V-Pop & falls back to iTunes when Deezer empty
    final chartRes = await http.get(Uri.parse('$testBase/api/v1/catalog/charts?genre=v-pop'));
    expect(chartRes.statusCode, 200);
    final chartItems = ((jsonDecode(chartRes.body) as Map<String, dynamic>)['data']
        as Map<String, dynamic>)['items'] as List<dynamic>;
    expect(chartItems.length, 1);
    expect((chartItems.first as Map<String, dynamic>)['id'], 'dz_2830386932');

    final itunesRes = await http.get(Uri.parse('$testBase/api/v1/catalog/charts?q=fallback_itunes'));
    expect(itunesRes.statusCode, 200);
    final itunesItems = ((jsonDecode(itunesRes.body) as Map<String, dynamic>)['data']
        as Map<String, dynamic>)['items'] as List<dynamic>;
    expect(itunesItems.length, 1);
    expect((itunesItems.first as Map<String, dynamic>)['sourceType'], 'itunes');
    expect(
      (itunesItems.first as Map<String, dynamic>)['coverUrl'],
      'https://is1-ssl.mzstatic.com/image/600x600bb.jpg',
    );

    // 3. Unified search returns chartTracks + audiusTracks AND persists into DB
    final searchRes = await http.get(Uri.parse('$testBase/api/v1/search?q=Son+Tung'));
    expect(searchRes.statusCode, 200);
    final searchData =
        (jsonDecode(searchRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect((searchData['chartTracks'] as List).length, 1);
    expect((searchData['audiusTracks'] as List).length, 1);

    final cachedAudius = await testRepo.searchExternalTracks(query: 'RXPHY', sourceType: 'audius');
    expect(cachedAudius.length, 1);
    final cachedDeezer = await testRepo.searchExternalTracks(query: 'Sơn Tùng', sourceType: 'deezer');
    expect(cachedDeezer.length, 1);
  });

  test('P0 Security: PBKDF2 hashing + legacy SHA-256 auto-rehash + prod secret guard + Rate Limiter 429', () async {
    // 1. Production weak JWT secret guard
    expect(
      () => JwtService.validateProductionSecret(
        appEnv: 'production',
        jwtSecret: JwtService.defaultDevSecret,
      ),
      throwsStateError,
    );
    expect(
      () => JwtService.validateProductionSecret(
        appEnv: 'production',
        jwtSecret: 'a_very_strong_production_secret_key_2026_dream_music!',
      ),
      returnsNormally,
    );

    // 2. PBKDF2-HMAC-SHA256 random salt + transparent legacy SHA-256 re-hash on login
    final h1 = JwtService.hashPassword('secret123');
    final h2 = JwtService.hashPassword('secret123');
    expect(h1, startsWith('pbkdf2_sha256\$'));
    expect(h1, isNot(h2)); // Unique random salt per hash
    expect(JwtService.verifyPassword('secret123', h1), isTrue);
    expect(JwtService.verifyPassword('wrongpass', h1), isFalse);

    final secRepo = InMemoryMusicRepository();
    final legacyHash = JwtService.legacySha256Hash('oldpass99');
    final legacyUser = await secRepo.createUser(
      email: 'legacy@dreammusic.app',
      displayName: 'Legacy User',
      handle: 'legacyuser',
      passwordHash: legacyHash,
    );
    expect(JwtService.needsPasswordRehash(legacyHash), isTrue);

    final limiter = DreamRateLimiter(
      authPolicy: const RateLimitPolicy(
        name: 'auth',
        maxRequests: 3,
        window: Duration(minutes: 1),
      ),
    );
    final secServer = await shelf_io.serve(
      createDreamServerHandler(
        repository: secRepo,
        jwtService: JwtService(secret: 'a_very_strong_production_secret_key_2026_dream_music!'),
        rateLimiter: limiter,
        appEnv: 'production',
      ),
      InternetAddress.loopbackIPv4,
      0,
    );
    final secBase = 'http://127.0.0.1:${secServer.port}';
    addTearDown(() => secServer.close(force: true));

    // Legacy user logs in -> succeeds & automatically re-hashes to PBKDF2 in repo
    final legacyLogin = await http.post(
      Uri.parse('$secBase/api/v1/auth/login'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'email': 'legacy@dreammusic.app', 'password': 'oldpass99'}),
    );
    expect(legacyLogin.statusCode, 200);
    expect(legacyLogin.headers['x-request-id'], isNotEmpty);
    final updatedAuth = await secRepo.findAuthByEmail(legacyUser.email);
    expect(updatedAuth!.passwordHash, startsWith('pbkdf2_sha256\$'));
    expect(JwtService.needsPasswordRehash(updatedAuth.passwordHash), isFalse);

    // 3. Rate limiter blocks 4th auth attempt with HTTP 429 + Retry-After
    await http.post(
      Uri.parse('$secBase/api/v1/auth/login'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'email': 'legacy@dreammusic.app', 'password': 'bad1'}),
    );
    await http.post(
      Uri.parse('$secBase/api/v1/auth/login'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'email': 'legacy@dreammusic.app', 'password': 'bad2'}),
    );
    final blocked = await http.post(
      Uri.parse('$secBase/api/v1/auth/login'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'email': 'legacy@dreammusic.app', 'password': 'bad3'}),
    );
    expect(blocked.statusCode, 429);
    expect(blocked.headers['retry-after'], isNotEmpty);
    expect(
      ((jsonDecode(blocked.body) as Map<String, dynamic>)['error'] as Map<String, dynamic>)['code'],
      'RATE_LIMITED',
    );
  });

  test('P0 Auth: Email OTP reset revokes sessions & Google OAuth creates verified user', () async {
    final p0Repo = InMemoryMusicRepository();
    final emailSvc = EmailService(isProduction: false);
    final googleSvc = GoogleAuthService(
      clientId: 'test-google-client-id.apps.googleusercontent.com',
      customVerifier: (token) async {
        if (token == 'valid_google_id_token') {
          return const GoogleIdentity(
            sub: 'google_sub_001',
            email: 'guser@dreammusic.app',
            emailVerified: true,
            displayName: 'Google Listener',
            avatarUrl: 'https://lh3.googleusercontent.com/avatar.jpg',
          );
        }
        return null;
      },
    );
    final p0Server = await shelf_io.serve(
      createDreamServerHandler(
        repository: p0Repo,
        jwtService: JwtService(secret: 'otp_google_test_secret_2026_strong_key'),
        emailService: emailSvc,
        googleAuthService: googleSvc,
      ),
      InternetAddress.loopbackIPv4,
      0,
    );
    final p0Base = 'http://127.0.0.1:${p0Server.port}';
    addTearDown(() => p0Server.close(force: true));

    // 1. Register user -> request forgot password OTP -> reset password -> old refresh token revoked
    final regRes = await http.post(
      Uri.parse('$p0Base/api/v1/auth/register'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({
        'email': 'otpuser@dreammusic.app',
        'password': 'password123',
        'displayName': 'OTP User',
        'handle': 'otpuser',
      }),
    );
    expect(regRes.statusCode, 201);
    final oldRefresh = ((jsonDecode(regRes.body) as Map<String, dynamic>)['data']
        as Map<String, dynamic>)['refreshToken'] as String;

    final forgotRes = await http.post(
      Uri.parse('$p0Base/api/v1/auth/forgot-password'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'email': 'otpuser@dreammusic.app'}),
    );
    expect(forgotRes.statusCode, 200);
    final sentOtp = emailSvc.recentSentOtps.last.code;
    expect(sentOtp.length, 6);

    final resetRes = await http.post(
      Uri.parse('$p0Base/api/v1/auth/reset-password'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({
        'email': 'otpuser@dreammusic.app',
        'otp': sentOtp,
        'newPassword': 'newpassword456',
      }),
    );
    expect(resetRes.statusCode, 200);

    // Old refresh session must be revoked
    final oldRefreshAttempt = await http.post(
      Uri.parse('$p0Base/api/v1/auth/refresh'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'refreshToken': oldRefresh}),
    );
    expect(oldRefreshAttempt.statusCode, 401);

    // New password works
    final newLogin = await http.post(
      Uri.parse('$p0Base/api/v1/auth/login'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'email': 'otpuser@dreammusic.app', 'password': 'newpassword456'}),
    );
    expect(newLogin.statusCode, 200);

    // 2. Google OAuth login verifies token and creates verified user
    final badGoogle = await http.post(
      Uri.parse('$p0Base/api/v1/auth/google'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'idToken': 'invalid_token'}),
    );
    expect(badGoogle.statusCode, 401);

    final okGoogle = await http.post(
      Uri.parse('$p0Base/api/v1/auth/google'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'idToken': 'valid_google_id_token'}),
    );
    expect(okGoogle.statusCode, 200);
    final gUser = ((jsonDecode(okGoogle.body) as Map<String, dynamic>)['data']
        as Map<String, dynamic>)['user'] as Map<String, dynamic>;
    expect(gUser['email'], 'guser@dreammusic.app');
    expect(gUser['emailVerified'], isTrue);
  });

  test('P0 MoMo Dual Payment: prod blocks mock confirm, Admin MoMo QR full CRUD, proof approval & IPN HMAC', () async {
    final tmpStorage = await Directory.systemTemp.createTemp('dream_momo_test_');
    final momoSvc = MomoPaymentService(
      mode: 'personal_qr',
      walletName: 'KIET MOMO',
      walletPhone: '0912345678',
      partnerCode: 'MOMO_PARTNER_TEST',
      accessKey: 'MOMO_ACCESS_TEST',
      secretKey: 'MOMO_SECRET_TEST_KEY',
    );
    final repo = InMemoryMusicRepository(
      initialMomoConfig: MomoPaymentConfig(
        mode: momoSvc.defaultMode,
        walletName: momoSvc.defaultWalletName,
        walletPhone: momoSvc.defaultWalletPhone,
      ),
    );
    final server = await shelf_io.serve(
      createDreamServerHandler(
        repository: repo,
        jwtService: JwtService(secret: 'momo_production_secret_key_length_over_32_chars!'),
        audioStorage: LocalAudioFileStorage(baseDir: tmpStorage.path),
        momoService: momoSvc,
        appEnv: 'production',
        adminEmails: {'admin@dreammusic.app'},
      ),
      InternetAddress.loopbackIPv4,
      0,
    );
    final url = 'http://127.0.0.1:${server.port}';
    addTearDown(() async {
      await server.close(force: true);
      if (await tmpStorage.exists()) await tmpStorage.delete(recursive: true);
    });

    // 1. Public config in production hides demo login & disables mock payment
    final cfgRes = await http.get(Uri.parse('$url/api/v1/config/public'));
    expect(cfgRes.statusCode, 200);
    final cfgData = (jsonDecode(cfgRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(cfgData['demoLoginEnabled'], isFalse);
    expect(cfgData['mockPaymentEnabled'], isFalse);

    // Register Admin & Customer
    Future<String> registerAndGetToken(String email, String handle) async {
      final res = await http.post(
        Uri.parse('$url/api/v1/auth/register'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({
          'email': email,
          'password': 'password123',
          'displayName': handle,
          'handle': handle,
        }),
      );
      expect(res.statusCode, 201);
      return ((jsonDecode(res.body) as Map<String, dynamic>)['data']
          as Map<String, dynamic>)['accessToken'] as String;
    }

    final adminToken = await registerAndGetToken('admin@dreammusic.app', 'dreamadmin');
    final userToken = await registerAndGetToken('buyer@dreammusic.app', 'dreambuyer');

    // Non-admin cannot access admin endpoints
    final forbiddenAdmin = await http.get(
      Uri.parse('$url/api/v1/admin/payment-orders'),
      headers: {'authorization': 'Bearer $userToken'},
    );
    expect(forbiddenAdmin.statusCode, 403);

    // 2. Admin MoMo QR Full CRUD: Create (Upload) -> Read -> Update config -> Delete
    final fakePng = <int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
    final uploadReq = http.MultipartRequest('POST', Uri.parse('$url/api/v1/admin/momo-qr'));
    uploadReq.headers['authorization'] = 'Bearer $adminToken';
    uploadReq.files.add(http.MultipartFile.fromBytes('file', fakePng, filename: 'my_momo_qr.png'));
    final uploadRes = await http.Response.fromStream(await uploadReq.send());
    expect(uploadRes.statusCode, 201);

    final serveQr = await http.get(Uri.parse('$url/api/v1/subscriptions/momo-qr'));
    expect(serveQr.statusCode, 200);
    expect(serveQr.bodyBytes, fakePng);

    final updateCfgRes = await http.put(
      Uri.parse('$url/api/v1/admin/momo-config'),
      headers: {'authorization': 'Bearer $adminToken', 'content-type': 'application/json'},
      body: jsonEncode({
        'mode': 'personal_qr',
        'walletName': 'NGUYEN KIET',
        'walletPhone': '0988777666',
        'instructions': 'Quét QR MoMo và ghi đúng mã đơn.',
      }),
    );
    expect(updateCfgRes.statusCode, 200);
    final updatedCfg =
        (jsonDecode(updateCfgRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(updatedCfg['walletName'], 'NGUYEN KIET');
    expect(updatedCfg['hasCustomQrImage'], isTrue);

    // 3. Customer creates MoMo order -> mock confirm MUST be blocked (403) in production
    final createOrderRes = await http.post(
      Uri.parse('$url/api/v1/subscriptions/qr-orders'),
      headers: {'authorization': 'Bearer $userToken', 'content-type': 'application/json'},
      body: jsonEncode({'planCode': 'dream_plus_monthly', 'paymentMethod': 'momo_qr'}),
    );
    expect(createOrderRes.statusCode, 201);
    final order1 = (jsonDecode(createOrderRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    final order1Id = order1['id'] as String;
    expect(order1['accountName'], 'NGUYEN KIET');
    expect(order1['accountNumber'], '0988777666');

    final blockedConfirm = await http.post(
      Uri.parse('$url/api/v1/subscriptions/qr-orders/$order1Id/confirm'),
      headers: {'authorization': 'Bearer $userToken', 'content-type': 'application/json'},
      body: jsonEncode({}),
    );
    expect(blockedConfirm.statusCode, 403);

    // Customer submits MoMo transaction reference -> status awaiting_review -> Admin approves -> user is Plus!
    final proofRes = await http.post(
      Uri.parse('$url/api/v1/subscriptions/qr-orders/$order1Id/submit-proof'),
      headers: {'authorization': 'Bearer $userToken', 'content-type': 'application/json'},
      body: jsonEncode({'reference': 'MOMO_TX_998877', 'note': 'Đã chuyển xong'}),
    );
    expect(proofRes.statusCode, 200);
    expect(((jsonDecode(proofRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['status'], 'awaiting_review');

    final approveRes = await http.post(
      Uri.parse('$url/api/v1/admin/payment-orders/$order1Id/approve'),
      headers: {'authorization': 'Bearer $adminToken', 'content-type': 'application/json'},
      body: jsonEncode({'note': 'Khớp sao kê MoMo'}),
    );
    expect(approveRes.statusCode, 200);
    final approvedData = (jsonDecode(approveRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect((approvedData['order'] as Map<String, dynamic>)['status'], 'paid');
    expect(((approvedData['user'] as Map<String, dynamic>)['subscription'] as Map<String, dynamic>)['tier'], 'plus');

    // 4. MoMo Business IPN Webhook rejects tampered signature (401) and accepts valid HMAC (200)
    final createOrder2 = await http.post(
      Uri.parse('$url/api/v1/subscriptions/qr-orders'),
      headers: {'authorization': 'Bearer $userToken', 'content-type': 'application/json'},
      body: jsonEncode({'planCode': 'dream_plus_yearly', 'paymentMethod': 'momo_qr'}),
    );
    final order2 = (jsonDecode(createOrder2.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    final ipnPayload = <String, dynamic>{
      'partnerCode': 'MOMO_PARTNER_TEST',
      'orderId': order2['id'],
      'requestId': 'req_ipn_1',
      'amount': order2['amountVnd'],
      'orderInfo': order2['transferContent'],
      'orderType': 'momo_wallet',
      'transId': 9900112233,
      'resultCode': 0,
      'message': 'Successful.',
      'payType': 'qr',
      'responseTime': 1798000000000,
      'extraData': '',
    };

    final badIpn = await http.post(
      Uri.parse('$url/api/v1/webhooks/payment/momo'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({...ipnPayload, 'signature': 'tampered_sig'}),
    );
    expect(badIpn.statusCode, 401);

    final validSig = momoSvc.computeIpnSignature(ipnPayload);
    final okIpn = await http.post(
      Uri.parse('$url/api/v1/webhooks/payment/momo'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({...ipnPayload, 'signature': validSig}),
    );
    expect(okIpn.statusCode, 200);
    expect(
      (((jsonDecode(okIpn.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['order']
          as Map<String, dynamic>)['status'],
      'paid',
    );

    // 5. Admin Delete MoMo QR cleans up storage
    final deleteQr = await http.delete(
      Uri.parse('$url/api/v1/admin/momo-qr'),
      headers: {'authorization': 'Bearer $adminToken'},
    );
    expect(deleteQr.statusCode, 200);
    final serveAfterDelete = await http.get(Uri.parse('$url/api/v1/subscriptions/momo-qr'));
    expect(serveAfterDelete.statusCode, 404);
  });

  test('P1 Google Email OAuth2 Redirect flow + Admin Dashboard track analytics + WebSocket Room CRUD', () async {
    final p1Repo = InMemoryMusicRepository();
    final googleSvc = GoogleAuthService(
      clientId: 'google-web-client.apps.googleusercontent.com',
      clientSecret: 'google-web-secret',
      customCodeExchanger: ({required String code, required String redirectUri}) async {
        if (code == 'google_auth_code_ok') {
          return const GoogleIdentity(
            sub: 'g_sub_kiet_01',
            email: 'kiet.google@gmail.com',
            emailVerified: true,
            displayName: 'Kiệt Google',
            avatarUrl: 'https://lh3.googleusercontent.com/kiet.png',
          );
        }
        return null;
      },
    );
    final hub = RoomRealtimeHub();
    final p1Server = await shelf_io.serve(
      createDreamServerHandler(
        repository: p1Repo,
        jwtService: JwtService(secret: 'p1_test_secret_key_that_is_longer_than_32_characters!'),
        googleAuthService: googleSvc,
        roomHub: hub,
        adminEmails: {'kiet.google@gmail.com'},
      ),
      InternetAddress.loopbackIPv4,
      0,
    );
    final p1Base = 'http://127.0.0.1:${p1Server.port}';
    addTearDown(() => p1Server.close(force: true));

    // 1. Google Email OAuth 2.0 Redirect flow (start -> state CSRF check -> callback -> redirect with JWTs)
    final cfgRes = await http.get(Uri.parse('$p1Base/api/v1/config/public'));
    final cfgData = (jsonDecode(cfgRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(cfgData['googleOAuthRedirectEnabled'], isTrue);

    final startRes = await http.get(
      Uri.parse('$p1Base/api/v1/auth/google/start?format=json&redirect=https://music.dream.vn'),
    );
    expect(startRes.statusCode, 200);
    final startData = (jsonDecode(startRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    final oauthState = startData['state'] as String;
    expect(startData['authorizationUrl'] as String, contains('accounts.google.com/o/oauth2/v2/auth'));

    final badStateRes = await http.get(
      Uri.parse('$p1Base/api/v1/auth/google/callback?code=google_auth_code_ok&state=fake_state'),
    );
    expect(badStateRes.statusCode, 400);

    final client = http.Client();
    addTearDown(client.close);
    final cbReq = http.Request(
      'GET',
      Uri.parse('$p1Base/api/v1/auth/google/callback?code=google_auth_code_ok&state=$oauthState'),
    )..followRedirects = false;
    final cbStreamed = await client.send(cbReq);
    expect(cbStreamed.statusCode, 302);
    final location = cbStreamed.headers['location'] ?? '';
    expect(location, startsWith('https://music.dream.vn#'));
    final fragParams = Uri.splitQueryString(Uri.parse(location).fragment);
    final adminToken = fragParams['google_access']!;
    expect(adminToken, isNotEmpty);

    // Verify minted token belongs to verified Google Admin user
    final meRes = await http.get(
      Uri.parse('$p1Base/api/v1/users/me'),
      headers: {'authorization': 'Bearer $adminToken'},
    );
    expect(meRes.statusCode, 200);
    final meData = (jsonDecode(meRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(meData['email'], 'kiet.google@gmail.com');
    expect(meData['emailVerified'], isTrue);
    expect(meData['isAdmin'], isTrue);

    // Register normal member
    final regMember = await http.post(
      Uri.parse('$p1Base/api/v1/auth/register'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({
        'email': 'member@dreammusic.app',
        'password': 'password123',
        'displayName': 'Listener B',
        'handle': 'listenerb',
      }),
    );
    final memberToken = ((jsonDecode(regMember.body) as Map<String, dynamic>)['data']
        as Map<String, dynamic>)['accessToken'] as String;

    // 2. Upload 2 tracks (1 public, 1 private) + upsert 2 external tracks -> Admin Dashboard counts all accurately!
    Future<String> uploadTrack(String title, String vis) async {
      final req = http.MultipartRequest('POST', Uri.parse('$p1Base/api/v1/tracks/upload'));
      req.headers['authorization'] = 'Bearer $adminToken';
      req.fields['title'] = title;
      req.fields['visibility'] = vis;
      req.fields['genreSlug'] = 'v-pop';
      req.files.add(http.MultipartFile.fromBytes('file', _fakeMp3Bytes(640), filename: '$title.mp3'));
      final res = await http.Response.fromStream(await req.send());
      expect(res.statusCode, 201);
      return ((jsonDecode(res.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>)['id']
          as String;
    }

    final pubTrackId = await uploadTrack('Public Hit', 'public');
    await uploadTrack('Private Demo', 'private');
    await p1Repo.upsertExternalTracks(const [
      TrackItem(
        id: 'aud_stat_1',
        title: 'Audius Track',
        artistId: 'a1',
        artistName: 'Audius Artist',
        albumTitle: 'Single',
        durationMs: 180000,
        coverUrl: '',
        genreSlug: 'electronic',
        moodTags: ['for_you'],
        playCount: 100,
        isLiked: false,
        isDownloaded: false,
        lyrics: [],
        sourceType: 'audius',
      ),
      TrackItem(
        id: 'dz_stat_1',
        title: 'Deezer Chart',
        artistId: 'a2',
        artistName: 'V-Pop Star',
        albumTitle: 'Single',
        durationMs: 210000,
        coverUrl: '',
        genreSlug: 'v-pop',
        moodTags: ['for_you'],
        playCount: 250,
        isLiked: false,
        isDownloaded: false,
        lyrics: [],
        sourceType: 'deezer',
      ),
    ]);

    // Non-admin blocked from dashboard (403)
    final memberDash = await http.get(
      Uri.parse('$p1Base/api/v1/admin/dashboard'),
      headers: {'authorization': 'Bearer $memberToken'},
    );
    expect(memberDash.statusCode, 403);

    // 3. WebSocket Room Real-Time Sync + Host-only Enforcement + Room CRUD (PATCH & DELETE)
    final createRoom = await http.post(
      Uri.parse('$p1Base/api/v1/rooms'),
      headers: {'authorization': 'Bearer $adminToken', 'content-type': 'application/json'},
      body: jsonEncode({'name': 'Backend WS Room'}),
    );
    expect(createRoom.statusCode, 201);
    final room = (jsonDecode(createRoom.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    final roomId = room['id'] as String;

    final joinRes = await http.post(
      Uri.parse('$p1Base/api/v1/rooms/join'),
      headers: {'authorization': 'Bearer $memberToken', 'content-type': 'application/json'},
      body: jsonEncode({'roomId': roomId}),
    );
    expect(joinRes.statusCode, 200);

    // Connect member WebSocket and listen for live broadcasts
    final wsUri = Uri.parse('ws://127.0.0.1:${p1Server.port}/ws/rooms/$roomId?token=$memberToken');
    final wsChannel = WebSocketChannel.connect(wsUri);
    addTearDown(() => wsChannel.sink.close());
    final receivedEvents = <Map<String, dynamic>>[];
    final eventController = StreamController<Map<String, dynamic>>.broadcast();
    final wsSub = wsChannel.stream.listen((raw) {
      if (raw is String) {
        final decoded = jsonDecode(raw) as Map<String, dynamic>;
        receivedEvents.add(decoded);
        eventController.add(decoded);
      }
    });
    addTearDown(() async {
      await wsSub.cancel();
      await eventController.close();
    });

    Future<Map<String, dynamic>> waitForEvent(String type) async {
      for (final e in receivedEvents) {
        if (e['type'] == type) return e;
      }
      return eventController.stream
          .firstWhere((e) => e['type'] == type)
          .timeout(const Duration(seconds: 4));
    }

    final snapshot = await waitForEvent('room.snapshot');
    expect((snapshot['room'] as Map<String, dynamic>)['id'], roomId);

    // Admin Dashboard reflects exact tracks (4 total: 2 uploaded + 2 external) + 1 active room + 1 live WS!
    final adminDash = await http.get(
      Uri.parse('$p1Base/api/v1/admin/dashboard'),
      headers: {'authorization': 'Bearer $adminToken'},
    );
    expect(adminDash.statusCode, 200);
    final stats = (jsonDecode(adminDash.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(stats['totalTracks'], 4);
    expect(stats['uploadedTracksCount'], 2);
    expect(stats['publicUploadedTracksCount'], 1);
    expect(stats['privateUploadedTracksCount'], 1);
    expect(stats['externalTracksCount'], 2);
    expect((stats['tracksBySource'] as Map<String, dynamic>)['audius'], 1);
    expect((stats['tracksBySource'] as Map<String, dynamic>)['deezer'], 1);
    expect(stats['activeRoomsCount'], 1);
    expect(stats['activeWsConnections'], greaterThanOrEqualTo(1));

    // Member cannot control playback while allowMemberControl == false (403 HOST_ONLY_CONTROL)
    final blockedPlayback = await http.post(
      Uri.parse('$p1Base/api/v1/rooms/$roomId/playback'),
      headers: {'authorization': 'Bearer $memberToken', 'content-type': 'application/json'},
      body: jsonEncode({'trackId': pubTrackId, 'isPlaying': true, 'positionMs': 1000}),
    );
    expect(blockedPlayback.statusCode, 403);

    // Host updates room name & enables allowMemberControl -> WebSocket receives room.updated
    final patchRoom = await http.patch(
      Uri.parse('$p1Base/api/v1/rooms/$roomId'),
      headers: {'authorization': 'Bearer $adminToken', 'content-type': 'application/json'},
      body: jsonEncode({'name': 'Jam Room Live', 'allowMemberControl': true}),
    );
    expect(patchRoom.statusCode, 200);
    final updatedEvt = await waitForEvent('room.updated');
    expect((updatedEvt['room'] as Map<String, dynamic>)['name'], 'Jam Room Live');
    expect((updatedEvt['room'] as Map<String, dynamic>)['allowMemberControl'], isTrue);

    // Now Member CAN control playback -> WebSocket receives room.playback_updated with serverTimestampMs!
    final memberPlay = await http.post(
      Uri.parse('$p1Base/api/v1/rooms/$roomId/playback'),
      headers: {'authorization': 'Bearer $memberToken', 'content-type': 'application/json'},
      body: jsonEncode({'trackId': pubTrackId, 'isPlaying': true, 'positionMs': 2500}),
    );
    expect(memberPlay.statusCode, 200);
    final playbackEvt = await waitForEvent('room.playback_updated');
    expect(playbackEvt['serverTimestampMs'], isA<int>());
    expect((playbackEvt['room'] as Map<String, dynamic>)['positionMs'], 2500);

    // Host deletes room -> WebSocket receives room.closed!
    final deleteRoom = await http.delete(
      Uri.parse('$p1Base/api/v1/rooms/$roomId'),
      headers: {'authorization': 'Bearer $adminToken'},
    );
    expect(deleteRoom.statusCode, 200);
    final closedEvt = await waitForEvent('room.closed');
    expect(closedEvt['roomId'], roomId);
  });

  test('P2 S3/R2 SigV4 Storage & Presigned URL offloading on /stream', () async {
    final storedObjects = <String, Uint8List>{};
    final mockS3Http = MockClient((req) async {
      expect(req.headers['authorization'], startsWith('AWS4-HMAC-SHA256 Credential=R2_ACCESS/'));
      expect(req.headers['x-amz-content-sha256'], isNotEmpty);
      expect(req.headers['x-amz-date'], isNotEmpty);
      final key = req.url.path;
      if (req.method == 'PUT') {
        storedObjects[key] = Uint8List.fromList(req.bodyBytes);
        return http.Response('', 200);
      }
      if (req.method == 'HEAD') {
        final bytes = storedObjects[key];
        if (bytes == null) return http.Response('', 404);
        return http.Response('', 200, headers: {'content-length': '${bytes.length}'});
      }
      if (req.method == 'GET') {
        final bytes = storedObjects[key];
        if (bytes == null) return http.Response('', 404);
        return http.Response.bytes(bytes, 200);
      }
      if (req.method == 'DELETE') {
        storedObjects.remove(key);
        return http.Response('', 204);
      }
      return http.Response('', 405);
    });

    final s3 = S3AudioFileStorage(
      endpoint: 'https://r2.dreammusic.example.com',
      bucket: 'dream-media',
      accessKeyId: 'R2_ACCESS',
      secretAccessKey: 'R2_SECRET_KEY_VALUE',
      region: 'auto',
      usePresignedStream: true,
      httpClient: mockS3Http,
    );

    final s3Repo = InMemoryMusicRepository();
    final s3Server = await shelf_io.serve(
      createDreamServerHandler(
        repository: s3Repo,
        jwtService: JwtService(secret: 's3_sigv4_test_secret_over_32_characters_2026!'),
        audioStorage: s3,
        billingEnabled: false,
        adminDashboardEnabled: false,
      ),
      InternetAddress.loopbackIPv4,
      0,
    );
    final s3Base = 'http://127.0.0.1:${s3Server.port}';
    addTearDown(() => s3Server.close(force: true));

    // Login & upload track into S3 mock storage
    final loginRes = await http.post(
      Uri.parse('$s3Base/api/v1/auth/login'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'email': 'minhanh@dreammusic.app', 'password': 'dream2026'}),
    );
    final token = ((jsonDecode(loginRes.body) as Map<String, dynamic>)['data']
        as Map<String, dynamic>)['accessToken'] as String;

    final upReq = http.MultipartRequest('POST', Uri.parse('$s3Base/api/v1/tracks/upload'));
    upReq.headers['authorization'] = 'Bearer $token';
    upReq.fields['title'] = 'R2 Cloud Song';
    upReq.files.add(http.MultipartFile.fromBytes('file', _fakeMp3Bytes(512), filename: 'r2.mp3'));
    final upRes = await http.Response.fromStream(await upReq.send());
    expect(upRes.statusCode, 201);
    final trackId = ((jsonDecode(upRes.body) as Map<String, dynamic>)['data']
        as Map<String, dynamic>)['id'] as String;

    // Stream endpoint returns direct AWS SigV4 Presigned GET URL to Cloudflare R2
    final streamRes = await http.get(
      Uri.parse('$s3Base/api/v1/tracks/$trackId/stream?quality=lossless'),
      headers: {'authorization': 'Bearer $token'},
    );
    expect(streamRes.statusCode, 200);
    final streamData = (jsonDecode(streamRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(streamData['grantedQuality'], 'lossless');
    final presigned = streamData['streamUrl'] as String;
    expect(presigned, startsWith('https://r2.dreammusic.example.com/dream-media/'));
    expect(presigned, contains('X-Amz-Algorithm=AWS4-HMAC-SHA256'));
    expect(presigned, contains('X-Amz-Signature='));
    expect(presigned, contains('X-Amz-Expires=900'));

    // Deleting track also deletes object from S3
    final delRes = await http.delete(
      Uri.parse('$s3Base/api/v1/tracks/$trackId'),
      headers: {'authorization': 'Bearer $token'},
    );
    expect(delRes.statusCode, 200);
    expect(storedObjects, isEmpty);
  });

  test('P2 FFmpeg Async Transcoder Worker produces 128k/320k variants, routes /audio?quality=standard & cleans up', () async {
    final tmpDir = await Directory.systemTemp.createTemp('dream_ffmpeg_test_');
    addTearDown(() async {
      if (await tmpDir.exists()) await tmpDir.delete(recursive: true);
    });
    final storage = LocalAudioFileStorage(baseDir: tmpDir.path);
    final jobDone = Completer<String>();
    final transcoder = AudioTranscoderService(
      storage: storage,
      enabled: true,
      onJobStatus: (status) {
        if (!jobDone.isCompleted) jobDone.complete(status);
      },
      commandRunner: (exe, args) async {
        if (args.contains('-version')) {
          return ProcessResult(1, 0, 'ffmpeg version 6.1', '');
        }
        // Write synthetic transcoded output to the last arg path
        final outFile = File(args.last);
        await outFile.writeAsBytes([0x00, 0x00, 0x00, 0x18, 0x66, 0x74, 0x79, 0x70]);
        return ProcessResult(2, 0, 'ok', '');
      },
    );

    final repo = InMemoryMusicRepository();
    final metrics = PrometheusMetrics();
    final server = await shelf_io.serve(
      createDreamServerHandler(
        repository: repo,
        jwtService: JwtService(secret: 'ffmpeg_test_secret_key_length_over_32_characters!'),
        audioStorage: storage,
        transcoder: transcoder,
        metrics: metrics,
        billingEnabled: false,
        adminDashboardEnabled: false,
      ),
      InternetAddress.loopbackIPv4,
      0,
    );
    final url = 'http://127.0.0.1:${server.port}';
    addTearDown(() => server.close(force: true));

    final loginRes = await http.post(
      Uri.parse('$url/api/v1/auth/login'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({'email': 'minhanh@dreammusic.app', 'password': 'dream2026'}),
    );
    final token = ((jsonDecode(loginRes.body) as Map<String, dynamic>)['data']
        as Map<String, dynamic>)['accessToken'] as String;

    final upReq = http.MultipartRequest('POST', Uri.parse('$url/api/v1/tracks/upload'));
    upReq.headers['authorization'] = 'Bearer $token';
    upReq.fields['title'] = 'Adaptive Audio';
    upReq.files.add(http.MultipartFile.fromBytes('file', _fakeMp3Bytes(512), filename: 'adaptive.mp3'));
    final upRes = await http.Response.fromStream(await upReq.send());
    expect(upRes.statusCode, 201);
    final trackId = ((jsonDecode(upRes.body) as Map<String, dynamic>)['data']
        as Map<String, dynamic>)['id'] as String;

    // Wait for async FFmpeg worker to finish
    expect(await jobDone.future.timeout(const Duration(seconds: 4)), 'completed');
    expect(transcoder.completedJobs, 1);

    // Streaming ?quality=standard serves the transcoded audio/mp4 128k variant!
    final stdAudio = await http.get(
      Uri.parse('$url/api/v1/tracks/$trackId/audio?quality=standard'),
      headers: {'authorization': 'Bearer $token'},
    );
    expect(stdAudio.statusCode, 200);
    expect(stdAudio.headers['content-type'], 'audio/mp4');
    expect(stdAudio.bodyBytes.length, 8);

    // Delete track cleans up transcoded variants too
    final delRes = await http.delete(
      Uri.parse('$url/api/v1/tracks/$trackId'),
      headers: {'authorization': 'Bearer $token'},
    );
    expect(delRes.statusCode, 200);
    expect(await transcoder.resolveVariantForQuality(trackId, 'standard'), isNull);
  });

  test('P3 Personalized Feature Flags (hidden billing/admin), Prometheus /metrics & Sentry Envelope', () async {
    final repo = InMemoryMusicRepository();
    final hub = RoomRealtimeHub();
    final metrics = PrometheusMetrics(
      activeWsConnectionsProvider: () => hub.activeConnectionCount,
    );
    final server = await shelf_io.serve(
      createDreamServerHandler(
        repository: repo,
        jwtService: JwtService(secret: 'p3_metrics_secret_key_length_over_32_characters!'),
        roomHub: hub,
        metrics: metrics,
        billingEnabled: false,
        adminDashboardEnabled: false,
      ),
      InternetAddress.loopbackIPv4,
      0,
    );
    final url = 'http://127.0.0.1:${server.port}';
    addTearDown(() => server.close(force: true));

    // 1. Public config reports billing & admin hidden in Personalized Edition
    final pubCfg = await http.get(Uri.parse('$url/api/v1/config/public'));
    expect(pubCfg.statusCode, 200);
    final cfgData = (jsonDecode(pubCfg.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(cfgData['billingEnabled'], isFalse);
    expect(cfgData['adminDashboardEnabled'], isFalse);

    // Billing & Admin endpoints are hidden (404) while code stays preserved
    final hiddenPlans = await http.get(Uri.parse('$url/api/v1/subscriptions/plans'));
    expect(hiddenPlans.statusCode, 404);
    final hiddenAdmin = await http.get(Uri.parse('$url/api/v1/admin/dashboard'));
    expect(hiddenAdmin.statusCode, 404);

    // 2. Prometheus GET /metrics returns valid 0.0.4 exposition text
    final metricsRes = await http.get(Uri.parse('$url/metrics'));
    expect(metricsRes.statusCode, 200);
    expect(metricsRes.headers['content-type'], contains('text/plain'));
    expect(metricsRes.body, contains('dream_http_requests_total'));
    expect(metricsRes.body, contains('dream_http_request_duration_ms_bucket'));
    expect(metricsRes.body, contains('dream_ws_active_connections 0'));
    expect(metricsRes.body, contains('dream_process_uptime_seconds'));

    // 3. SentryReporter parses DSN & generates valid 3-line Sentry Envelope
    final sentry = SentryReporter(
      dsn: 'https://publickey123@o12345.ingest.sentry.io/67890',
      environment: 'production',
    );
    expect(sentry.isEnabled, isTrue);
    final envelope = sentry.buildEnvelope(
      error: StateError('test failure'),
      stackTrace: StackTrace.current,
      requestId: 'req_test_1',
      method: 'GET',
      path: '/api/v1/discover',
    );
    final lines = envelope.trim().split('\n');
    expect(lines.length, 3);
    expect((jsonDecode(lines[0]) as Map<String, dynamic>)['dsn'], contains('sentry.io'));
    expect((jsonDecode(lines[2]) as Map<String, dynamic>)['environment'], 'production');
  });

  test('Library Playlist Reorder API (PUT /tracks/reorder) + Full Track Metadata Update CRUD', () async {
    final repo = InMemoryMusicRepository();
    final storageDir = await Directory.systemTemp.createTemp('dream_library_reorder_test_');
    addTearDown(() => storageDir.delete(recursive: true));

    final server = await shelf_io.serve(
      createDreamServerHandler(
        repository: repo,
        jwtService: JwtService(secret: 'library_reorder_secret_key_length_over_32_chars!'),
        audioStorage: LocalAudioFileStorage(baseDir: storageDir.path),
      ),
      InternetAddress.loopbackIPv4,
      0,
    );
    final url = 'http://127.0.0.1:${server.port}';
    addTearDown(() => server.close(force: true));

    Future<String> registerUser(String email, String handle) async {
      final res = await http.post(
        Uri.parse('$url/api/v1/auth/register'),
        headers: {'content-type': 'application/json'},
        body: jsonEncode({
          'email': email,
          'password': 'password123',
          'displayName': handle,
          'handle': handle,
        }),
      );
      expect(res.statusCode, 201);
      final data = (jsonDecode(res.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      return data['accessToken'] as String;
    }

    Future<String> uploadTrack(String token, String title) async {
      final req = http.MultipartRequest('POST', Uri.parse('$url/api/v1/tracks/upload'));
      req.headers['authorization'] = 'Bearer $token';
      req.fields['title'] = title;
      req.fields['artistName'] = 'Tester';
      req.fields['albumTitle'] = 'Original Album';
      req.fields['genreSlug'] = 'indie-viet';
      req.fields['visibility'] = 'public';
      req.files.add(
        http.MultipartFile.fromBytes(
          'file',
          List<int>.filled(256, 7),
          filename: '$title.mp3',
        ),
      );
      final res = await http.Response.fromStream(await req.send());
      expect(res.statusCode, 201);
      final data = (jsonDecode(res.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
      return data['id'] as String;
    }

    final ownerToken = await registerUser('owner_lib@dream.app', 'owner_lib');
    final strangerToken = await registerUser('stranger_lib@dream.app', 'stranger_lib');

    final t1 = await uploadTrack(ownerToken, 'Track One');
    final t2 = await uploadTrack(ownerToken, 'Track Two');
    final t3 = await uploadTrack(ownerToken, 'Track Three');

    // 1. Update full track metadata (PATCH /api/v1/tracks/<id>)
    final patchTrack = await http.patch(
      Uri.parse('$url/api/v1/tracks/$t1'),
      headers: {
        'content-type': 'application/json',
        'authorization': 'Bearer $ownerToken',
      },
      body: jsonEncode({
        'title': 'Track One Remastered',
        'artistName': 'Kiệt Studio',
        'albumTitle': 'Sanctuary Vol 1',
        'genreSlug': 'v-pop',
        'visibility': 'private',
      }),
    );
    expect(patchTrack.statusCode, 200);
    final patchedData = (jsonDecode(patchTrack.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(patchedData['title'], 'Track One Remastered');
    expect(patchedData['artistName'], 'Kiệt Studio');
    expect(patchedData['albumTitle'], 'Sanctuary Vol 1');
    expect(patchedData['genreSlug'], 'v-pop');
    expect(patchedData['visibility'], 'private');

    // 2. Create playlist & add 3 tracks
    final createPl = await http.post(
      Uri.parse('$url/api/v1/playlists'),
      headers: {
        'content-type': 'application/json',
        'authorization': 'Bearer $ownerToken',
      },
      body: jsonEncode({
        'title': 'Đêm mưa Hà Nội',
        'description': 'Chill đêm',
        'isPublic': true,
      }),
    );
    expect(createPl.statusCode, 201);
    final plId = ((jsonDecode(createPl.body) as Map<String, dynamic>)['data']
        as Map<String, dynamic>)['id'] as String;

    for (final tid in [t1, t2, t3]) {
      final addRes = await http.post(
        Uri.parse('$url/api/v1/playlists/$plId/tracks'),
        headers: {
          'content-type': 'application/json',
          'authorization': 'Bearer $ownerToken',
        },
        body: jsonEncode({'trackId': tid}),
      );
      expect(addRes.statusCode, 200);
    }

    // 3. Reorder playlist tracks atomically -> [t3, t1, t2]
    final reorderRes = await http.put(
      Uri.parse('$url/api/v1/playlists/$plId/tracks/reorder'),
      headers: {
        'content-type': 'application/json',
        'authorization': 'Bearer $ownerToken',
      },
      body: jsonEncode({'trackIds': [t3, t1]}), // omits t2 -> must preserve t2 at end
    );
    expect(reorderRes.statusCode, 200);
    final reorderedTracks = (((jsonDecode(reorderRes.body) as Map<String, dynamic>)['data']
            as Map<String, dynamic>)['tracks'] as List<dynamic>)
        .map((e) => (e as Map<String, dynamic>)['id'])
        .toList();
    expect(reorderedTracks, [t3, t1, t2]);

    // 4. Non-owner attempting to reorder receives 403 FORBIDDEN
    final forbiddenReorder = await http.put(
      Uri.parse('$url/api/v1/playlists/$plId/tracks/reorder'),
      headers: {
        'content-type': 'application/json',
        'authorization': 'Bearer $strangerToken',
      },
      body: jsonEncode({'trackIds': [t2, t1, t3]}),
    );
    expect(forbiddenReorder.statusCode, 403);
  });

  test('Auto-Synced Lyrics via free LRCLIB (title sanitizer, DB cache, external tracks & full CRUD)', () async {
    var lrclibCalls = 0;
    final mockLrclibHttp = MockClient((req) async {
      lrclibCalls++;
      expect(req.url.host, 'lrclib.net');
      if (req.url.path == '/api/get') {
        expect(req.url.queryParameters['track_name'], 'Nơi Này Có Anh');
        return http.Response.bytes(
          utf8.encode(
            jsonEncode({
              'trackName': 'Nơi Này Có Anh',
              'artistName': 'Sơn Tùng M-TP',
              'duration': 260,
              'instrumental': false,
              'syncedLyrics':
                  '[00:21.19] Em là ai từ đâu bước đến nơi đây\n[00:26.33] Em là ai tựa như ánh nắng ban mai',
            }),
          ),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        );
      }
      return http.Response('[]', 200);
    });

    final repo = InMemoryMusicRepository();
    final server = await shelf_io.serve(
      createDreamServerHandler(
        repository: repo,
        jwtService: JwtService(secret: 'lrclib_test_secret_key_length_over_32_characters!'),
        lyricsService: LrclibLyricsService(httpClient: mockLrclibHttp),
      ),
      InternetAddress.loopbackIPv4,
      0,
    );
    final url = 'http://127.0.0.1:${server.port}';
    addTearDown(() => server.close(force: true));

    // Register a user for authenticated PUT/DELETE CRUD
    final reg = await http.post(
      Uri.parse('$url/api/v1/auth/register'),
      headers: {'content-type': 'application/json'},
      body: jsonEncode({
        'email': 'lyrics_user@dream.app',
        'password': 'password123',
        'displayName': 'Lyric Tester',
        'handle': 'lyrictester',
      }),
    );
    final token = ((jsonDecode(reg.body) as Map<String, dynamic>)['data']
        as Map<String, dynamic>)['accessToken'] as String;

    // 1. Auto-resolve synced lyrics for external Deezer track with noisy "(Official MV)" suffix
    final firstRes = await http.get(
      Uri.parse(
        '$url/api/v1/tracks/dz_999/lyrics?title=${Uri.encodeQueryComponent("Nơi Này Có Anh (Official MV)")}&artist=${Uri.encodeQueryComponent("Sơn Tùng M-TP")}&durationMs=260000',
      ),
    );
    expect(firstRes.statusCode, 200);
    final firstData = (jsonDecode(firstRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(firstData['source'], 'lrclib_synced');
    expect(firstData['isSynced'], isTrue);
    final lines = firstData['lines'] as List<dynamic>;
    expect(lines.length, 2);
    expect((lines.first as Map<String, dynamic>)['timeMs'], 21190);
    expect(lrclibCalls, 1);

    // 2. Second request serves straight from DB cache (0 additional LRCLIB calls)
    final cachedRes = await http.get(
      Uri.parse('$url/api/v1/tracks/dz_999/lyrics?title=No+Call'),
    );
    expect(cachedRes.statusCode, 200);
    final cachedData = (jsonDecode(cachedRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(cachedData['source'], 'cached');
    expect((cachedData['lines'] as List<dynamic>).length, 2);
    expect(lrclibCalls, 1);

    // 3. Update custom lyrics (PUT)
    final putRes = await http.put(
      Uri.parse('$url/api/v1/tracks/dz_999/lyrics'),
      headers: {
        'content-type': 'application/json',
        'authorization': 'Bearer $token',
      },
      body: jsonEncode({'lyricsText': '[00:05.00] Lời tùy chỉnh 1\n[00:10.00] Lời tùy chỉnh 2'}),
    );
    expect(putRes.statusCode, 200);
    final putData = (jsonDecode(putRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(putData['source'], 'custom');
    expect(((putData['lines'] as List<dynamic>).first as Map<String, dynamic>)['line'], 'Lời tùy chỉnh 1');

    // 4. Delete lyrics (DELETE)
    final delRes = await http.delete(
      Uri.parse('$url/api/v1/tracks/dz_999/lyrics'),
      headers: {'authorization': 'Bearer $token'},
    );
    expect(delRes.statusCode, 200);
    expect(await repo.getTrackLyrics('dz_999'), isEmpty);
  });
}
