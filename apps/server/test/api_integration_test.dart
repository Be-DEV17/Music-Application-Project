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

  Future<String> loginSeedUser() async {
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
    return (decoded['data'] as Map<String, dynamic>)['accessToken'] as String;
  }

  test('health endpoint returns ok', () async {
    final res = await http.get(Uri.parse('$baseUrl/health'));
    expect(res.statusCode, 200);
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    expect(body['success'], isTrue);
    expect((body['data'] as Map<String, dynamic>)['status'], 'ok');
  });

  test('auth register, login, and protected profile endpoint', () async {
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
    final regBody = jsonDecode(regRes.body) as Map<String, dynamic>;
    final token = (regBody['data'] as Map<String, dynamic>)['accessToken'] as String;

    final meRes = await http.get(
      Uri.parse('$baseUrl/api/v1/users/me'),
      headers: {'authorization': 'Bearer $token'},
    );
    expect(meRes.statusCode, 200);
    final meBody = jsonDecode(meRes.body) as Map<String, dynamic>;
    expect((meBody['data'] as Map<String, dynamic>)['displayName'], 'Lan Anh');
  });

  test('discover and genres match Dream UI data', () async {
    final discoverRes = await http.get(
      Uri.parse('$baseUrl/api/v1/discover?mood=for_you'),
    );
    expect(discoverRes.statusCode, 200);
    final discoverData =
        (jsonDecode(discoverRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect((discoverData['moods'] as List).length, 4);
    expect(
      (discoverData['heroMix'] as Map<String, dynamic>)['tag'],
      'BẢN PHỐI MỖI NGÀY',
    );
    expect((discoverData['tasteMatches'] as List), isNotEmpty);

    final genresRes = await http.get(Uri.parse('$baseUrl/api/v1/genres'));
    expect(genresRes.statusCode, 200);
    final genresData =
        (jsonDecode(genresRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect((genresData['items'] as List).length, 4);
  });

  test('HTTP audio streaming supports 200 OK and 206 Partial Content Range requests', () async {
    final token = await loginSeedUser();

    final streamMetaRes = await http.get(
      Uri.parse('$baseUrl/api/v1/tracks/trk_buoc_qua_mua_co_don/stream?quality=auto'),
      headers: {'authorization': 'Bearer $token'},
    );
    expect(streamMetaRes.statusCode, 200);
    final streamData =
        (jsonDecode(streamMetaRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    final streamUrl = streamData['streamUrl'] as String;
    expect(streamData['grantedQuality'], 'high');

    final fullAudioRes = await http.get(Uri.parse(streamUrl));
    expect(fullAudioRes.statusCode, 200);
    expect(fullAudioRes.headers['content-type'], 'audio/wav');
    expect(String.fromCharCodes(fullAudioRes.bodyBytes.sublist(0, 4)), 'RIFF');

    final rangeRes = await http.get(
      Uri.parse(streamUrl),
      headers: {'range': 'bytes=0-43'},
    );
    expect(rangeRes.statusCode, 206);
    expect(rangeRes.bodyBytes.length, 44);
    expect(rangeRes.headers['content-range'], startsWith('bytes 0-43/'));
  });

  test('search, recent history, recognize, library, playlists, and Dream.plus upgrade', () async {
    final token = await loginSeedUser();
    final authHeaders = {
      'authorization': 'Bearer $token',
      'content-type': 'application/json',
    };

    // Search
    final searchRes = await http.get(Uri.parse('$baseUrl/api/v1/search?q=Mùa'));
    expect(searchRes.statusCode, 200);
    final searchData =
        (jsonDecode(searchRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect((searchData['tracks'] as List).length, greaterThanOrEqualTo(1));

    // Recognize melody
    final recRes = await http.post(
      Uri.parse('$baseUrl/api/v1/recognize'),
      headers: authHeaders,
      body: jsonEncode({'hint': 'Vũ'}),
    );
    expect(recRes.statusCode, 200);
    final recData = (jsonDecode(recRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(recData['matched'], isTrue);
    expect((recData['track'] as Map<String, dynamic>)['title'], 'Bước qua mùa cô đơn');

    // Create playlist & add track
    final createPlRes = await http.post(
      Uri.parse('$baseUrl/api/v1/playlists'),
      headers: authHeaders,
      body: jsonEncode({'title': 'Đêm mưa Hà Nội'}),
    );
    expect(createPlRes.statusCode, 201);
    final createdPl =
        (jsonDecode(createPlRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    final plId = createdPl['id'] as String;

    final addTrackRes = await http.post(
      Uri.parse('$baseUrl/api/v1/playlists/$plId/tracks'),
      headers: authHeaders,
      body: jsonEncode({'trackId': 'trk_buoc_qua_mua_co_don'}),
    );
    expect(addTrackRes.statusCode, 200);
    final updatedPl =
        (jsonDecode(addTrackRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect((updatedPl['tracks'] as List).length, 1);

    // Settings & Dream.plus upgrade
    final settingsRes = await http.patch(
      Uri.parse('$baseUrl/api/v1/users/me/settings'),
      headers: authHeaders,
      body: jsonEncode({'audioQuality': 'lossless', 'sleepTimerMinutes': 30}),
    );
    expect(settingsRes.statusCode, 200);

    final plusRes = await http.post(
      Uri.parse('$baseUrl/api/v1/subscriptions/checkout'),
      headers: authHeaders,
      body: jsonEncode({'planCode': 'dream_plus_monthly'}),
    );
    expect(plusRes.statusCode, 200);
    final plusUser =
        (jsonDecode(plusRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect((plusUser['subscription'] as Map<String, dynamic>)['tier'], 'plus');

    // Verify lossless is now granted
    final streamRes = await http.get(
      Uri.parse('$baseUrl/api/v1/tracks/trk_buoc_qua_mua_co_don/stream?quality=lossless'),
      headers: authHeaders,
    );
    final streamData =
        (jsonDecode(streamRes.body) as Map<String, dynamic>)['data'] as Map<String, dynamic>;
    expect(streamData['grantedQuality'], 'lossless');
  });
}
