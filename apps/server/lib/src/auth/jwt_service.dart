import 'dart:convert';
import 'package:crypto/crypto.dart';

class TokenClaims {
  const TokenClaims({
    required this.userId,
    required this.email,
    required this.tokenType,
    required this.jti,
  });

  final String userId;
  final String email;
  final String tokenType;
  final String jti;
}

/// HMAC-SHA256 JWT token helper with access/refresh token support and revocation.
class JwtService {
  JwtService({required String secret}) : _secretBytes = utf8.encode(secret);

  final List<int> _secretBytes;
  final Set<String> _revokedJtis = <String>{};
  int _jtiSeq = 0;

  String signUserToken({
    required String userId,
    required String email,
    Duration ttl = const Duration(hours: 2),
  }) {
    return _signToken(
      userId: userId,
      email: email,
      tokenType: 'access',
      ttl: ttl,
    );
  }

  String signRefreshToken({
    required String userId,
    required String email,
    Duration ttl = const Duration(days: 30),
  }) {
    return _signToken(
      userId: userId,
      email: email,
      tokenType: 'refresh',
      ttl: ttl,
    );
  }

  String _signToken({
    required String userId,
    required String email,
    required String tokenType,
    required Duration ttl,
  }) {
    final header = _base64UrlEncodeJson({'alg': 'HS256', 'typ': 'JWT'});
    final now = DateTime.now().toUtc();
    final exp = now.add(ttl).millisecondsSinceEpoch ~/ 1000;
    final jti = '${now.microsecondsSinceEpoch}_${++_jtiSeq}';
    final payload = _base64UrlEncodeJson({
      'sub': userId,
      'email': email,
      'type': tokenType,
      'jti': jti,
      'exp': exp,
    });
    final signingInput = '$header.$payload';
    final sig = _sign(signingInput);
    return '$signingInput.$sig';
  }

  String? verifyAndExtractUserId(String token) {
    return verifyToken(token, expectedType: 'access')?.userId;
  }

  TokenClaims? verifyToken(String token, {String expectedType = 'access'}) {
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

      final type = payload['type'] as String? ?? 'access';
      if (type != expectedType) return null;

      final jti = payload['jti'] as String? ?? '';
      if (jti.isNotEmpty && _revokedJtis.contains(jti)) return null;

      final sub = payload['sub'] as String?;
      if (sub == null || sub.isEmpty) return null;

      return TokenClaims(
        userId: sub,
        email: payload['email'] as String? ?? '',
        tokenType: type,
        jti: jti,
      );
    } catch (_) {
      return null;
    }
  }

  void revokeToken(String token) {
    final claims = verifyToken(token, expectedType: 'access') ??
        verifyToken(token, expectedType: 'refresh');
    if (claims != null && claims.jti.isNotEmpty) {
      _revokedJtis.add(claims.jti);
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
