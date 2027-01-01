import 'package:material_ui/material_ui.dart';
import '../models/dream_models.dart';
import '../services/dream_file_downloader.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import 'dream_artwork.dart';
import 'full_player_sheet.dart';
import 'spotify_embed_frame.dart';

/// Plays a track normally if it has a direct audio stream (uploaded, Jamendo,
/// Audius, Deezer/iTunes, or Spotify with preview_url). By default does NOT
/// auto-open the Full Player so users can keep browsing smoothly; pass
/// `openFullPlayer: true` to open Full Player explicitly.
Future<void> playOrOpenTrack(
  BuildContext context,
  DreamAppController controller,
  DreamTrack track, {
  List<DreamTrack>? newQueue,
  bool openFullPlayer = false,
}) async {
  if (track.isSpotifyTrack && track.externalStreamUrl.trim().isEmpty) {
    if (controller.isPlaying) {
      await controller.togglePlayPause();
    }
    if (!context.mounted) return;
    await showSpotifyPlayerSheet(context, track);
    return;
  }
  final isSameTrack = controller.currentTrack?.id == track.id;
  if (isSameTrack && !openFullPlayer) {
    await controller.togglePlayPause();
    return;
  }
  if (!isSameTrack) {
    await controller.playTrack(track, newQueue: newQueue);
  }
  if (openFullPlayer && context.mounted) {
    await showDreamFullPlayerSheet(context, controller);
  }
}

Future<void> showSpotifyPlayerSheet(
  BuildContext context,
  DreamTrack track,
) async {
  final p = context.dream;
  final spId = track.spotifyTrackId;
  final embedUrl = track.spotifyEmbedUrl;
  final webUrl = track.spotifyWebUrl;

  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: p.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: p.border,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                DreamArtwork(
                  seed: track.id,
                  imageUrl: track.coverUrl,
                  width: 52,
                  height: 52,
                  borderRadius: 12,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: p.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${track.artistName} • Spotify',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: p.muted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  icon: Icon(Icons.close_rounded, color: p.muted),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (spId.isNotEmpty && embedUrl.isNotEmpty)
              buildSpotifyEmbedFrame(
                trackId: spId,
                embedUrl: embedUrl,
                height: 152,
              ),
            const SizedBox(height: 14),
            Row(
              children: [
                if (webUrl.isNotEmpty)
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('open_in_spotify_btn'),
                      onPressed: () => openExternalDownloadUrl(webUrl),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF1DB954),
                        foregroundColor: Colors.black,
                        shape: const StadiumBorder(),
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                      label: const Text(
                        'Mở trên Spotify',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
