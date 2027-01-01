import 'dart:convert';
import 'dart:math';
import 'package:http/http.dart' as http;

class GoogleIdentity {
  const GoogleIdentity({
    required this.sub,
    required this.email,
    required this.emailVerified,
    required this.displayName,
    required this.avatarUrl,
  });

  final String sub;
  final String email;
  final bool emailVerified;
  final String displayName;
  final String avatarUrl;
}

class _OAuthStateEntry {
  const _OAuthStateEntry({
    required this.frontendRedirectUri,
    required this.expiresAt,
  });

  final String frontendRedirectUri;
  final DateTime expiresAt;
}

typedef GoogleIdTokenVerifier = Future<GoogleIdentity?> Function(String idToken);
typedef GoogleAuthCodeExchanger = Future<GoogleIdentity?> Function({
  required String code,
  required String redirectUri,
});

/// Handles Google Email OAuth 2.0 both via:
/// 1. Server-side Authorization Code Redirect (`GET /api/v1/auth/google/start` -> `/callback`)
///    using `GOOGLE_CLIENT_ID` + `GOOGLE_CLIENT_SECRET` from `.env`.
/// 2. Direct ID Token verification (`POST /api/v1/auth/google`) for native Mobile/GIS clients.
class GoogleAuthService {
  GoogleAuthService({
    String clientId = '',
    String clientSecret = '',
    List<String> extraClientIds = const [],
    http.Client? httpClient,
    GoogleIdTokenVerifier? customVerifier,
    GoogleAuthCodeExchanger? customCodeExchanger,
  })  : clientId = clientId.trim(),
        clientSecret = clientSecret.trim(),
        _allowedAudiences = {
          if (clientId.trim().isNotEmpty) clientId.trim(),
          ...extraClientIds.map((e) => e.trim()).where((e) => e.isNotEmpty),
        },
        _httpClient = httpClient ?? http.Client(),
        _customVerifier = customVerifier,
        _customCodeExchanger = customCodeExchanger;

  final String clientId;
  final String clientSecret;
  final Set<String> _allowedAudiences;
  final http.Client _httpClient;
  final GoogleIdTokenVerifier? _customVerifier;
  final GoogleAuthCodeExchanger? _customCodeExchanger;
  final Map<String, _OAuthStateEntry> _pendingStates = <String, _OAuthStateEntry>{};

  bool get isConfigured => _allowedAudiences.isNotEmpty || _customVerifier != null;

  bool get isOAuthRedirectConfigured =>
      (clientId.isNotEmpty && clientSecret.isNotEmpty) || _customCodeExchanger != null;

  /// Generates a cryptographically random CSRF state token and builds the Google Consent URL.
  ({String state, Uri authorizationUrl}) startAuthorization({
    required String callbackUri,
    String frontendRedirectUri = '',
  }) {
    _pruneExpiredStates();
    final rng = Random.secure();
    final stateBytes = List<int>.generate(24, (_) => rng.nextInt(256));
    final state = base64Url.encode(stateBytes).replaceAll('=', '');
    _pendingStates[state] = _OAuthStateEntry(
      frontendRedirectUri: frontendRedirectUri.trim(),
      expiresAt: DateTime.now().toUtc().add(const Duration(minutes: 10)),
    );

    final authUrl = Uri.https('accounts.google.com', '/o/oauth2/v2/auth', {
      'client_id': clientId,
      'redirect_uri': callbackUri,
      'response_type': 'code',
      'scope': 'openid email profile',
      'access_type': 'online',
      'prompt': 'select_account',
      'state': state,
    });
    return (state: state, authorizationUrl: authUrl);
  }

  /// Validates and consumes a one-time OAuth CSRF state token.
  String? consumeState(String state) {
    _pruneExpiredStates();
    final entry = _pendingStates.remove(state.trim());
    if (entry == null) return null;
    if (DateTime.now().toUtc().isAfter(entry.expiresAt)) return null;
    return entry.frontendRedirectUri;
  }

  void _pruneExpiredStates() {
    final now = DateTime.now().toUtc();
    _pendingStates.removeWhere((_, v) => now.isAfter(v.expiresAt));
  }

