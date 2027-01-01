import 'package:material_ui/material_ui.dart';

class DreamColors {
  // Violet Silk Light Tokens
  static const Color background = Color(0xFFFAF8FF);
  static const Color backgroundSoft = Color(0xFFF3EEFF);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceSoft = Color(0xFFF1EBFF);
  static const Color surfaceGlassLight = Color(0xD8FFFFFF);
  static const Color ink = Color(0xFF1A1033);
  static const Color muted = Color(0xFF6B6284);
  static const Color border = Color(0xFFE7DFFF);

  // Midnight Amethyst Dark Tokens
  static const Color darkSurface = Color(0xFF17112B);
  static const Color darkCard = Color(0xFF1E1638);
  static const Color surfaceGlassDark = Color(0xC81D1536);

  // Brand Violet & Pastel Harmony Tokens
  static const Color violet = Color(0xFF7C3AED);
  static const Color violetDeep = Color(0xFF5B21B6);
  static const Color violetMid = Color(0xFF9333EA);
  static const Color violetLight = Color(0xFFA78BFA);
  static const Color orchid = Color(0xFFC084FC);
  static const Color accentSoftLight = Color(0xFFEDE9FE);
  static const Color accentSoftDark = Color(0x388B5CF6);

  // Legacy token aliases harmonized to Violet Silk
  static const Color lime = violet;
  static const Color pastelLime = Color(0xFFEDE9FE);
  static const Color pastelLavender = Color(0xFFDDD6FE);
  static const Color pastelPeach = Color(0xFFF5D0FE);
  static const Color pastelBlue = Color(0xFFE0E7FF);

  static const LinearGradient violetHeroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF5B21B6), Color(0xFF7C3AED), Color(0xFFB56BF7)],
  );

  static const LinearGradient violetAccentGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF7C3AED), Color(0xFF9333EA)],
  );

  static Color parseHex(String hex, {Color fallback = pastelLavender}) {
    final clean = hex.replaceFirst('#', '').trim();
    if (clean.length == 6) {
      final val = int.tryParse('FF$clean', radix: 16);
      if (val != null) return Color(val);
    }
    return fallback;
  }
}

/// Adaptive light/dark color tokens for Dream Music "Violet Silk" screens.
@immutable
class DreamPalette extends ThemeExtension<DreamPalette> {
  const DreamPalette({
    required this.isDark,
    required this.background,
    required this.surface,
    required this.surfaceSoft,
    required this.surfaceGlass,
    required this.ink,
    required this.muted,
    required this.border,
    required this.accent,
    required this.accentInk,
    required this.accentSoft,
    required this.accentSoftInk,
    required this.heroCard,
    required this.chipSelectedBg,
    required this.chipSelectedFg,
    required this.dangerBg,
    required this.navBarBg,
    required this.glowShadow,
  });

  final bool isDark;
  final Color background;
  final Color surface;
  final Color surfaceSoft;
  final Color surfaceGlass;
  final Color ink;
  final Color muted;
  final Color border;
  final Color accent;
  final Color accentInk;
  final Color accentSoft;
  final Color accentSoftInk;
  final Color heroCard;
  final Color chipSelectedBg;
  final Color chipSelectedFg;
  final Color dangerBg;
  final Color navBarBg;
  final Color glowShadow;

  static const DreamPalette light = DreamPalette(
    isDark: false,
    background: DreamColors.background,
    surface: DreamColors.surface,
    surfaceSoft: DreamColors.surfaceSoft,
    surfaceGlass: DreamColors.surfaceGlassLight,
    ink: DreamColors.ink,
    muted: DreamColors.muted,
    border: DreamColors.border,
    accent: DreamColors.violet,
    accentInk: Colors.white,
    accentSoft: DreamColors.accentSoftLight,
    accentSoftInk: DreamColors.violetDeep,
    heroCard: DreamColors.violetDeep,
    chipSelectedBg: DreamColors.violet,
    chipSelectedFg: Colors.white,
    dangerBg: Color(0xFFFDECEC),
    navBarBg: Color(0xE8FFFFFF),
    glowShadow: Color(0x1E6D28D9),
  );

