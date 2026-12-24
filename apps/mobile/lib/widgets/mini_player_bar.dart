import 'package:material_ui/material_ui.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import 'dream_artwork.dart';
import 'dream_smooth_background.dart';
import 'full_player_sheet.dart';

class MiniPlayerBar extends StatelessWidget {
  const MiniPlayerBar({super.key, required this.controller});

  final DreamAppController controller;

  void _openFullPlayer(BuildContext context) {
    showDreamFullPlayerSheet(context, controller);
  }

  @override
  Widget build(BuildContext context) {
    final track = controller.currentTrack;
    if (track == null) return const SizedBox.shrink();

    final isMobile = MediaQuery.sizeOf(context).width < 980;
    final wp = DreamWallpaperScope.maybeOf(context);
    final wpActive = wp != null && wp.isWallpaperActive;
    final durationMs = track.durationMs > 0 ? track.durationMs : 180000;
    var dragDy = 0.0;

    // Refined glass border & controls strictly for Mobile (< 980px); Desktop unchanged.
    if (isMobile) {
      final bgColor = wpActive
          ? const Color(0xFF0E1018).withValues(
              alpha: (wp.glassOpacity + 0.38).clamp(0.54, 0.82),
            )
          : DreamArtwork.ambientColorsForSeed(track.id)
              .first
              .withValues(alpha: 0.92);
      final borderColor = wpActive
          ? Colors.white.withValues(alpha: 0.22)
          : DreamColors.violetLight.withValues(alpha: 0.30);

      return Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
        child: GestureDetector(
          key: const Key('mini_player_drag_zone'),
          behavior: HitTestBehavior.opaque,
          onVerticalDragStart: (_) => dragDy = 0.0,
          onVerticalDragUpdate: (details) {
            dragDy += details.delta.dy;
          },
          onVerticalDragEnd: (details) {
            final v = details.primaryVelocity ?? 0;
            if (dragDy < -24 || v < -200) {
              _openFullPlayer(context);
            }
            dragDy = 0.0;
          },
          child: Material(
            color: bgColor,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
              side: BorderSide(color: borderColor, width: 0.9),
            ),
            elevation: 8,
            clipBehavior: Clip.antiAlias,
            shadowColor: Colors.black.withValues(alpha: 0.38),
            child: InkWell(
              borderRadius: BorderRadius.circular(24),
              onTap: () => _openFullPlayer(context),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                    child: Row(
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(13),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.22),
                              width: 0.8,
                            ),
                          ),
                          child: DreamArtwork(
                            seed: track.id,
                            imageUrl: track.coverUrl,
                            width: 42,
                            height: 42,
                            borderRadius: 12,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${track.artistName} • ${controller.isPlaying ? "Đang phát" : "Tạm dừng"}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.72),
                                  fontSize: 11.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: track.isLiked
                                  ? DreamColors.orchid.withValues(alpha: 0.55)
                                  : Colors.white.withValues(alpha: 0.16),
                              width: 0.85,
                            ),
                          ),
                          child: IconButton(
                            key: const Key('mini_player_like_btn'),
                            padding: EdgeInsets.zero,
                            onPressed: controller.toggleLikeCurrentTrack,
                            icon: Icon(
                              track.isLiked
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              color: track.isLiked
                                  ? DreamColors.orchid
                                  : Colors.white70,
                              size: 17,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            gradient: controller.isPlaying
                                ? DreamColors.violetAccentGradient
                                : null,
                            color: controller.isPlaying
                                ? null
                                : Colors.white.withValues(alpha: 0.14),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: controller.isPlaying
                                  ? Colors.white.withValues(alpha: 0.35)
                                  : Colors.white.withValues(alpha: 0.22),
                              width: 0.9,
                            ),
                          ),
                          child: IconButton(
                            key: const Key('mini_player_play_btn'),
                            padding: EdgeInsets.zero,
                            onPressed: controller.togglePlayPause,
                            icon: Icon(
                              controller.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 21,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.08),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.16),
                              width: 0.85,
                            ),
                          ),
                          child: IconButton(
                            key: const Key('mini_player_next_btn'),
                            padding: EdgeInsets.zero,
                            tooltip: 'Bài tiếp theo',
                            onPressed: controller.skipNext,
                            icon: const Icon(
                              Icons.skip_next_rounded,
                              color: Colors.white,
                              size: 19,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 3),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(99),
                      child: ValueListenableBuilder<int>(
                        valueListenable: controller.positionMsNotifier,
                        builder: (context, posMs, _) {
                          final progress =
                              (posMs / durationMs).clamp(0.0, 1.0);
                          return LinearProgressIndicator(
                            value: progress,
                            minHeight: 2.4,
                            backgroundColor:
                                Colors.white.withValues(alpha: 0.14),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              DreamColors.orchid,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: GestureDetector(
        key: const Key('mini_player_drag_zone'),
        behavior: HitTestBehavior.opaque,
        onVerticalDragStart: (_) => dragDy = 0.0,
        onVerticalDragUpdate: (details) {
          dragDy += details.delta.dy;
        },
        onVerticalDragEnd: (details) {
          final v = details.primaryVelocity ?? 0;
          if (dragDy < -24 || v < -200) {
            _openFullPlayer(context);
          }
          dragDy = 0.0;
        },
        child: Material(
          color: DreamArtwork.ambientColorsForSeed(track.id)
              .first
              .withValues(alpha: 0.94),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(22),
            side: BorderSide(
              color: DreamColors.violetLight.withValues(alpha: 0.3),
            ),
          ),
          elevation: 10,
          clipBehavior: Clip.antiAlias,
          shadowColor: DreamColors.violetDeep.withValues(alpha: 0.35),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: () => _openFullPlayer(context),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  child: Row(
                    children: [
                      DreamArtwork(
                        seed: track.id,
                        imageUrl: track.coverUrl,
                        width: 42,
                        height: 42,
                        borderRadius: 12,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${track.artistName} • ${controller.isPlaying ? "Đang phát" : "Tạm dừng"}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.72),
                                fontSize: 11.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: const Key('mini_player_like_btn'),
                        onPressed: controller.toggleLikeCurrentTrack,
                        icon: Icon(
                          track.isLiked
                              ? Icons.favorite_rounded
                              : Icons.favorite_border_rounded,
                          color: track.isLiked
                              ? DreamColors.orchid
                              : Colors.white70,
                          size: 20,
                        ),
                      ),
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          color: controller.isPlaying
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.16),
                          shape: BoxShape.circle,
                        ),
                        child: IconButton(
                          key: const Key('mini_player_play_btn'),
                          padding: EdgeInsets.zero,
                          onPressed: controller.togglePlayPause,
                          icon: Icon(
                            controller.isPlaying
                                ? Icons.pause_rounded
                                : Icons.play_arrow_rounded,
                            color: controller.isPlaying
                                ? DreamColors.violetDeep
                                : Colors.white,
                            size: 21,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                ValueListenableBuilder<int>(
                  valueListenable: controller.positionMsNotifier,
                  builder: (context, posMs, _) {
                    final progress = (posMs / durationMs).clamp(0.0, 1.0);
                    return LinearProgressIndicator(
                      value: progress,
                      minHeight: 2.5,
                      backgroundColor: Colors.white12,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        DreamColors.orchid,
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
