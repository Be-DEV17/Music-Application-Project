import 'package:material_ui/material_ui.dart';
import '../models/dream_models.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import 'dream_artwork.dart';

class FullPlayerSheet extends StatefulWidget {
  const FullPlayerSheet({super.key, required this.controller});

  final DreamAppController controller;

  @override
  State<FullPlayerSheet> createState() => _FullPlayerSheetState();
}

class _FullPlayerSheetState extends State<FullPlayerSheet> {
  bool _showLyricsPanel = false;
  double _dragOffsetY = 0;
  bool _isDraggingSheet = false;

  DreamAppController get controller => widget.controller;

  String _fmtMs(int ms) {
    final totalSec = ms ~/ 1000;
    final min = totalSec ~/ 60;
    final sec = (totalSec % 60).toString().padLeft(2, '0');
    return '$min:$sec';
  }

  int _activeLyricIndex(List<DreamLyricLine> lines, int posMs) {
    if (lines.isEmpty) return -1;
    var active = 0;
    for (var i = 0; i < lines.length; i++) {
      if (posMs >= lines[i].timeMs) {
        active = i;
      } else {
        break;
      }
    }
    return active;
  }

  void _onSheetDragStart(DragStartDetails _) {
    setState(() => _isDraggingSheet = true);
  }

  void _onSheetDragUpdate(DragUpdateDetails details) {
    final dy = details.delta.dy;
    setState(() {
      if (!_showLyricsPanel) {
        final next = _dragOffsetY + (dy < 0 && _dragOffsetY <= 0 ? dy * 0.45 : dy);
        _dragOffsetY = next.clamp(-72.0, 440.0);
      } else {
        final next = _dragOffsetY + dy;
        _dragOffsetY = next.clamp(0.0, 260.0);
      }
    });
  }

  void _onSheetDragEnd(DragEndDetails details) {
    final v = details.primaryVelocity ?? 0;
    if (!_showLyricsPanel) {
      if (_dragOffsetY > 95 || v > 420) {
        Navigator.of(context).pop();
        return;
      }
      if (_dragOffsetY < -36 || v < -260) {
        setState(() {
          _showLyricsPanel = true;
          _dragOffsetY = 0;
          _isDraggingSheet = false;
        });
        return;
      }
    } else {
      if (_dragOffsetY > 65 || v > 320) {
        setState(() {
          _showLyricsPanel = false;
          _dragOffsetY = 0;
          _isDraggingSheet = false;
        });
        return;
      }
    }
    setState(() {
      _dragOffsetY = 0;
      _isDraggingSheet = false;
    });
  }

  void _onSheetDragCancel() {
    setState(() {
      _dragOffsetY = 0;
      _isDraggingSheet = false;
    });
  }

