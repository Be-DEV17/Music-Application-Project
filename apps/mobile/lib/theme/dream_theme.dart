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

/// Adaptive light/dark color tokens for Dream Music screens.
@immutable
class DreamPalette extends ThemeExtension<DreamPalette> {
  const DreamPalette({
    required this.isDark,
    required this.background,
    required this.surface,
    required this.surfaceSoft,
    required this.ink,
    required this.muted,
    required this.border,
    required this.accent,
    required this.accentInk,
    required this.heroCard,
    required this.chipSelectedBg,
    required this.chipSelectedFg,
    required this.dangerBg,
    required this.navBarBg,
  });

  final bool isDark;
  final Color background;
  final Color surface;
  final Color surfaceSoft;
  final Color ink;
  final Color muted;
  final Color border;
  final Color accent;
  final Color accentInk;
  final Color heroCard;
  final Color chipSelectedBg;
  final Color chipSelectedFg;
  final Color dangerBg;
  final Color navBarBg;

  static const DreamPalette light = DreamPalette(
    isDark: false,
    background: DreamColors.background,
    surface: DreamColors.surface,
    surfaceSoft: DreamColors.surfaceSoft,
    ink: DreamColors.ink,
    muted: DreamColors.muted,
    border: DreamColors.border,
    accent: DreamColors.lime,
    accentInk: DreamColors.ink,
    heroCard: DreamColors.darkCard,
    chipSelectedBg: DreamColors.ink,
    chipSelectedFg: Colors.white,
    dangerBg: Color(0xFFFDECEC),
    navBarBg: DreamColors.surface,
  );

  static const DreamPalette dark = DreamPalette(
    isDark: true,
    background: Color(0xFF0E100D),
    surface: Color(0xFF171A15),
    surfaceSoft: Color(0xFF22261F),
    ink: Color(0xFFF3F5EE),
    muted: Color(0xFF9EA497),
    border: Color(0xFF2A2F26),
    accent: DreamColors.lime,
    accentInk: DreamColors.ink,
    heroCard: Color(0xFF1A1E17),
    chipSelectedBg: DreamColors.lime,
    chipSelectedFg: DreamColors.ink,
    dangerBg: Color(0xFF3A1D1D),
    navBarBg: Color(0xFF141712),
  );

  @override
  DreamPalette copyWith({
    bool? isDark,
    Color? background,
    Color? surface,
    Color? surfaceSoft,
    Color? ink,
    Color? muted,
    Color? border,
    Color? accent,
    Color? accentInk,
    Color? heroCard,
    Color? chipSelectedBg,
    Color? chipSelectedFg,
    Color? dangerBg,
    Color? navBarBg,
  }) {
    return DreamPalette(
      isDark: isDark ?? this.isDark,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceSoft: surfaceSoft ?? this.surfaceSoft,
      ink: ink ?? this.ink,
      muted: muted ?? this.muted,
      border: border ?? this.border,
      accent: accent ?? this.accent,
      accentInk: accentInk ?? this.accentInk,
      heroCard: heroCard ?? this.heroCard,
      chipSelectedBg: chipSelectedBg ?? this.chipSelectedBg,
      chipSelectedFg: chipSelectedFg ?? this.chipSelectedFg,
      dangerBg: dangerBg ?? this.dangerBg,
      navBarBg: navBarBg ?? this.navBarBg,
    );
  }

  @override
  DreamPalette lerp(ThemeExtension<DreamPalette>? other, double t) {
    if (other is! DreamPalette) return this;
    return DreamPalette(
      isDark: t < 0.5 ? isDark : other.isDark,
      background: Color.lerp(background, other.background, t) ?? background,
      surface: Color.lerp(surface, other.surface, t) ?? surface,
      surfaceSoft: Color.lerp(surfaceSoft, other.surfaceSoft, t) ?? surfaceSoft,
      ink: Color.lerp(ink, other.ink, t) ?? ink,
      muted: Color.lerp(muted, other.muted, t) ?? muted,
      border: Color.lerp(border, other.border, t) ?? border,
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      accentInk: Color.lerp(accentInk, other.accentInk, t) ?? accentInk,
      heroCard: Color.lerp(heroCard, other.heroCard, t) ?? heroCard,
      chipSelectedBg: Color.lerp(chipSelectedBg, other.chipSelectedBg, t) ?? chipSelectedBg,
      chipSelectedFg: Color.lerp(chipSelectedFg, other.chipSelectedFg, t) ?? chipSelectedFg,
      dangerBg: Color.lerp(dangerBg, other.dangerBg, t) ?? dangerBg,
      navBarBg: Color.lerp(navBarBg, other.navBarBg, t) ?? navBarBg,
    );
  }
}

extension DreamThemeContext on BuildContext {
  DreamPalette get dream =>
      Theme.of(this).extension<DreamPalette>() ?? DreamPalette.light;
}

ThemeData buildDreamTheme({bool isDark = false}) {
  final p = isDark ? DreamPalette.dark : DreamPalette.light;
  final base = isDark ? ThemeData.dark(useMaterial3: true) : ThemeData.light(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: p.background,
    extensions: [p],
    colorScheme: isDark
        ? ColorScheme.dark(
            primary: DreamColors.lime,
            secondary: DreamColors.lime,
            surface: p.surface,
            onPrimary: DreamColors.ink,
            onSecondary: DreamColors.ink,
            onSurface: p.ink,
          )
        : const ColorScheme.light(
            primary: DreamColors.ink,
            secondary: DreamColors.lime,
            surface: DreamColors.surface,
            onPrimary: Colors.white,
            onSecondary: DreamColors.ink,
            onSurface: DreamColors.ink,
          ),
    appBarTheme: AppBarTheme(
      backgroundColor: p.background,
      foregroundColor: p.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    cardColor: p.surface,
    dividerColor: p.border,
    textTheme: TextTheme(
      headlineLarge: TextStyle(
        fontSize: 30,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.8,
        color: p.ink,
      ),
      titleLarge: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        color: p.ink,
      ),
      titleMedium: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: p.ink,
      ),
      bodyMedium: TextStyle(
        fontSize: 14,
        color: p.ink,
      ),
      bodySmall: TextStyle(
        fontSize: 12,
        color: p.muted,
      ),
    ),
  );
}
