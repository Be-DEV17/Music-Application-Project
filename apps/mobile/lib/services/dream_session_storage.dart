import 'package:shared_preferences/shared_preferences.dart';

/// Persistent storage for user session tokens, server URL, and UI preferences.
abstract class DreamSessionStorage {
  Future<String?> readBaseUrl();
  Future<void> saveBaseUrl(String baseUrl);

  Future<({String? accessToken, String? refreshToken})> readTokens();
  Future<void> saveTokens({String? accessToken, String? refreshToken});
  Future<void> clearTokens();

  Future<bool?> readDarkMode();
  Future<void> saveDarkMode(bool isDark);
}

class PrefsDreamSessionStorage implements DreamSessionStorage {
  static const _keyBaseUrl = 'dream_base_url';
  static const _keyAccessToken = 'dream_access_token';
  static const _keyRefreshToken = 'dream_refresh_token';
  static const _keyDarkMode = 'dream_dark_mode';

  Future<SharedPreferences?> _prefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<String?> readBaseUrl() async {
    final prefs = await _prefs();
    return prefs?.getString(_keyBaseUrl);
  }

  @override
  Future<void> saveBaseUrl(String baseUrl) async {
    final prefs = await _prefs();
    await prefs?.setString(_keyBaseUrl, baseUrl);
  }

  @override
  Future<({String? accessToken, String? refreshToken})> readTokens() async {
    final prefs = await _prefs();
    return (
      accessToken: prefs?.getString(_keyAccessToken),
      refreshToken: prefs?.getString(_keyRefreshToken),
    );
  }

  @override
  Future<void> saveTokens({String? accessToken, String? refreshToken}) async {
    final prefs = await _prefs();
    if (prefs == null) return;
    if (accessToken != null && accessToken.isNotEmpty) {
      await prefs.setString(_keyAccessToken, accessToken);
    } else {
      await prefs.remove(_keyAccessToken);
    }
    if (refreshToken != null && refreshToken.isNotEmpty) {
      await prefs.setString(_keyRefreshToken, refreshToken);
    } else {
      await prefs.remove(_keyRefreshToken);
    }
  }

  @override
  Future<void> clearTokens() async {
    final prefs = await _prefs();
    if (prefs == null) return;
    await prefs.remove(_keyAccessToken);
    await prefs.remove(_keyRefreshToken);
  }

  @override
  Future<bool?> readDarkMode() async {
    final prefs = await _prefs();
    return prefs?.getBool(_keyDarkMode);
  }

  @override
  Future<void> saveDarkMode(bool isDark) async {
    final prefs = await _prefs();
    await prefs?.setBool(_keyDarkMode, isDark);
  }
}

class MemoryDreamSessionStorage implements DreamSessionStorage {
  String? _baseUrl;
  String? _accessToken;
  String? _refreshToken;
  bool? _darkMode;

  @override
  Future<String?> readBaseUrl() async => _baseUrl;

  @override
  Future<void> saveBaseUrl(String baseUrl) async {
    _baseUrl = baseUrl;
  }

  @override
  Future<({String? accessToken, String? refreshToken})> readTokens() async => (
        accessToken: _accessToken,
        refreshToken: _refreshToken,
      );

  @override
  Future<void> saveTokens({String? accessToken, String? refreshToken}) async {
    _accessToken = accessToken;
    _refreshToken = refreshToken;
  }

  @override
  Future<void> clearTokens() async {
    _accessToken = null;
    _refreshToken = null;
  }

  @override
  Future<bool?> readDarkMode() async => _darkMode;

  @override
  Future<void> saveDarkMode(bool isDark) async {
    _darkMode = isDark;
  }
}
