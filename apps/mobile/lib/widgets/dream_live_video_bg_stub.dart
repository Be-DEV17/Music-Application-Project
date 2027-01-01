import 'dart:typed_data';
import 'dart:ui';
import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

/// Native Android / iOS / Desktop live video wallpaper using `video_player`.
/// Supports bundled 60fps MP4 asset AND server-synced HTTP/HTTPS MP4 streams,
/// with instant Static/Live motion toggle, Fill/Fit/Stretch framing, and GPU blur.
class DreamLiveVideoBackground extends StatefulWidget {
  const DreamLiveVideoBackground({
    super.key,
    this.videoUrl,
    this.videoAsset,
    this.videoBytes,
    this.staticPosterAsset,
    required this.isLiveMotion,
    required this.fitMode,
    required this.blurSigma,
  });

  final String? videoUrl;
  final String? videoAsset;
  final Uint8List? videoBytes;
  final String? staticPosterAsset;
  final bool isLiveMotion;
  final String fitMode; // 'cover' | 'contain' | 'fill'
  final double blurSigma;

  @override
  State<DreamLiveVideoBackground> createState() =>
      _DreamLiveVideoBackgroundState();
}

class _DreamLiveVideoBackgroundState extends State<DreamLiveVideoBackground> {
  VideoPlayerController? _controller;
  bool _initialized = false;

  bool get _isWidgetTest =>
      WidgetsBinding.instance.runtimeType.toString().contains('Test');

  @override
  void initState() {
    super.initState();
    if (!_isWidgetTest) {
      _setupController();
    }
  }

  Future<void> _setupController() async {
    await _disposeController();
    VideoPlayerController? next;
    if (widget.videoAsset != null && widget.videoAsset!.isNotEmpty) {
      next = VideoPlayerController.asset(
        widget.videoAsset!,
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
    } else if (widget.videoUrl != null &&
        widget.videoUrl!.startsWith('http')) {
      next = VideoPlayerController.networkUrl(
        Uri.parse(widget.videoUrl!),
        videoPlayerOptions: VideoPlayerOptions(mixWithOthers: true),
      );
    }
    if (next == null) return;
    _controller = next;
    try {
      await next.initialize();
      if (!mounted || _controller != next) {
        await next.dispose();
        return;
      }
      await next.setLooping(true);
      await next.setVolume(0.0);
      if (widget.isLiveMotion) {
        await next.play();
      } else {
        await next.pause();
      }
      if (mounted && _controller == next) {
        setState(() => _initialized = true);
      }
    } catch (_) {
      if (mounted && _controller == next) {
        setState(() => _initialized = false);
      }
    }
  }

  Future<void> _disposeController() async {
    final old = _controller;
    _controller = null;
    _initialized = false;
    if (old != null) {
      try {
        await old.dispose();
      } catch (_) {}
    }
  }

  @override
  void didUpdateWidget(covariant DreamLiveVideoBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_isWidgetTest) return;
    final sourceChanged = oldWidget.videoAsset != widget.videoAsset ||
        oldWidget.videoUrl != widget.videoUrl;
    if (sourceChanged) {
      _setupController();
      return;
    }
    if (oldWidget.isLiveMotion != widget.isLiveMotion &&
        _controller != null &&
        _initialized) {
      if (widget.isLiveMotion) {
        _controller!.setVolume(0.0);
        _controller!.setLooping(true);
        _controller!.play();
      } else {
        _controller!.pause();
      }
    }
  }

  @override
  void dispose() {
    _disposeController();
    super.dispose();
  }

  BoxFit _resolveFit() => switch (widget.fitMode) {
        'contain' => BoxFit.contain,
        'fill' => BoxFit.fill,
        _ => BoxFit.cover,
      };

  Widget _buildPoster() {
    if (widget.staticPosterAsset != null &&
        widget.staticPosterAsset!.isNotEmpty) {
      return Image.asset(
        widget.staticPosterAsset!,
        fit: _resolveFit(),
        alignment: Alignment.center,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => _fallbackBackdrop(),
      );
    }
    return _fallbackBackdrop();
  }

  Widget _fallbackBackdrop() {
    return const DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(-0.4, -0.5),
          radius: 1.3,
          colors: [Color(0xFF3E183C), Color(0xFF16111F), Color(0xFF0A0C12)],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    final showVideo = widget.isLiveMotion &&
        ctrl != null &&
        _initialized &&
        ctrl.value.size.width > 0 &&
        ctrl.value.size.height > 0;

    Widget content;
    if (showVideo) {
      content = FittedBox(
        fit: _resolveFit(),
        alignment: Alignment.center,
        child: SizedBox(
          width: ctrl.value.size.width,
          height: ctrl.value.size.height,
          child: VideoPlayer(ctrl),
        ),
      );
    } else {
      content = _buildPoster();
    }

    if (widget.blurSigma > 0.1) {
      content = ImageFiltered(
        imageFilter: ImageFilter.blur(
          sigmaX: widget.blurSigma,
          sigmaY: widget.blurSigma,
        ),
        child: Transform.scale(scale: 1.04, child: content),
      );
    }

    return ColoredBox(
      color: const Color(0xFF0A0C12),
      child: ClipRect(
        child: SizedBox.expand(child: content),
      ),
    );
  }
}
