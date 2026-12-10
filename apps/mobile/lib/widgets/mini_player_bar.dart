import 'package:material_ui/material_ui.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import 'dream_artwork.dart';
import 'full_player_sheet.dart';

class MiniPlayerBar extends StatelessWidget {
  const MiniPlayerBar({super.key, required this.controller});

  final DreamAppController controller;

  void _openFullPlayer(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (_) => FullPlayerSheet(controller: controller),
    );
  }

  @override
  Widget build(BuildContext context) {
    final track = controller.currentTrack;
    if (track == null) return const SizedBox.shrink();

    final durationMs = track.durationMs > 0 ? track.durationMs : 180000;
    var dragDy = 0.0;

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
          color: DreamColors.darkSurface,
          borderRadius: BorderRadius.circular(20),
          elevation: 8,
          clipBehavior: Clip.antiAlias,
          shadowColor: Colors.black.withValues(alpha: 0.3),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => _openFullPlayer(context),
            child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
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
                              color: Colors.white.withValues(alpha: 0.65),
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
                        track.isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        color: track.isLiked ? DreamColors.lime : Colors.white70,
                        size: 20,
                      ),
                    ),
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: controller.isPlaying
                            ? DreamColors.lime
                            : Colors.white.withValues(alpha: 0.14),
                        shape: BoxShape.circle,
                      ),
                      child: IconButton(
                        key: const Key('mini_player_play_btn'),
                        padding: EdgeInsets.zero,
                        onPressed: controller.togglePlayPause,
                        icon: Icon(
                          controller.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                          color: controller.isPlaying ? DreamColors.ink : Colors.white,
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
                    backgroundColor: Colors.white10,
                    valueColor: const AlwaysStoppedAnimation<Color>(DreamColors.lime),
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