  static const DreamPalette dark = DreamPalette(
    isDark: true,
    background: Color(0xFF0D0A18),
    surface: Color(0xFF17112B),
    surfaceSoft: Color(0xFF231A3F),
    surfaceGlass: DreamColors.surfaceGlassDark,
    ink: Color(0xFFF5F2FF),
    muted: Color(0xFFA89EC4),
    border: Color(0xFF322757),
    accent: DreamColors.violetLight,
    accentInk: Color(0xFF140B29),
    accentSoft: DreamColors.accentSoftDark,
    accentSoftInk: Color(0xFFDDD6FE),
    heroCard: Color(0xFF26184C),
    chipSelectedBg: DreamColors.violetLight,
    chipSelectedFg: Color(0xFF140B29),
    dangerBg: Color(0xFF3A1A2B),
    navBarBg: Color(0xE818122E),
    glowShadow: Color(0x55060312),
  );

  static DreamPalette wallpaperObsidian({
    String tone = 'obsidian',
    double glassAlpha = 0.42,
  }) {
    final glass = glassAlpha.clamp(0.10, 0.85);
    final (accent, accentInk, border, accentSoft, accentSoftInk) =
        switch (tone) {
      'warm' => (
          const Color(0xFFF5D59C),
          const Color(0xFF1C140C),
          const Color(0x38FFE8C6),
          const Color(0x33F5D59C),
          const Color(0xFFFDE6BE),
        ),
      'violet' => (
          const Color(0xFFC4B5FD),
          const Color(0xFF140B29),
          const Color(0x36DDD6FE),
          const Color(0x388B5CF6),
          const Color(0xFFEDE9FE),
        ),
      _ => (
          Colors.white,
          const Color(0xFF0D0F14),
          const Color(0x2AFFFFFF),
          const Color(0x22FFFFFF),
          const Color(0xFFF7F8FA),
        ),
    };

    return DreamPalette(
      isDark: true,
      background: const Color(0xFF0D0F14),
      surface: const Color(0xFF12151E).withValues(alpha: (glass + 0.16).clamp(0.24, 0.90)),
      surfaceSoft: const Color(0xFF181C28).withValues(alpha: (glass + 0.06).clamp(0.16, 0.85)),
      surfaceGlass: const Color(0xFF0E1017).withValues(alpha: glass),
      ink: const Color(0xFFF7F8FA),
      muted: const Color(0xB8EBEFF7),
      border: border,
      accent: accent,
      accentInk: accentInk,
      accentSoft: accentSoft,
      accentSoftInk: accentSoftInk,
      heroCard: const Color(0xFF11141C).withValues(alpha: (glass + 0.10).clamp(0.20, 0.84)),
      chipSelectedBg: accent,
      chipSelectedFg: accentInk,
      dangerBg: const Color(0x55EF4444),
      navBarBg: const Color(0xFF0D0F16).withValues(alpha: (glass + 0.18).clamp(0.28, 0.88)),
      glowShadow: const Color(0x70000000),
    );
  }

