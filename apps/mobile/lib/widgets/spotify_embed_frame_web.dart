import 'dart:ui_web' as ui_web;
import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

final Set<String> _registeredSpotifyViews = <String>{};

Widget buildSpotifyEmbedFrame({
  required String trackId,
  required String embedUrl,
  double height = 152,
}) {
  final safeId = trackId.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
  final viewType = 'dream-spotify-embed-$safeId';
  if (!_registeredSpotifyViews.contains(viewType)) {
    _registeredSpotifyViews.add(viewType);
    ui_web.platformViewRegistry.registerViewFactory(viewType, (int _) {
      final iframe = web.document.createElement('iframe') as web.HTMLIFrameElement
        ..src = embedUrl
        ..style.width = '100%'
        ..style.height = '100%'
        ..style.border = '0'
        ..style.borderRadius = '16px'
        ..allow =
            'autoplay; clipboard-write; encrypted-media; fullscreen; picture-in-picture';
      iframe.setAttribute('loading', 'lazy');
      return iframe;
    });
  }

  return ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: HtmlElementView(
        key: ValueKey<String>(viewType),
        viewType: viewType,
      ),
    ),
  );
}
