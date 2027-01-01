import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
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

/// HMAC-SHA256 JWT helper and PBKDF2-HMAC-SHA256 password hashing utility.
class JwtService {
  JwtService({required String secret}) : _secretBytes = utf8.encode(secret);

  static const String defaultDevSecret = 'dream_dev_jwt_secret_2026';
  static const int defaultPbkdf2Iterations = 60000;
  static const int _saltByteLength = 16;
  static const int _derivedKeyLength = 32;

  final List<int> _secretBytes;
  final Set<String> _revokedJtis = <String>{};
  int _jtiSeq = 0;

  /// Guards against booting a production server with a weak or default JWT secret.
  static void validateProductionSecret({
    required String appEnv,
    required String jwtSecret,
  }) {
    if (appEnv.toLowerCase() != 'production') return;
    final trimmed = jwtSecret.trim();
    if (trimmed.isEmpty || trimmed == defaultDevSecret || trimmed.length < 32) {
      throw StateError(
        'JWT_SECRET không an toàn cho môi trường production (phải >= 32 ký tự và khác giá trị mặc định).',
      );
    }
  }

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
    if (!constantTimeEquals(parts[2], expectedSig)) return null;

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

  /// Hashes a password with PBKDF2-HMAC-SHA256 and a cryptographically random 16-byte salt.
  static String hashPassword(
    String password, {
    int iterations = defaultPbkdf2Iterations,
    Uint8List? saltOverride,
  }) {
    final salt = saltOverride ?? _generateRandomBytes(_saltByteLength);
    final derived = _pbkdf2HmacSha256(
      utf8.encode(password),
      salt,
      iterations,
      _derivedKeyLength,
    );
    final saltEncoded = base64Url.encode(salt).replaceAll('=', '');
    final hashEncoded = base64Url.encode(derived).replaceAll('=', '');
    return 'pbkdf2_sha256\$$iterations\$$saltEncoded\$$hashEncoded';
  }

  /// Legacy SHA-256 format kept only to verify pre-P0 accounts prior to automatic re-hashing.
  static String legacySha256Hash(String password) {
    final digest = sha256.convert(utf8.encode('dream_salt:$password'));
    return 'sha256:$digest';
  }

  /// Returns true when a stored hash uses the legacy static-salt format or fewer iterations.
  static bool needsPasswordRehash(String storedHash) {
    if (!storedHash.startsWith('pbkdf2_sha256\$')) return true;
    final parts = storedHash.split('\$');
    if (parts.length != 4) return true;
    final iterations = int.tryParse(parts[1]) ?? 0;
    return iterations < defaultPbkdf2Iterations;
  }

  /// Verifies both PBKDF2-HMAC-SHA256 and legacy SHA-256 password hashes in constant time.
  static bool verifyPassword(String password, String storedHash) {
    if (storedHash.startsWith('pbkdf2_sha256\$')) {
      final parts = storedHash.split('\$');
      if (parts.length != 4) return false;
      final iterations = int.tryParse(parts[1]);
      if (iterations == null || iterations <= 0 || iterations > 2000000) {
        return false;
      }
      try {
        final salt = Uint8List.fromList(
          base64Url.decode(base64Url.normalize(parts[2])),
        );
        final expectedHash = base64Url.decode(base64Url.normalize(parts[3]));
        final actual = _pbkdf2HmacSha256(
          utf8.encode(password),
          salt,
          iterations,
          expectedHash.length,
        );
        return _constantTimeBytesEquals(actual, expectedHash);
      } catch (_) {
        return false;
      }
    }
    if (storedHash.startsWith('sha256:')) {
      return constantTimeEquals(legacySha256Hash(password), storedHash);
    }
    return false;
  }

  static Uint8List _generateRandomBytes(int length) {
    final rng = Random.secure();
    final bytes = Uint8List(length);
    for (var i = 0; i < length; i++) {
      bytes[i] = rng.nextInt(256);
    }
    return bytes;
  }

  static Uint8List _pbkdf2HmacSha256(
    List<int> passwordBytes,
    Uint8List salt,
    int iterations,
    int keyLength,
  ) {
    final hmac = Hmac(sha256, passwordBytes);
    const hashLen = 32;
    final blockCount = (keyLength + hashLen - 1) ~/ hashLen;
    final output = Uint8List(blockCount * hashLen);
    final saltBlock = Uint8List(salt.length + 4);
    saltBlock.setRange(0, salt.length, salt);

    for (var blockIndex = 1; blockIndex <= blockCount; blockIndex++) {
      saltBlock[salt.length] = (blockIndex >> 24) & 0xff;
      saltBlock[salt.length + 1] = (blockIndex >> 16) & 0xff;
      saltBlock[salt.length + 2] = (blockIndex >> 8) & 0xff;
      saltBlock[salt.length + 3] = blockIndex & 0xff;

      var u = hmac.convert(saltBlock).bytes;
      final t = Uint8List.fromList(u);
      for (var i = 1; i < iterations; i++) {
        u = hmac.convert(u).bytes;
        for (var j = 0; j < hashLen; j++) {
          t[j] ^= u[j];
        }
      }
      output.setRange((blockIndex - 1) * hashLen, blockIndex * hashLen, t);
    }
    return Uint8List.sublistView(output, 0, keyLength);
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

  static bool constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var result = 0;
    for (var i = 0; i < a.length; i++) {
      result |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return result == 0;
  }

  static bool _constantTimeBytesEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var result = 0;
    for (var i = 0; i < a.length; i++) {
      result |= a[i] ^ b[i];
    }
    return result == 0;
  }
}
