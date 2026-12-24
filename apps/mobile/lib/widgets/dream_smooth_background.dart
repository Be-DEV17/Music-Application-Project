import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import '../theme/dream_theme.dart';
import 'dream_live_video_bg.dart';

/// Immutable snapshot of the active Personalization wallpaper settings.
@immutable
class DreamWallpaperConfig {
  const DreamWallpaperConfig({
    this.wallpaperId = 'none',
    this.imageBytes,
    this.imageUrl,
    this.videoUrl,
    this.videoAsset,
    this.videoBytes,
    this.staticPosterAsset,
    this.isLiveMotion = true,
    this.fitMode = 'cover',
    this.dimOpacity = 0.14,
    this.blurSigma = 0.0,
    this.glassOpacity = 0.42,
    this.tone = 'obsidian',
  });

  final String wallpaperId;
  final Uint8List? imageBytes;
  final String? imageUrl;
  final String? videoUrl;
  final String? videoAsset;
  final Uint8List? videoBytes;
  final String? staticPosterAsset;
  final bool isLiveMotion;
  final String fitMode; // 'cover' | 'contain' | 'fill'
  final double dimOpacity;
  final double blurSigma;
  final double glassOpacity;
  final String tone;

  bool get hasCustomImage =>
      (imageBytes != null && imageBytes!.isNotEmpty) ||
      (imageUrl != null && imageUrl!.isNotEmpty);
  bool get hasVideo =>
      (videoUrl != null && videoUrl!.isNotEmpty) ||
      (videoAsset != null && videoAsset!.isNotEmpty) ||
      (videoBytes != null && videoBytes!.isNotEmpty);
  bool get isWallpaperActive =>
      wallpaperId == 'obsidian' || hasCustomImage || hasVideo;

  @override
  bool operator ==(Object other) {
    return other is DreamWallpaperConfig &&
        other.wallpaperId == wallpaperId &&
        identical(other.imageBytes, imageBytes) &&
        other.imageUrl == imageUrl &&
        other.videoUrl == videoUrl &&
        other.videoAsset == videoAsset &&
        identical(other.videoBytes, videoBytes) &&
        other.staticPosterAsset == staticPosterAsset &&
        other.isLiveMotion == isLiveMotion &&
        other.fitMode == fitMode &&
        other.dimOpacity == dimOpacity &&
        other.blurSigma == blurSigma &&
        other.glassOpacity == glassOpacity &&
        other.tone == tone;
  }

  @override
  int get hashCode => Object.hash(
        wallpaperId,
        imageBytes?.length,
        imageUrl,
        videoUrl,
        videoAsset,
        videoBytes?.length,
        staticPosterAsset,
        isLiveMotion,
        fitMode,
        dimOpacity,
        blurSigma,
        glassOpacity,
        tone,
      );
}

/// Provides live [DreamWallpaperConfig] to every [DreamSmoothBackground] in the widget tree.
class DreamWallpaperScope extends InheritedWidget {
  const DreamWallpaperScope({
    super.key,
    required this.config,
    required super.child,
  });

  final DreamWallpaperConfig config;

  static DreamWallpaperConfig? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<DreamWallpaperScope>()?.config;
  }

  @override
  bool updateShouldNotify(covariant DreamWallpaperScope oldWidget) {
    return oldWidget.config != config;
  }
}

/// Renders either the user's vivid full-bleed custom wallpaper / live looping video
/// (ATK Obsidian Glass style with Fill/Fit + Static/Live toggle) or the default silky
/// Violet-White / Midnight Amethyst smooth ambient mesh background.
class DreamSmoothBackground extends StatefulWidget {
  const DreamSmoothBackground({
    super.key,
    required this.child,
    this.animate = true,
    this.ignoreCustomWallpaper = false,
  });

  final Widget child;
  final bool animate;
  final bool ignoreCustomWallpaper;

  @override
  State<DreamSmoothBackground> createState() => _DreamSmoothBackgroundState();
}