  @override
  DreamPalette copyWith({
    bool? isDark,
    Color? background,
    Color? surface,
    Color? surfaceSoft,
    Color? surfaceGlass,
    Color? ink,
    Color? muted,
    Color? border,
    Color? accent,
    Color? accentInk,
    Color? accentSoft,
    Color? accentSoftInk,
    Color? heroCard,
    Color? chipSelectedBg,
    Color? chipSelectedFg,
    Color? dangerBg,
    Color? navBarBg,
    Color? glowShadow,
  }) {
    return DreamPalette(
      isDark: isDark ?? this.isDark,
      background: background ?? this.background,
      surface: surface ?? this.surface,
      surfaceSoft: surfaceSoft ?? this.surfaceSoft,
      surfaceGlass: surfaceGlass ?? this.surfaceGlass,
      ink: ink ?? this.ink,
      muted: muted ?? this.muted,
      border: border ?? this.border,
      accent: accent ?? this.accent,
      accentInk: accentInk ?? this.accentInk,
      accentSoft: accentSoft ?? this.accentSoft,
      accentSoftInk: accentSoftInk ?? this.accentSoftInk,
      heroCard: heroCard ?? this.heroCard,
      chipSelectedBg: chipSelectedBg ?? this.chipSelectedBg,
      chipSelectedFg: chipSelectedFg ?? this.chipSelectedFg,
      dangerBg: dangerBg ?? this.dangerBg,
      navBarBg: navBarBg ?? this.navBarBg,
      glowShadow: glowShadow ?? this.glowShadow,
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
      surfaceGlass: Color.lerp(surfaceGlass, other.surfaceGlass, t) ?? surfaceGlass,
      ink: Color.lerp(ink, other.ink, t) ?? ink,
      muted: Color.lerp(muted, other.muted, t) ?? muted,
      border: Color.lerp(border, other.border, t) ?? border,
      accent: Color.lerp(accent, other.accent, t) ?? accent,
      accentInk: Color.lerp(accentInk, other.accentInk, t) ?? accentInk,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t) ?? accentSoft,
      accentSoftInk: Color.lerp(accentSoftInk, other.accentSoftInk, t) ?? accentSoftInk,
      heroCard: Color.lerp(heroCard, other.heroCard, t) ?? heroCard,
      chipSelectedBg: Color.lerp(chipSelectedBg, other.chipSelectedBg, t) ?? chipSelectedBg,
      chipSelectedFg: Color.lerp(chipSelectedFg, other.chipSelectedFg, t) ?? chipSelectedFg,
      dangerBg: Color.lerp(dangerBg, other.dangerBg, t) ?? dangerBg,
      navBarBg: Color.lerp(navBarBg, other.navBarBg, t) ?? navBarBg,
      glowShadow: Color.lerp(glowShadow, other.glowShadow, t) ?? glowShadow,
    );
  }
}

extension DreamThemeContext on BuildContext {
  DreamPalette get dream =>
      Theme.of(this).extension<DreamPalette>() ?? DreamPalette.light;
}

ThemeData buildDreamTheme({
  bool isDark = false,
  bool isWallpaperMode = false,
  String wallpaperTone = 'obsidian',
  double wallpaperGlass = 0.42,
}) {
  final p = isWallpaperMode
      ? DreamPalette.wallpaperObsidian(
          tone: wallpaperTone,
          glassAlpha: wallpaperGlass,
        )
      : (isDark ? DreamPalette.dark : DreamPalette.light);
  final useDarkBase = isWallpaperMode || isDark;
  final base = useDarkBase
      ? ThemeData.dark(useMaterial3: true)
      : ThemeData.light(useMaterial3: true);
  final themedText = base.textTheme.apply(
    fontFamily: 'Lexend',
    bodyColor: p.ink,
    displayColor: p.ink,
  );
  return base.copyWith(
    scaffoldBackgroundColor: p.background,
    extensions: [p],
    colorScheme: useDarkBase
        ? ColorScheme.dark(
            primary: p.accent,
            secondary: p.accent,
            surface: p.surface,
            onPrimary: p.accentInk,
            onSecondary: p.accentInk,
            onSurface: p.ink,
          )
        : const ColorScheme.light(
            primary: DreamColors.violet,
            secondary: DreamColors.violetMid,
            surface: DreamColors.surface,
            onPrimary: Colors.white,
            onSecondary: Colors.white,
            onSurface: DreamColors.ink,
          ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      foregroundColor: p.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: 'Lexend',
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: p.ink,
      ),
    ),
    cardColor: p.surface,
    dividerColor: p.border,
    textTheme: themedText.copyWith(
      headlineLarge: TextStyle(
        fontFamily: 'Lexend',
        fontSize: 30,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.8,
        color: p.ink,
      ),
      titleLarge: TextStyle(
        fontFamily: 'Lexend',
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        color: p.ink,
      ),
      titleMedium: TextStyle(
        fontFamily: 'Lexend',
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: p.ink,
      ),
      bodyMedium: TextStyle(
        fontFamily: 'Lexend',
        fontSize: 14,
        color: p.ink,
      ),
      bodySmall: TextStyle(
        fontFamily: 'Lexend',
        fontSize: 12,
        color: p.muted,
      ),
    ),
  );
}