  Future<void> _openEditLyricsDialog() async {
    final existingText = controller.currentLyrics
        .map((l) => '[${_fmtMs(l.timeMs)}] ${l.line}')
        .join('\n');
    final textCtrl = TextEditingController(text: existingText);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Lời bài hát'),
        content: TextField(
          key: const Key('edit_lyrics_dialog_input'),
          controller: textCtrl,
          maxLines: 8,
          decoration: const InputDecoration(
            hintText: 'Dán lời .lrc ([00:12] Dòng 1) hoặc từng dòng thường...',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const Key('save_lyrics_dialog_btn'),
            onPressed: () => Navigator.of(ctx).pop(textCtrl.text.trim()),
            child: const Text('Lưu lời'),
          ),
        ],
      ),
    );
    textCtrl.dispose();
    if (saved != null && saved.isNotEmpty) {
      await controller.updateCurrentTrackLyrics(saved);
    }
  }

  Future<void> _openQueueSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: DreamColors.darkSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => AnimatedBuilder(
        animation: controller,
        builder: (ctx, _) {
          final queue = controller.queue;
          final currentId = controller.currentTrack?.id;
          return SafeArea(
            child: SizedBox(
              height: MediaQuery.of(ctx).size.height * 0.62,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                child: Column(
                  key: const Key('player_queue_sheet'),
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 42,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Colors.white24,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Danh sách phát tiếp theo',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                '${queue.length} bài hát • Kéo thả để sắp xếp',
                                style: const TextStyle(color: Colors.white54, fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'Phát ngẫu nhiên',
                          onPressed: controller.toggleShuffle,
                          icon: Icon(
                            Icons.shuffle_rounded,
                            color: controller.isShuffleEnabled
                                ? DreamColors.lime
                                : Colors.white60,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Expanded(
                      child: queue.isEmpty
                          ? const Center(
                              child: Text(
                                'Hàng đợi đang trống.',
                                style: TextStyle(color: Colors.white54),
                              ),
                            )
                          : ReorderableListView.builder(
                              itemCount: queue.length,
                              // ignore: deprecated_member_use
                              onReorder: controller.reorderQueue,
                              proxyDecorator: (child, _, _) => Material(
                                color: Colors.white10,
                                borderRadius: BorderRadius.circular(14),
                                child: child,
                              ),
                              itemBuilder: (_, idx) {
                                final item = queue[idx];
                                final isCurrent = item.id == currentId;
                                return ListTile(
                                  key: ValueKey('queue_item_${item.id}'),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                                  leading: DreamArtwork(
                                    seed: item.id,
                                    imageUrl: item.coverUrl,
                                    width: 44,
                                    height: 44,
                                    borderRadius: 10,
                                  ),
                                  title: Text(
                                    item.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: isCurrent ? DreamColors.lime : Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                    ),
                                  ),
                                  subtitle: Text(
                                    item.artistName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white60,
                                      fontSize: 12,
                                    ),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      if (!isCurrent)
                                        IconButton(
                                          tooltip: 'Xóa khỏi hàng đợi',
                                          icon: const Icon(
                                            Icons.close_rounded,
                                            color: Colors.white54,
                                            size: 18,
                                          ),
                                          onPressed: () =>
                                              controller.removeFromQueue(item.id),
                                        ),
                                      ReorderableDragStartListener(
                                        index: idx,
                                        child: const Icon(
                                          Icons.drag_handle_rounded,
                                          color: Colors.white38,
                                        ),
                                      ),
                                    ],
                                  ),
                                  onTap: () => controller.playTrack(item),
                                );
                              },
                            ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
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

        return AnimatedContainer(
          duration: _isDraggingSheet ? Duration.zero : const Duration(milliseconds: 200),
          curve: Curves.easeOutCubic,
          transform: Matrix4.translationValues(0, _dragOffsetY, 0),
          child: GestureDetector(
            key: const Key('full_player_drag_surface'),
            behavior: HitTestBehavior.opaque,
            onVerticalDragStart: _onSheetDragStart,
            onVerticalDragUpdate: _onSheetDragUpdate,
            onVerticalDragEnd: _onSheetDragEnd,
            onVerticalDragCancel: _onSheetDragCancel,
            child: Container(
              height: MediaQuery.of(context).size.height * 0.92,
              decoration: const BoxDecoration(
                color: DreamColors.darkSurface,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
              padding: const EdgeInsets.fromLTRB(22, 12, 22, 20),
              child: Column(
                children: [
                  // Interactive drag handle replacing the old down-arrow button
                  Container(
                    key: const Key('player_drag_handle'),
                    padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 28),
                    child: Container(
                      width: 48,
                      height: 5,
                      decoration: BoxDecoration(
                        color: _isDraggingSheet ? DreamColors.lime : Colors.white30,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      IconButton(
                        key: const Key('player_queue_btn'),
                        tooltip: 'Danh sách phát tiếp theo',
                        onPressed: _openQueueSheet,
                        icon: const Icon(
                          Icons.queue_music_rounded,
                          color: Colors.white70,
                          size: 26,
                        ),
                      ),
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            _showLyricsPanel
                                ? 'Lời bài hát • ${track.title}'
                                : (sleepMinutes > 0
                                    ? 'HTTP Stream • ${controller.grantedQuality.toUpperCase()} • ${sleepMinutes}p'
                                    : 'HTTP Stream • ${controller.grantedQuality.toUpperCase()}'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: DreamColors.lime,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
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
                          track.isDownloaded
                              ? Icons.download_done_rounded
                              : Icons.download_rounded,
                          color: track.isDownloaded ? DreamColors.lime : Colors.white70,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 240),
                      child: _showLyricsPanel
                          ? _buildExpandedLyricsView(track)
                          : _buildArtworkPlayerView(track, durationMs),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildArtworkPlayerView(DreamTrack track, int durationMs) {
    final repeatMode = controller.repeatMode;
    final repeatTooltip = switch (repeatMode) {
      DreamRepeatMode.off => 'Lặp lại: Tắt',
      DreamRepeatMode.all => 'Lặp lại: Tất cả',
      DreamRepeatMode.one => 'Lặp lại: 1 bài',
    };

    return Column(
      key: const ValueKey('artwork_player_view'),
      children: [
        Expanded(
          child: DreamArtwork(
            seed: track.id,
            imageUrl: track.coverUrl,
            width: double.infinity,
            borderRadius: 24,
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${track.artistName} • ${track.albumTitle}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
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
        const SizedBox(height: 10),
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
        const SizedBox(height: 10),
        // 5-button Spotify-style playback bar: Shuffle - Previous - Play/Pause - Next - Repeat
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            _PlayerModeButton(
              buttonKey: const Key('player_shuffle_btn'),
              icon: Icons.shuffle_rounded,
              active: controller.isShuffleEnabled,
              tooltip: controller.isShuffleEnabled
                  ? 'Phát ngẫu nhiên: Bật'
                  : 'Phát ngẫu nhiên: Tắt',
              onPressed: controller.toggleShuffle,
            ),
            IconButton(
              key: const Key('player_prev_btn'),
              onPressed: controller.skipPrevious,
              icon: const Icon(Icons.skip_previous_rounded, color: Colors.white, size: 36),
            ),
            Container(
              width: 66,
              height: 66,
              decoration: const BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
              ),
              child: IconButton(
                key: const Key('player_play_pause_btn'),
                onPressed: controller.togglePlayPause,
                icon: Icon(
                  controller.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  color: DreamColors.ink,
                  size: 38,
                ),
              ),
            ),
            IconButton(
              key: const Key('player_next_btn'),
              onPressed: controller.skipNext,
              icon: const Icon(Icons.skip_next_rounded, color: Colors.white, size: 36),
            ),
            _PlayerModeButton(
              buttonKey: const Key('player_repeat_btn'),
              icon: repeatMode == DreamRepeatMode.one
                  ? Icons.repeat_one_rounded
                  : Icons.repeat_rounded,
              active: repeatMode != DreamRepeatMode.off,
              tooltip: repeatTooltip,
              onPressed: controller.cycleRepeatMode,
            ),
          ],
        ),
        const SizedBox(height: 14),
        // Swipe-up / tap Spotify-style Lyrics pill bar
        InkWell(
          key: const Key('lyrics_expand_btn'),
          borderRadius: BorderRadius.circular(18),
          onTap: () => setState(() => _showLyricsPanel = true),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFF23281E),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.white12),
            ),
            child: ValueListenableBuilder<int>(
              valueListenable: controller.positionMsNotifier,
              builder: (context, posMs, _) {
                final lines = controller.currentLyrics;
                final idx = _activeLyricIndex(lines, posMs);
                final preview = idx >= 0
                    ? lines[idx].line
                    : 'Kéo lên để xem lời • Kéo xuống để đóng';
                return Row(
                  children: [
                    const Icon(Icons.lyrics_rounded, color: DreamColors.lime, size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'LỜI BÀI HÁT',
                            style: TextStyle(
                              color: DreamColors.lime,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.8,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            preview,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.keyboard_arrow_up_rounded,
                        color: Colors.white70, size: 22),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildExpandedLyricsView(DreamTrack track) {
    final lines = controller.currentLyrics;
    return Container(
      key: const Key('expanded_lyrics_view'),
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF262D1F), Color(0xFF151713)],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: Colors.white12),
      ),
      child: Column(
        children: [
          Row(
            children: [
              DreamArtwork(
                seed: track.id,
                imageUrl: track.coverUrl,
                width: 44,
                height: 44,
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
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 15,
                      ),
                    ),
                    Text(
                      track.artistName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white60, fontSize: 12),
                    ),
                  ],
                ),
              ),
              if (track.isOwner)
                IconButton(
                  key: const Key('edit_lyrics_btn'),
                  tooltip: 'Thêm / sửa lời bài hát',
                  onPressed: _openEditLyricsDialog,
                  icon: const Icon(Icons.edit_note_rounded, color: DreamColors.lime),
                ),
            ],
          ),
          const Divider(color: Colors.white12, height: 22),
          Expanded(
            child: lines.isEmpty
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.music_note_rounded,
                            color: Colors.white30, size: 42),
                        const SizedBox(height: 10),
                        const Text(
                          'Bài hát này chưa có lời đồng bộ.',
                          style: TextStyle(color: Colors.white70, fontSize: 15),
                        ),
                        if (track.isOwner) ...[
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            onPressed: _openEditLyricsDialog,
                            style: FilledButton.styleFrom(
                              backgroundColor: DreamColors.lime,
                              foregroundColor: DreamColors.ink,
                            ),
                            icon: const Icon(Icons.add_rounded),
                            label: const Text(
                              'Thêm lời bài hát ngay',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ],
                    ),
                  )
                : ValueListenableBuilder<int>(
                    valueListenable: controller.positionMsNotifier,
                    builder: (context, posMs, _) {
                      final activeIdx = _activeLyricIndex(lines, posMs);
                      return ListView.separated(
                        itemCount: lines.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 14),
                        itemBuilder: (_, idx) {
                          final line = lines[idx];
                          final isActive = idx == activeIdx;
                          return InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => controller.seekTo(line.timeMs),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 4),
                              child: Text(
                                line.line,
                                style: TextStyle(
                                  fontSize: isActive ? 22 : 17,
                                  height: 1.35,
                                  fontWeight: isActive ? FontWeight.w900 : FontWeight.w600,
                                  color: isActive
                                      ? DreamColors.lime
                                      : Colors.white.withValues(alpha: idx < activeIdx ? 0.38 : 0.65),
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Kéo xuống để quay lại chi tiết bài hát',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: Colors.white38, fontSize: 11.5),
                ),
              ),
              IconButton(
                onPressed: controller.togglePlayPause,
                icon: Icon(
                  controller.isPlaying
                      ? Icons.pause_circle_filled_rounded
                      : Icons.play_circle_filled_rounded,
                  color: DreamColors.lime,
                  size: 40,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PlayerModeButton extends StatelessWidget {
  const _PlayerModeButton({
    required this.buttonKey,
    required this.icon,
    required this.active,
    required this.tooltip,
    required this.onPressed,
  });

  final Key buttonKey;
  final IconData icon;
  final bool active;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 54,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            key: buttonKey,
            tooltip: tooltip,
            padding: EdgeInsets.zero,
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints(minWidth: 38, minHeight: 38),
            onPressed: onPressed,
            icon: Icon(
              icon,
              color: active ? DreamColors.lime : Colors.white70,
              size: 24,
            ),
          ),
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: active ? 4.5 : 0,
            height: active ? 4.5 : 0,
            decoration: const BoxDecoration(
              color: DreamColors.lime,
              shape: BoxShape.circle,
            ),
          ),
        ],
      ),
    );
  }
}
