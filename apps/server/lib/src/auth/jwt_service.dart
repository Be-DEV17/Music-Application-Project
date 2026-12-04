import 'dart:convert';
import 'package:crypto/crypto.dart';

/// Lightweight HMAC-SHA256 JWT token helper and password hashing service.
class JwtService {
  JwtService({required String secret}) : _secretBytes = utf8.encode(secret);

  final List<int> _secretBytes;

  String signUserToken({
    required String userId,
    required String email,
    Duration ttl = const Duration(days: 7),
  }) {
    final header = _base64UrlEncodeJson({'alg': 'HS256', 'typ': 'JWT'});
    final exp = DateTime.now().toUtc().add(ttl).millisecondsSinceEpoch ~/ 1000;
    final payload = _base64UrlEncodeJson({
      'sub': userId,
      'email': email,
      'exp': exp,
    });
    final signingInput = '$header.$payload';
    final sig = _sign(signingInput);
    return '$signingInput.$sig';
  }

  String? verifyAndExtractUserId(String token) {
    final parts = token.split('.');
    if (parts.length != 3) return null;

    final signingInput = '${parts[0]}.${parts[1]}';
    final expectedSig = _sign(signingInput);
    if (!_constantTimeEquals(parts[2], expectedSig)) return null;

    try {
      final normalized = base64Url.normalize(parts[1]);
      final payloadJson = utf8.decode(base64Url.decode(normalized));
      final payload = jsonDecode(payloadJson) as Map<String, dynamic>;
      final exp = payload['exp'] as int?;
      final now = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
      if (exp == null || exp < now) return null;
      return payload['sub'] as String?;
    } catch (_) {
      return null;
    }
  }

  static String hashPassword(String password) {
    final digest = sha256.convert(utf8.encode('dream_salt:$password'));
    return 'sha256:$digest';
  }

  static bool verifyPassword(String password, String storedHash) {
    return hashPassword(password) == storedHash;
  }

  String _base64UrlEncodeJson(Map<String, dynamic> map) {
    final jsonBytes = utf8.encode(jsonEncode(map));
    return base64Url.encode(jsonBytes).replaceAll('=', '');
  }

  String _sign(String input) {
    final hmac = Hmac(sha256, _secretBytes);
    final digest = hmac.convert(utf8.encode(input));
    return base64Url.encode(digest.bytes).replaceAll('=', '');
  }

  bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var result = 0;
    for (var i = 0; i < a.length; i++) {
      result |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return result == 0;
  }
}
