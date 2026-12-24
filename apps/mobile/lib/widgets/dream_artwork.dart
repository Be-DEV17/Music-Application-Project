import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';

/// Renders atmospheric gradient cover art with cached network image overlay.
class DreamArtwork extends StatelessWidget {
  const DreamArtwork({
    super.key,
    required this.seed,
    this.imageUrl = '',
    this.borderRadius = 14,
    this.width,
    this.height,
    this.icon = Icons.music_note_rounded,
  });

  final String seed;
  final String imageUrl;
  final double borderRadius;
  final double? width;
  final double? height;
  final IconData icon;

  /// Returns rich adaptive ambient gradient stops for FullPlayerSheet / MiniPlayerBar.
  static List<Color> ambientColorsForSeed(String key) {
    final hash = key.codeUnits.fold<int>(0, (acc, c) => acc * 31 + c).abs() % 6;
    return switch (hash) {
      0 => const [Color(0xFF3B1A7A), Color(0xFF150C2B)],
      1 => const [Color(0xFF4C1D95), Color(0xFF180E33)],
      2 => const [Color(0xFF581C87), Color(0xFF1B0E30)],
      3 => const [Color(0xFF312E81), Color(0xFF130F29)],
      4 => const [Color(0xFF6B21A8), Color(0xFF1C0F36)],
      _ => const [Color(0xFF4338CA), Color(0xFF15102E)],
    };
  }

  List<Color> _paletteForSeed(String key) {
    final hash = key.codeUnits.fold<int>(0, (acc, c) => acc + c) % 4;
    return switch (hash) {
      0 => const [Color(0xFF5B21B6), Color(0xFFA855F7)],
      1 => const [Color(0xFF4338CA), Color(0xFF818CF8)],
      2 => const [Color(0xFF701A75), Color(0xFFD946EF)],
      _ => const [Color(0xFF6D28D9), Color(0xFFC084FC)],
    };
  }

  String _resolvedImageUrl() {
    final raw = imageUrl.trim();
    if (raw.isEmpty) return '';
    if (kIsWeb && Uri.base.scheme == 'https') {
      if (raw.startsWith('/')) {
        return '${Uri.base.origin}$raw';
      }
      if (raw.startsWith('http://')) {
        final parsed = Uri.tryParse(raw);
        if (parsed != null && parsed.host == Uri.base.host) {
          return parsed
              .replace(
                scheme: 'https',
                port: Uri.base.hasPort ? Uri.base.port : 443,
              )
              .toString();
        }
      }
    }
    return raw;
  }

  @override
  Widget build(BuildContext context) {
    final resolvedUrl = _resolvedImageUrl();
    final colors = _paletteForSeed(seed);
    final cacheW = (width != null && width!.isFinite && width! > 0)
        ? (width! * 2).round().clamp(96, 720)
        : 480;
    final cacheH = (height != null && height!.isFinite && height! > 0)
        ? (height! * 2).round().clamp(96, 720)
        : null;
    final fallbackIcon = Center(
      child: Icon(
        icon,
        color: Colors.white.withValues(alpha: 0.45),
        size: (width != null && width! < 60) ? 20 : 34,
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            fallbackIcon,
            if (resolvedUrl.startsWith('http'))
              CachedNetworkImage(
                imageUrl: resolvedUrl,
                fit: BoxFit.cover,
                memCacheWidth: cacheW,
                memCacheHeight: cacheH,
                fadeInDuration: const Duration(milliseconds: 200),
                placeholder: (_, _) => fallbackIcon,
                errorWidget: (_, _, _) => const SizedBox.shrink(),
              ),
          ],
        ),
      ),
    );
  }
}