  /// Exchanges a Google OAuth2 authorization `code` for user email/profile identity.
  Future<GoogleIdentity?> exchangeCodeForIdentity({
    required String code,
    required String redirectUri,
  }) async {
    final trimmed = code.trim();
    if (trimmed.isEmpty || !isOAuthRedirectConfigured) return null;

    if (_customCodeExchanger != null) {
      return _customCodeExchanger(code: trimmed, redirectUri: redirectUri);
    }

    try {
      final tokenRes = await _httpClient
          .post(
            Uri.https('oauth2.googleapis.com', '/token'),
            headers: {'content-type': 'application/x-www-form-urlencoded'},
            body: {
              'code': trimmed,
              'client_id': clientId,
              'client_secret': clientSecret,
              'redirect_uri': redirectUri,
              'grant_type': 'authorization_code',
            },
          )
          .timeout(const Duration(seconds: 8));
      if (tokenRes.statusCode != 200) return null;
      final tokenData = jsonDecode(tokenRes.body);
      if (tokenData is! Map<String, dynamic>) return null;

      final idToken = (tokenData['id_token'] as String? ?? '').trim();
      if (idToken.isNotEmpty) {
        final verified = await verifyIdToken(idToken);
        if (verified != null) return verified;
      }

      final accessToken = (tokenData['access_token'] as String? ?? '').trim();
      if (accessToken.isEmpty) return null;
      final userRes = await _httpClient
          .get(
            Uri.https('openidconnect.googleapis.com', '/v1/userinfo'),
            headers: {'authorization': 'Bearer $accessToken'},
          )
          .timeout(const Duration(seconds: 6));
      if (userRes.statusCode != 200) return null;
      final profile = jsonDecode(userRes.body);
      if (profile is! Map<String, dynamic>) return null;
      final email = (profile['email'] as String? ?? '').trim().toLowerCase();
      final verifiedRaw = profile['email_verified'];
      final emailVerified = verifiedRaw == true || '$verifiedRaw' == 'true';
      if (email.isEmpty || !emailVerified) return null;
      return GoogleIdentity(
        sub: (profile['sub'] as String? ?? '').trim(),
        email: email,
        emailVerified: true,
        displayName: ((profile['name'] as String? ?? '').trim()).isEmpty
            ? email.split('@').first
            : (profile['name'] as String).trim(),
        avatarUrl: (profile['picture'] as String? ?? '').trim(),
      );
    } catch (_) {
      return null;
    }
  }

  Future<GoogleIdentity?> verifyIdToken(String idToken) async {
    final trimmed = idToken.trim();
    if (trimmed.isEmpty || !isConfigured) return null;

    if (_customVerifier != null) {
      return _customVerifier(trimmed);
    }

    try {
      final uri = Uri.https('oauth2.googleapis.com', '/tokeninfo', {
        'id_token': trimmed,
      });
      final res = await _httpClient.get(uri).timeout(const Duration(seconds: 6));
      if (res.statusCode != 200) return null;
      final data = jsonDecode(res.body);
      if (data is! Map<String, dynamic>) return null;

      final aud = (data['aud'] as String? ?? '').trim();
      if (_allowedAudiences.isNotEmpty && !_allowedAudiences.contains(aud)) {
        return null;
      }

      final expRaw = data['exp'];
      final exp = expRaw is int ? expRaw : int.tryParse('$expRaw') ?? 0;
      final nowSec = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
      if (exp <= nowSec) return null;

      final email = (data['email'] as String? ?? '').trim().toLowerCase();
      final verifiedRaw = data['email_verified'];
      final emailVerified = verifiedRaw == true || '$verifiedRaw' == 'true';
      if (email.isEmpty || !emailVerified) return null;

      final sub = (data['sub'] as String? ?? '').trim();
      final name = (data['name'] as String? ?? '').trim();
      final picture = (data['picture'] as String? ?? '').trim();

      return GoogleIdentity(
        sub: sub,
        email: email,
        emailVerified: emailVerified,
        displayName: name.isEmpty ? email.split('@').first : name,
        avatarUrl: picture,
      );
    } catch (_) {
      return null;
    }
  }
}
