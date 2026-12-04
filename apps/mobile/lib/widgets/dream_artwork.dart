import 'package:material_ui/material_ui.dart';

/// Renders atmospheric gradient cover art with optional network image overlay.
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

  List<Color> _paletteForSeed(String key) {
    final hash = key.codeUnits.fold<int>(0, (acc, c) => acc + c) % 4;
    return switch (hash) {
      0 => const [Color(0xFF1E2B22), Color(0xFF47624F)],
      1 => const [Color(0xFF2B1C3D), Color(0xFF6B3E8C)],
      2 => const [Color(0xFF3A231E), Color(0xFF8C5343)],
      _ => const [Color(0xFF1A2639), Color(0xFF3E5C76)],
    };
  }

  @override
  Widget build(BuildContext context) {
    final colors = _paletteForSeed(seed);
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
            Center(
              child: Icon(
                icon,
                color: Colors.white.withValues(alpha: 0.42),
                size: (width != null && width! < 60) ? 20 : 34,
              ),
            ),
            if (imageUrl.startsWith('http'))
              Image.network(
                imageUrl,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
          ],
        ),
      ),
    );
  }
}
