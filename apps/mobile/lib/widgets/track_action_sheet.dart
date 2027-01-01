import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/dream_models.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import 'dream_artwork.dart';

Future<void> showTrackActionSheet(
  BuildContext context,
  DreamAppController controller,
  DreamTrack track,
) async {
  final p = context.dream;
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: p.surface,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        key: Key('track_action_sheet_${track.id}'),
        padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: p.border,
                borderRadius: BorderRadius.circular(2),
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
                        '${track.artistName} • ${track.genreSlug}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: p.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Divider(height: 1, color: p.border),
            _ActionRow(
              key: const Key('action_play_next'),
              icon: Icons.playlist_play_rounded,
              label: 'Phát tiếp theo',
              onTap: () {
                Navigator.of(ctx).pop();
                controller.playNextInQueue(track);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Sẽ phát tiếp theo: ${track.title}')),
                );
              },
            ),
            _ActionRow(
              key: const Key('action_enqueue'),
              icon: Icons.queue_music_rounded,
              label: 'Thêm vào hàng chờ',
              onTap: () {
                Navigator.of(ctx).pop();
                controller.enqueueTrackInQueue(track);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Đã thêm "${track.title}" vào hàng chờ')),
                );
              },
            ),
            _ActionRow(
              key: const Key('action_like'),
              icon: track.isLiked
                  ? Icons.favorite_rounded
                  : Icons.favorite_border_rounded,
              iconColor: track.isLiked ? DreamColors.lime : p.ink,
              label: track.isLiked ? 'Bỏ yêu thích' : 'Thêm vào Yêu thích',
              onTap: () async {
                Navigator.of(ctx).pop();
                await controller.toggleTrackLike(track);
              },
            ),
            _ActionRow(
              key: const Key('action_add_playlist'),
              icon: Icons.playlist_add_rounded,
              label: 'Thêm vào Playlist cá nhân',
              onTap: () async {
                Navigator.of(ctx).pop();
                await _showPlaylistPicker(context, controller, track);
              },
            ),
            if (track.externalStreamUrl.isEmpty)
              _ActionRow(
                key: const Key('action_download'),
                icon: track.isDownloaded
                    ? Icons.download_done_rounded
                    : Icons.download_rounded,
                label: track.isDownloaded
                    ? 'Tải lại bản ngoại tuyến'
                    : 'Tải xuống nghe ngoại tuyến',
                onTap: () async {
                  Navigator.of(ctx).pop();
                  final path = await controller.downloadTrackToDevice(track);
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Đã tải về: $path')),
                  );
                },
              ),
            _ActionRow(
              key: const Key('action_radio'),
              icon: Icons.radio_rounded,
              label: 'Mở Radio bài tương tự',
              onTap: () async {
                Navigator.of(ctx).pop();
                await controller.playRadioForTrack(track);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Đang phát Radio theo "${track.title}"')),
                );
              },
            ),
            _ActionRow(
              key: const Key('action_share'),
              icon: Icons.share_rounded,
              label: 'Chia sẻ bài hát',
              onTap: () async {
                Navigator.of(ctx).pop();
                await Clipboard.setData(
                  ClipboardData(
                    text: 'Nghe "${track.title}" — ${track.artistName} trên Dream Music!',
                  ),
                );
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Đã sao chép thông tin chia sẻ bài hát')),
                );
              },
            ),
            if (!track.isOwner)
              _ActionRow(
                key: const Key('action_report'),
                icon: Icons.flag_outlined,
                iconColor: Colors.redAccent,
                labelColor: Colors.redAccent,
                label: 'Báo cáo vi phạm',
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await controller.reportTrack(track.id, 'Báo cáo từ Discover');
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Đã gửi báo cáo để kiểm duyệt.')),
                  );
                },
              ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _showPlaylistPicker(
  BuildContext context,
  DreamAppController controller,
  DreamTrack track,
) async {
  final p = context.dream;
  final uid = controller.user?.id ?? '';
  final own = (controller.libraryData?.playlists ?? const <DreamPlaylist>[])
      .where((pl) => !pl.isEditorial && (pl.ownerId == uid || pl.ownerId.isEmpty))
      .toList();

  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: p.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 18, 22),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Chọn Playlist cá nhân',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.ink),
            ),
            const SizedBox(height: 10),
            if (own.isEmpty)
              Text(
                'Bạn chưa tạo Playlist nào. Vào tab Thư viện để tạo Playlist mới.',
                style: TextStyle(color: p.muted, fontSize: 13),
              )
            else
              ...own.map(
                (pl) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: DreamArtwork(
                    seed: pl.id,
                    imageUrl: pl.coverUrl,
                    width: 44,
                    height: 44,
                    borderRadius: 10,
                  ),
                  title: Text(pl.title, style: TextStyle(fontWeight: FontWeight.w700, color: p.ink)),
                  subtitle: Text('${pl.trackCount} bài hát', style: TextStyle(color: p.muted)),
                  onTap: () async {
                    Navigator.of(ctx).pop();
                    await controller.addTrackToPlaylist(pl.id, track);
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Đã thêm "${track.title}" vào ${pl.title}')),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.iconColor,
    this.labelColor,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final Color? iconColor;
  final Color? labelColor;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    return ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: iconColor ?? p.ink, size: 22),
      title: Text(
        label,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          fontSize: 14,
          color: labelColor ?? p.ink,
        ),
      ),
      onTap: onTap,
    );
  }
}
