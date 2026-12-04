import 'package:material_ui/material_ui.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_artwork.dart';

class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key, required this.controller});

  final DreamAppController controller;

  Future<void> _showCreatePlaylistDialog(BuildContext context) async {
    final textCtrl = TextEditingController();
    final createdTitle = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Tạo playlist mới'),
        content: TextField(
          key: const Key('create_playlist_input'),
          controller: textCtrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Ví dụ: Đêm mưa Hà Nội'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const Key('create_playlist_confirm'),
            onPressed: () => Navigator.of(ctx).pop(textCtrl.text.trim()),
            child: const Text('Tạo'),
          ),
        ],
      ),
    );
    if (createdTitle != null && createdTitle.isNotEmpty) {
      await controller.createPlaylist(createdTitle);
    }
  }

  @override
  Widget build(BuildContext context) {
    final lib = controller.libraryData;
    if (lib == null) {
      return const Center(child: CircularProgressIndicator());
    }

    const filters = [
      ('all', 'Tất cả'),
      ('playlist', 'Playlist'),
      ('album', 'Album'),
      ('artist', 'Nghệ sĩ'),
    ];

    final sortLabel = switch (controller.librarySort) {
      'alpha' => 'Tên A-Z',
      'track_count' => 'Nhiều bài nhất',
      _ => 'Gần đây',
    };

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 110),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Thư viện',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.0,
                          color: DreamColors.ink,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Giữ lại những điều bạn yêu.',
                        style: TextStyle(fontSize: 13.5, color: DreamColors.muted),
                      ),
                    ],
                  ),
                ),
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(
                    color: DreamColors.lime,
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    key: const Key('create_playlist_btn'),
                    padding: EdgeInsets.zero,
                    onPressed: () => _showCreatePlaylistDialog(context),
                    icon: const Icon(Icons.add_rounded, color: DreamColors.ink, size: 22),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: filters.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final (key, label) = filters[index];
                  final selected = controller.libraryFilter == key;
                  return ChoiceChip(
                    label: Text(label),
                    selected: selected,
                    showCheckmark: false,
                    onSelected: (_) => controller.setLibraryFilter(key),
                    selectedColor: DreamColors.ink,
                    backgroundColor: DreamColors.surfaceSoft,
                    labelStyle: TextStyle(
                      color: selected ? Colors.white : DreamColors.ink,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                    shape: const StadiumBorder(),
                    side: BorderSide.none,
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _SummaryBentoCard(
                    title: 'Đã yêu thích',
                    subtitle: '${lib.likedCount} bài hát',
                    icon: Icons.favorite_border_rounded,
                    color: DreamColors.pastelLavender,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _SummaryBentoCard(
                    title: 'Đã tải xuống',
                    subtitle: '${lib.downloadedCount} bài hát • Ngoại tuyến',
                    icon: Icons.download_rounded,
                    color: DreamColors.pastelLime,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Playlist của bạn',
                  style: TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: DreamColors.ink,
                  ),
                ),
                GestureDetector(
                  onTap: controller.cycleLibrarySort,
                  child: Row(
                    children: [
                      Text(
                        sortLabel,
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: DreamColors.muted,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(Icons.swap_vert_rounded, size: 16, color: DreamColors.muted),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...lib.playlists.map(
              (playlist) => InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => controller.playPlaylistById(playlist.id),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      DreamArtwork(
                        seed: playlist.id,
                        imageUrl: playlist.coverUrl,
                        width: 54,
                        height: 54,
                        borderRadius: 12,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              playlist.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: DreamColors.ink,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Row(
                              children: [
                                if (playlist.isDownloaded) ...[
                                  const Icon(
                                    Icons.arrow_circle_down_rounded,
                                    size: 14,
                                    color: Color(0xFF72A61D),
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                Text(
                                  '${playlist.trackCount} bài hát • ${playlist.curator}',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: DreamColors.muted,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.more_horiz_rounded, color: DreamColors.muted),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryBentoCard extends StatelessWidget {
  const _SummaryBentoCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: DreamColors.ink, size: 22),
          const SizedBox(height: 14),
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: DreamColors.ink,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 11.5,
              color: DreamColors.ink.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
    );
  }
}
