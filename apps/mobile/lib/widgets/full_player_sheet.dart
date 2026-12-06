import 'package:material_ui/material_ui.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import 'dream_artwork.dart';

class FullPlayerSheet extends StatelessWidget {
  const FullPlayerSheet({super.key, required this.controller});

  final DreamAppController controller;

  String _fmtMs(int ms) {
    final totalSec = ms ~/ 1000;
    final min = totalSec ~/ 60;
    final sec = (totalSec % 60).toString().padLeft(2, '0');
    return '$min:$sec';
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final track = controller.currentTrack;
        if (track == null) return const SizedBox.shrink();
        final durationMs = track.durationMs > 0 ? track.durationMs : 180000;
        final sleepMinutes = controller.user?.sleepTimerMinutes ?? 0;

        return Container(
          height: MediaQuery.of(context).size.height * 0.9,
          decoration: const BoxDecoration(
            color: DreamColors.darkSurface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 24),
          child: Column(
            children: [
              Container(
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white, size: 28),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      sleepMinutes > 0
                          ? 'HTTP Stream • ${controller.grantedQuality.toUpperCase()} • ${sleepMinutes}p'
                          : 'HTTP Stream • ${controller.grantedQuality.toUpperCase()}',
                      style: const TextStyle(
                        color: DreamColors.lime,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () async {
                      if (track.isDownloaded) {
                        await controller.toggleDownloadCurrentTrack();
                      } else {
                        await controller.downloadTrackToDevice(track);
                      }
                    },
                    icon: Icon(
                      track.isDownloaded ? Icons.download_done_rounded : Icons.download_rounded,
                      color: track.isDownloaded ? DreamColors.lime : Colors.white70,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 18),
              Expanded(
                child: DreamArtwork(
                  seed: track.id,
                  imageUrl: track.coverUrl,
                  width: double.infinity,
                  borderRadius: 24,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${track.artistName} • ${track.albumTitle}',
                          style: const TextStyle(color: Colors.white70, fontSize: 14),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: controller.toggleLikeCurrentTrack,
                    icon: Icon(
                      track.isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                      color: track.isLiked ? DreamColors.lime : Colors.white70,
                      size: 28,
                    ),
                  ),
                ],
              ),
              if (controller.currentLyrics.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    controller.currentLyrics.first.line,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: DreamColors.lime,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              ValueListenableBuilder<int>(
                valueListenable: controller.positionMsNotifier,
                builder: (context, posMs, _) {
                  final progress = (posMs / durationMs).clamp(0.0, 1.0);
                  return Column(
                    children: [
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          activeTrackColor: DreamColors.lime,
                          inactiveTrackColor: Colors.white24,
                          thumbColor: DreamColors.lime,
                          trackHeight: 3,
                        ),
                        child: Slider(
                          value: progress,
                          onChanged: (v) => controller.seekTo((v * durationMs).round()),
                        ),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(_fmtMs(posMs),
                              style: const TextStyle(color: Colors.white54, fontSize: 12)),
                          Text(_fmtMs(durationMs),
                              style: const TextStyle(color: Colors.white54, fontSize: 12)),
                        ],
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    onPressed: controller.skipPrevious,
                    icon: const Icon(Icons.skip_previous_rounded, color: Colors.white, size: 36),
                  ),
                  Container(
                    width: 66,
                    height: 66,
                    decoration: const BoxDecoration(
                      color: DreamColors.lime,
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      onPressed: controller.togglePlayPause,
                      icon: Icon(
                        controller.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                        color: DreamColors.ink,
                        size: 36,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: controller.skipNext,
                    icon: const Icon(Icons.skip_next_rounded, color: Colors.white, size: 36),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}