class _DreamSmoothBackgroundState extends State<DreamSmoothBackground>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    if (widget.animate && !_isWidgetTest) {
      _controller = AnimationController(
        vsync: this,
        duration: const Duration(seconds: 14),
      )..repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  Widget _buildWallpaperLayer(DreamWallpaperConfig wp) {
    final dim = wp.dimOpacity.clamp(0.0, 0.75);
    final blur = wp.blurSigma.clamp(0.0, 16.0);

    Widget bgLayer;
    if (wp.hasVideo) {
      bgLayer = DreamLiveVideoBackground(
        key: ValueKey('wallpaper_video_${wp.wallpaperId}'),
        videoUrl: wp.videoUrl,
        videoAsset: wp.videoAsset,
        videoBytes: wp.videoBytes,
        staticPosterAsset: wp.staticPosterAsset,
        isLiveMotion: wp.isLiveMotion,
        fitMode: wp.fitMode,
        blurSigma: blur,
      );
    } else if (wp.hasCustomImage) {
      final boxFit = switch (wp.fitMode) {
        'contain' => BoxFit.contain,
        'fill' => BoxFit.fill,
        _ => BoxFit.cover,
      };
      final Widget imgWidget;
      if (wp.imageBytes != null && wp.imageBytes!.isNotEmpty) {
        imgWidget = Image.memory(
          wp.imageBytes!,
          key: ValueKey('wallpaper_img_${wp.wallpaperId}'),
          fit: boxFit,
          alignment: const Alignment(0, -0.2),
          gaplessPlayback: true,
          filterQuality: FilterQuality.medium,
          errorBuilder: (_, _, _) => _buildObsidianGradient(),
        );
      } else {
        imgWidget = CachedNetworkImage(
          key: ValueKey('wallpaper_net_${wp.wallpaperId}'),
          imageUrl: wp.imageUrl!,
          fit: boxFit,
          alignment: const Alignment(0, -0.2),
          fadeInDuration: const Duration(milliseconds: 180),
          placeholder: (_, _) => _buildObsidianGradient(),
          errorWidget: (_, _, _) => _buildObsidianGradient(),
        );
      }
      bgLayer = ColoredBox(
        color: const Color(0xFF0A0C12),
        child: imgWidget,
      );
      if (blur > 0.1) {
        bgLayer = ImageFiltered(
          imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
          child: Transform.scale(scale: 1.04, child: bgLayer),
        );
      }
    } else {
      bgLayer = _buildObsidianGradient();
    }

    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          bgLayer,
          // Subtle top/bottom vignette scrim so artwork stays vivid while UI stays crystal clear
          IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.45, 1.0],
                  colors: [
                    Color.fromRGBO(10, 12, 18, (dim + 0.14).clamp(0.0, 0.88)),
                    Color.fromRGBO(10, 12, 18, (dim * 0.78).clamp(0.0, 0.80)),
                    Color.fromRGBO(10, 12, 18, (dim + 0.24).clamp(0.0, 0.92)),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildObsidianGradient() {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(-0.55, -0.65),
          radius: 1.35,
          colors: [
            Color(0xFF283044),
            Color(0xFF131620),
            Color(0xFF0A0C12),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wp = widget.ignoreCustomWallpaper
        ? null
        : DreamWallpaperScope.maybeOf(context);
    if (wp != null && wp.isWallpaperActive) {
      return Stack(
        fit: StackFit.expand,
        children: [
          _buildWallpaperLayer(wp),
          widget.child,
        ],
      );
    }

    final p = context.dream;
    final disableMotion = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    final anim = (!disableMotion && _controller != null)
        ? _controller!
        : const AlwaysStoppedAnimation<double>(0.35);

    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(
          child: AnimatedBuilder(
            animation: anim,
            builder: (context, _) {
              final t = anim.value;
              final dx1 = math.sin(t * math.pi) * 0.14;
              final dy1 = math.cos(t * math.pi) * 0.10;
              final dx2 = math.cos(t * math.pi) * 0.12;
              final dy2 = math.sin(t * math.pi) * 0.12;

              return DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: p.isDark
                        ? const [Color(0xFF0D0A18), Color(0xFF16102B)]
                        : const [Color(0xFFFAF8FF), Color(0xFFF3EEFF)],
                  ),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(-0.82 + dx1, -0.82 + dy1),
                          radius: 0.95,
                          colors: [
                            p.isDark
                                ? const Color(0x5A6D28D9)
                                : const Color(0x70C4B5FD),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(0.88 - dx2, -0.58 + dy2),
                          radius: 0.85,
                          colors: [
                            p.isDark
                                ? const Color(0x3DA855F7)
                                : const Color(0x66F5D0FE),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(-0.45 + dx2, 0.90 - dy1),
                          radius: 0.95,
                          colors: [
                            p.isDark
                                ? const Color(0x4D4C1D95)
                                : const Color(0x75DDD6FE),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: RadialGradient(
                          center: Alignment(0.76 - dx1, 0.82 - dy2),
                          radius: 0.80,
                          colors: [
                            p.isDark
                                ? const Color(0x42312E81)
                                : const Color(0x66E0E7FF),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
        widget.child,
      ],
    );
  }
}

/// Reusable frosted glass card harmonized with both Violet Silk & ATK Obsidian Wallpaper modes.
class DreamGlassCard extends StatelessWidget {
  const DreamGlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.borderRadius = 22,
    this.color,
    this.borderColor,
    this.showShadow = true,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final Color? color;
  final Color? borderColor;
  final bool showShadow;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? p.surfaceGlass,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: borderColor ?? p.border,
          width: 1,
        ),
        boxShadow: showShadow
            ? [
                BoxShadow(
                  color: p.glowShadow,
                  blurRadius: 12,
                  offset: const Offset(0, 6),
                ),
              ]
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: child,
      ),
    );
  }
}
