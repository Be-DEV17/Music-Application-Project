import 'package:material_ui/material_ui.dart';
import '../models/dream_models.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_artwork.dart';
import 'dream_smooth_background.dart';

/// Shared card showing the signed-in user's own uploaded tracks with inline
/// Public / Private visibility toggles (and optional room playback action).
class ProfileVisibilityTracksCard extends StatelessWidget {
  const ProfileVisibilityTracksCard({
    super.key,
    required this.controller,
    required this.keyPrefix,
    this.title = 'Bài nhạc trong Profile của tôi',
    this.showRoomPlayAction = false,
    this.onUploadTap,
  });

  final DreamAppController controller;
  final String keyPrefix;
  final String title;
  final bool showRoomPlayAction;
  final VoidCallback? onUploadTap;

  Future<void> _handleVisibilityToggle(
    BuildContext context,
    DreamTrack track,
  ) async {
    try {
      await controller.toggleTrackVisibility(track);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  Future<void> _handleShareInRoom(
    BuildContext context,
    DreamTrack track,
  ) async {
    try {
      if (track.visibility != 'public') {
        await controller.toggleTrackVisibility(track);
      }
      await controller.playTrackInActiveRoom(track);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 148),
          duration: const Duration(seconds: 2),
          content: Text('Đang phát "${track.title}" cùng nhóm.'),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  Future<void> _handleEnqueueInRoom(
    BuildContext context,
    DreamTrack track,
  ) async {
    try {
      if (track.visibility != 'public') {
        await controller.toggleTrackVisibility(track);
      }
      await controller.enqueueTrackInActiveRoom(track);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 148),
          duration: const Duration(seconds: 2),
          content: Text('Đã thêm "${track.title}" vào hàng chờ nhóm.'),
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    final tracks = controller.myUploadedTracks;
    final publicCount = tracks.where((t) => t.visibility == 'public').length;
    final privateCount = tracks.length - publicCount;

    return Container(
      key: Key('${keyPrefix}_profile_tracks_card'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: p.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w800,
                        color: p.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Công khai: $publicCount • Riêng tư: $privateCount',
                      style: TextStyle(fontSize: 12, color: p.muted),
                    ),
                  ],
                ),
              ),
              if (onUploadTap != null)
                TextButton.icon(
                  key: Key('${keyPrefix}_upload_track_btn'),
                  onPressed: onUploadTap,
                  icon: const Icon(Icons.upload_rounded, size: 17),
                  label: const Text('Tải lên'),
                ),
            ],
          ),
          const SizedBox(height: 10),
          if (tracks.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Bạn chưa tải lên bài hát nào. Mỗi tài khoản lưu trữ nhạc riêng biệt.',
                style: TextStyle(fontSize: 12.5, color: p.muted),
              ),
            )
          else
            ...tracks.map((track) {
              final isPublic = track.visibility == 'public';
              final isMobile = MediaQuery.sizeOf(context).width < 980;
              final wpActive =
                  DreamWallpaperScope.maybeOf(context)?.isWallpaperActive ??
                      false;
              final useMobileGlassPill = isMobile && wpActive;
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: p.surfaceSoft,
                    borderRadius: BorderRadius.circular(14),
                    border: isMobile
                        ? Border.all(
                            color: p.border.withValues(alpha: 0.55),
                            width: 0.8,
                          )
                        : null,
                  ),
                  child: Row(
                    children: [
                      DreamArtwork(
                        seed: track.id,
                        imageUrl: track.coverUrl,
                        width: 42,
                        height: 42,
                        borderRadius: 10,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: p.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${track.artistName} • ${isPublic ? 'Public' : 'Private'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: isPublic ? p.accent : p.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (showRoomPlayAction && controller.activeRoom != null) ...[
                        IconButton(
                          key: Key('${keyPrefix}_room_enqueue_${track.id}'),
                          tooltip: isPublic ? 'Thêm vào hàng chờ nhóm' : 'Mở Public & thêm vào hàng chờ',
                          onPressed: () => _handleEnqueueInRoom(context, track),
                          icon: Icon(
                            Icons.playlist_add_rounded,
                            color: p.ink,
                            size: 22,
                          ),
                        ),
                        IconButton(
                          key: Key('${keyPrefix}_room_play_${track.id}'),
                          tooltip: isPublic ? 'Phát trong nhóm' : 'Mở Public & Phát trong nhóm',
                          onPressed: () => _handleShareInRoom(context, track),
                          icon: Icon(
                            Icons.play_circle_filled_rounded,
                            color: p.ink,
                            size: 24,
                          ),
                        ),
                      ],
                      InkWell(
                        key: Key('${keyPrefix}_visibility_toggle_${track.id}'),
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => _handleVisibilityToggle(context, track),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: useMobileGlassPill
                                ? (isPublic
                                    ? Colors.white.withValues(alpha: 0.16)
                                    : Colors.black.withValues(alpha: 0.24))
                                : (isPublic ? p.accent : p.surfaceGlass),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: useMobileGlassPill
                                  ? (isPublic
                                      ? Colors.white.withValues(alpha: 0.34)
                                      : Colors.white.withValues(alpha: 0.16))
                                  : (isPublic ? p.accent : p.border),
                              width: useMobileGlassPill ? 0.9 : 1.0,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                isPublic ? Icons.public_rounded : Icons.lock_outline_rounded,
                                size: 14,
                                color: useMobileGlassPill
                                    ? (isPublic ? Colors.white : Colors.white70)
                                    : (isPublic ? p.accentInk : p.ink),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                isPublic ? 'Public' : 'Private',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: useMobileGlassPill
                                      ? (isPublic ? Colors.white : Colors.white70)
                                      : (isPublic ? p.accentInk : p.ink),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }
}
