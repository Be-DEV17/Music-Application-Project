/// Cấu hình API Key cho các nguồn nhạc ngoài (CHỈ khai báo trong `.env` hoặc
/// source code cục bộ, KHÔNG hiển thị ô nhập Key trên giao diện người dùng và
/// KHÔNG commit key thật lên Git).
///
/// Khuyên dùng: Điền trực tiếp vào file `.env` ở thư mục gốc dự án (đã có trong `.gitignore`):
///   SPOTIFY_CLIENT_ID=...
///   SPOTIFY_CLIENT_SECRET=...
///   SPOTIFY_MARKET=VN
///   JAMENDO_CLIENT_ID=...
///   AUDIUS_API_KEY=... (tùy chọn — Audius và Deezer/iTunes chạy sẵn không cần Key)
class MusicProviderKeys {
  const MusicProviderKeys._();

  /// Spotify Client ID (hoặc khai báo SPOTIFY_CLIENT_ID trong .env).
  static const String spotifyClientId = '';

  /// Spotify Client Secret (chỉ nằm ở Backend, không bao giờ gửi về Client).
  static const String spotifyClientSecret = '';

  /// Thị trường nhạc Spotify mặc định ('VN', 'US', 'KR', 'JP', ...).
  static const String spotifyDefaultMarket = 'VN';

  /// (Tùy chọn) Jamendo Client ID (https://developer.jamendo.com).
  static const String jamendoClientId = '';

  static String resolveSpotifyClientId(Map<String, String> env) =>
      _firstNonEmpty(env['SPOTIFY_CLIENT_ID'], spotifyClientId);

  static String resolveSpotifyClientSecret(Map<String, String> env) =>
      _firstNonEmpty(env['SPOTIFY_CLIENT_SECRET'], spotifyClientSecret);

  static String resolveSpotifyMarket(Map<String, String> env) {
    final resolved =
        _firstNonEmpty(env['SPOTIFY_MARKET'], spotifyDefaultMarket)
            .toUpperCase();
    return resolved.length == 2 ? resolved : 'VN';
  }

  static String resolveJamendoClientId(Map<String, String> env) =>
      _firstNonEmpty(env['JAMENDO_CLIENT_ID'], jamendoClientId);

  static String _firstNonEmpty(String? envVal, String codeVal) {
    final e = (envVal ?? '').trim();
    if (e.isNotEmpty) return e;
    return codeVal.trim();
  }
}
