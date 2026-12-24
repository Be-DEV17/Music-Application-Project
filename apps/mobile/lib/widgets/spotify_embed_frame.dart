import 'package:material_ui/material_ui.dart';
import 'spotify_embed_frame_io.dart'
    if (dart.library.js_interop) 'spotify_embed_frame_web.dart' as impl;

/// Renders an official Spotify Track Embed iframe on Web/Desktop App, or a clean
/// fallback card on native mobile.
Widget buildSpotifyEmbedFrame({
  required String trackId,
  required String embedUrl,
  double height = 152,
}) {
  return impl.buildSpotifyEmbedFrame(
    trackId: trackId,
    embedUrl: embedUrl,
    height: height,
  );
}
