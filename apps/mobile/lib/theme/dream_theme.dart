import 'package:material_ui/material_ui.dart';

class DreamColors {
  static const Color background = Color(0xFFF7F7F5);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceSoft = Color(0xFFECECE6);
  static const Color darkSurface = Color(0xFF161714);
  static const Color darkCard = Color(0xFF1D1F1B);
  static const Color ink = Color(0xFF141513);
  static const Color muted = Color(0xFF6E706A);
  static const Color border = Color(0xFFE4E4DD);

  static const Color lime = Color(0xFFC4F042);
  static const Color pastelLime = Color(0xFFDDF2A9);
  static const Color pastelLavender = Color(0xFFDCD3F8);
  static const Color pastelPeach = Color(0xFFFAD7C8);
  static const Color pastelBlue = Color(0xFFD3ECFA);

  static Color parseHex(String hex, {Color fallback = pastelLime}) {
    final clean = hex.replaceFirst('#', '').trim();
    if (clean.length == 6) {
      final val = int.tryParse('FF$clean', radix: 16);
      if (val != null) return Color(val);
    }
    return fallback;
  }
}

ThemeData buildDreamTheme() {
  return ThemeData(
    useMaterial3: true,
    scaffoldBackgroundColor: DreamColors.background,
    colorScheme: const ColorScheme.light(
      primary: DreamColors.ink,
      secondary: DreamColors.lime,
      surface: DreamColors.surface,
      onPrimary: Colors.white,
      onSecondary: DreamColors.ink,
      onSurface: DreamColors.ink,
    ),
    textTheme: const TextTheme(
      headlineLarge: TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.8,
        color: DreamColors.ink,
      ),
      titleLarge: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        color: DreamColors.ink,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: DreamColors.ink,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        color: DreamColors.ink,
      ),
      bodySmall: TextStyle(
        fontSize: 12,
        color: DreamColors.muted,
      ),
    ),
  );
}
