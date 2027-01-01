import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui';
import 'dart:ui_web' as ui_web;
import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

/// Web hardware-accelerated looping <video> background with instant Static/Live toggle,
/// Fill (`object-fit: cover`) / Fit (`contain`) / Stretch (`fill`), and GPU blur support.
///
/// Keeps the [HtmlElementView] mounted inside a [Stack] so toggling Static -> Live never
/// detaches the `<video>` DOM node (preventing browser autoplay pause/freeze).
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
  static int _viewCounter = 0;
  late final String _viewType;
  web.HTMLVideoElement? _videoEl;
  String? _blobUrl;
  Timer? _resumeWatchdog;

  @override
  void initState() {
    super.initState();
    _viewType = 'dream-live-video-bg-${_viewCounter++}';
    _initVideoElement();
  }

  void _initVideoElement() {
    final el = web.document.createElement('video') as web.HTMLVideoElement;
    el.autoplay = true;
    el.loop = true;
    el.muted = true;
    el.defaultMuted = true;
    el.playsInline = true;
    el.setAttribute('autoplay', 'true');
    el.setAttribute('loop', 'true');
    el.setAttribute('playsinline', 'true');
    el.setAttribute('muted', 'true');
    el.preload = 'auto';
    el.style.width = '100%';
    el.style.height = '100%';
    el.style.pointerEvents = 'none';
    el.style.display = 'block';
    el.style.backgroundColor = '#0A0C12';

    // Ensure playback starts automatically once the browser attaches & buffers the video
    final onReady = ((web.Event _) {
      if (mounted && widget.isLiveMotion) {
        _ensurePlaying();
      }
    }).toJS;
    el.addEventListener('loadeddata', onReady);
    el.addEventListener('canplay', onReady);

    _videoEl = el;
    _syncSource();
    _syncVisualStyle();
    _syncPlayback();

    ui_web.platformViewRegistry.registerViewFactory(
      _viewType,
      (int viewId) {
        if (mounted && widget.isLiveMotion) {
          Future<void>.microtask(_ensurePlaying);
        }
        return el;
      },
    );
  }

  void _revokeBlobUrl() {
    if (_blobUrl != null) {
      web.URL.revokeObjectURL(_blobUrl!);
      _blobUrl = null;
    }
  }

  void _syncSource() {
    final el = _videoEl;
    if (el == null) return;
    _revokeBlobUrl();

    if (widget.videoBytes != null && widget.videoBytes!.isNotEmpty) {
      final blob = web.Blob(
        <JSAny>[widget.videoBytes!.toJS].toJS,
        web.BlobPropertyBag(type: 'video/mp4'),
      );
      _blobUrl = web.URL.createObjectURL(blob);
      el.src = _blobUrl!;
    } else if (widget.videoUrl != null && widget.videoUrl!.isNotEmpty) {
      el.src = widget.videoUrl!;
    }

    if (widget.staticPosterAsset != null &&
        widget.staticPosterAsset!.endsWith('tipsy_goddess_static.jpg')) {
      el.poster = 'backgrounds/tipsy_goddess_static.jpg';
    }
    el.load();
  }

  void _syncVisualStyle() {
    final el = _videoEl;
    if (el == null) return;
    el.style.objectFit = switch (widget.fitMode) {
      'contain' => 'contain',
      'fill' => 'fill',
      _ => 'cover',
    };
    el.style.objectPosition = 'center center';
    if (widget.blurSigma > 0.1) {
      el.style.filter = 'blur(${widget.blurSigma.toStringAsFixed(1)}px)';
      el.style.transform = 'scale(1.05)';
    } else {
      el.style.filter = 'none';
      el.style.transform = 'none';
    }
  }

  void _ensurePlaying() {
    final el = _videoEl;
    if (el == null || !mounted || !widget.isLiveMotion) return;
    el.muted = true;
    el.defaultMuted = true;
    el.loop = true;
    if (el.readyState == 0) {
      el.load();
    }
    try {
      final promise = el.play();
      promise.toDart.catchError((_) => null);
    } catch (_) {}
  }

  void _syncPlayback() {
    _resumeWatchdog?.cancel();
    final el = _videoEl;
    if (el == null) return;

    if (widget.isLiveMotion) {
      _ensurePlaying();
      // Retry right after frame commit & briefly after in case browser finished re-layout
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _ensurePlaying();
      });
      _resumeWatchdog = Timer(const Duration(milliseconds: 180), () {
        if (mounted && widget.isLiveMotion && (_videoEl?.paused ?? false)) {
          _ensurePlaying();
        }
      });
    } else {
      try {
        el.pause();
      } catch (_) {}
    }
  }

  @override
  void didUpdateWidget(covariant DreamLiveVideoBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    final sourceChanged = oldWidget.videoUrl != widget.videoUrl ||
        !identical(oldWidget.videoBytes, widget.videoBytes);
    if (sourceChanged) {
      _syncSource();
    }
    if (oldWidget.fitMode != widget.fitMode ||
        oldWidget.blurSigma != widget.blurSigma) {
      _syncVisualStyle();
    }
    if (oldWidget.isLiveMotion != widget.isLiveMotion || sourceChanged) {
      _syncPlayback();
    }
  }

  @override
  void dispose() {
    _resumeWatchdog?.cancel();
    try {
      _videoEl?.pause();
    } catch (_) {}
    _revokeBlobUrl();
    super.dispose();
  }

  Widget _buildStaticPosterOverlay() {
    final fit = switch (widget.fitMode) {
      'contain' => BoxFit.contain,
      'fill' => BoxFit.fill,
      _ => BoxFit.cover,
    };
    Widget img = Image.asset(
      widget.staticPosterAsset!,
      fit: fit,
      alignment: Alignment.center,
      gaplessPlayback: true,
    );
    if (widget.blurSigma > 0.1) {
      img = ImageFiltered(
        imageFilter: ImageFilter.blur(
          sigmaX: widget.blurSigma,
          sigmaY: widget.blurSigma,
        ),
        child: Transform.scale(scale: 1.04, child: img),
      );
    }
    return ColoredBox(
      color: const Color(0xFF0A0C12),
      child: SizedBox.expand(child: img),
    );
  }

  @override
  Widget build(BuildContext context) {
    final showStaticPoster = !widget.isLiveMotion &&
        widget.staticPosterAsset != null &&
        widget.staticPosterAsset!.isNotEmpty;

    return ColoredBox(
      color: const Color(0xFF0A0C12),
      child: IgnorePointer(
        ignoring: true,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Keep HtmlElementView permanently mounted at slot 0 with stable key
            // so toggling Ảnh tĩnh <-> Nền động NEVER detaches <video> from the DOM.
            HtmlElementView(
              key: ValueKey('video_pv_$_viewType'),
              viewType: _viewType,
            ),
            if (showStaticPoster) _buildStaticPosterOverlay(),
          ],
        ),
      ),
    );
  }
}
