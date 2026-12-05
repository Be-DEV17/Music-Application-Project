import 'package:material_ui/material_ui.dart';
import '../models/dream_models.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_artwork.dart';
import 'library_collection_screen.dart';
import 'playlist_detail_screen.dart';
import 'upload_track_screen.dart';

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

  void _openCollection(BuildContext context, LibraryCollectionMode mode) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LibraryCollectionScreen(mode: mode, controller: controller),
      ),
    );
  }

  void _openPlaylistDetail(BuildContext context, String playlistId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => PlaylistDetailScreen(playlistId: playlistId, controller: controller),
      ),
    );
  }

  Future<void> _showPlaylistMenu(BuildContext context, DreamPlaylist playlist) async {
    final userId = controller.user?.id ?? 'usr_minhanh';
    final isOwn = !playlist.isEditorial && (playlist.ownerId == userId || playlist.ownerId.isEmpty);

    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.queue_music_rounded),
              title: const Text('Xem chi tiết playlist'),
              onTap: () {
                Navigator.of(ctx).pop();
                _openPlaylistDetail(context, playlist.id);
              },
            ),
            ListTile(
              leading: const Icon(Icons.play_arrow_rounded),
              title: const Text('Phát ngay'),
              onTap: () {
                Navigator.of(ctx).pop();
                controller.playPlaylistById(playlist.id);
              },
            ),
            ListTile(
              leading: const Icon(Icons.download_rounded),
              title: const Text('Tải xuống ngoại tuyến'),
              onTap: () {
                Navigator.of(ctx).pop();
                controller.downloadPlaylist(playlist.id);
              },
            ),
            if (isOwn)
              ListTile(
                leading: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                title: const Text('Xóa playlist', style: TextStyle(color: Colors.redAccent)),
                onTap: () {
                  Navigator.of(ctx).pop();
                  controller.deletePlaylist(playlist.id);
                },
              ),
          ],
        ),
      ),
    );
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
                    color: DreamColors.surfaceSoft,
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    key: const Key('upload_audio_btn'),
                    tooltip: 'Tải nhạc lên',
                    padding: EdgeInsets.zero,
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => UploadTrackScreen(controller: controller),
                        ),
                      );
                    },
                    icon: const Icon(Icons.upload_rounded, color: DreamColors.ink, size: 20),
                  ),
                ),
                const SizedBox(width: 8),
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
                    key: const Key('library_liked_card'),
                    title: 'Đã yêu thích',
                    subtitle: '${lib.likedCount} bài hát',
                    icon: Icons.favorite_border_rounded,
                    color: DreamColors.pastelLavender,
                    onTap: () => _openCollection(context, LibraryCollectionMode.liked),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _SummaryBentoCard(
                    key: const Key('library_downloaded_card'),
                    title: 'Đã tải xuống',
                    subtitle: '${lib.downloadedCount} bài hát • Ngoại tuyến',
                    icon: Icons.download_rounded,
                    color: DreamColors.pastelLime,
                    onTap: () => _openCollection(context, LibraryCollectionMode.downloaded),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            if (controller.libraryFilter == 'artist') ...[
              const Text(
                'Nghệ sĩ đang theo dõi',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: DreamColors.ink),
              ),
              const SizedBox(height: 12),
              if (lib.artists.isEmpty)
                const Text('Bạn chưa theo dõi nghệ sĩ nào.', style: TextStyle(color: DreamColors.muted))
              else
                ...lib.artists.map(
                  (artist) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: DreamArtwork(
                      seed: artist.id,
                      imageUrl: artist.avatarUrl,
                      width: 50,
                      height: 50,
                      borderRadius: 25,
                      icon: Icons.person_rounded,
                    ),
                    title: Text(artist.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: const Text('Nghệ sĩ • Đang theo dõi',
                        style: TextStyle(color: DreamColors.muted, fontSize: 12)),
                    trailing: TextButton(
                      onPressed: () => controller.unfollowArtist(artist.id),
                      child: const Text('Bỏ theo dõi'),
                    ),
                  ),
                ),
            ] else if (controller.libraryFilter == 'album') ...[
              const Text(
                'Album tuyển chọn',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: DreamColors.ink),
              ),
              const SizedBox(height: 12),
              ...lib.albums.map(
                (album) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: DreamArtwork(
                    seed: album.id,
                    imageUrl: album.coverUrl,
                    width: 54,
                    height: 54,
                    borderRadius: 12,
                  ),
                  title: Text(album.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${album.artistName} • ${album.albumType.toUpperCase()}',
                      style: const TextStyle(color: DreamColors.muted, fontSize: 12)),
                ),
              ),
            ] else ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'Playlist của bạn',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: DreamColors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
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
                  key: Key('playlist_row_${playlist.id}'),
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => _openPlaylistDetail(context, playlist.id),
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
                        IconButton(
                          key: Key('playlist_menu_${playlist.id}'),
                          icon: const Icon(Icons.more_horiz_rounded, color: DreamColors.muted),
                          onPressed: () => _showPlaylistMenu(context, playlist),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'Nhạc đã tải lên',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: DreamColors.ink,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => UploadTrackScreen(controller: controller),
                        ),
                      );
                    },
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Tải file lên'),
                  ),
                ],
              ),
              if (controller.myUploadedTracks.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    'Bạn chưa tải lên file nhạc nào.',
                    style: TextStyle(color: DreamColors.muted, fontSize: 13),
                  ),
                )
              else
                ...controller.myUploadedTracks.map(
                  (track) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Material(
                      color: DreamColors.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: const BorderSide(color: DreamColors.border),
                      ),
                      child: ListTile(
                        key: Key('uploaded_track_${track.id}'),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        leading: DreamArtwork(
                          seed: track.id,
                          imageUrl: track.coverUrl,
                          width: 46,
                          height: 46,
                          borderRadius: 10,
                        ),
                        title: Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${track.artistName} • ${track.visibility == "public" ? "Công khai" : "Riêng tư"}',
                          style: const TextStyle(fontSize: 12, color: DreamColors.muted),
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              tooltip: track.visibility == 'public'
                                  ? 'Chuyển sang Riêng tư'
                                  : 'Chuyển sang Công khai',
                              icon: Icon(
                                track.visibility == 'public'
                                    ? Icons.public_rounded
                                    : Icons.lock_outline_rounded,
                                size: 20,
                                color: DreamColors.ink,
                              ),
                              onPressed: () => controller.toggleTrackVisibility(track),
                            ),
                            IconButton(
                              key: Key('download_file_${track.id}'),
                              tooltip: 'Tải file về máy',
                              icon: const Icon(Icons.download_rounded, size: 20, color: DreamColors.ink),
                              onPressed: () async {
                                final path = await controller.downloadTrackToDevice(track);
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(content: Text('Đã tải file: $path')),
                                );
                              },
                            ),
                            IconButton(
                              key: Key('delete_track_${track.id}'),
                              tooltip: 'Xóa bài hát',
                              icon: const Icon(Icons.delete_outline_rounded,
                                  size: 20, color: Colors.redAccent),
                              onPressed: () => controller.deleteUploadedTrack(track.id),
                            ),
                          ],
                        ),
                        onTap: () => controller.playTrack(
                          track,
                          newQueue: controller.myUploadedTracks,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SummaryBentoCard extends StatelessWidget {
  const _SummaryBentoCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Icon(icon, color: DreamColors.ink, size: 22),
                  Icon(
                    Icons.north_east_rounded,
                    color: DreamColors.ink.withValues(alpha: 0.45),
                    size: 15,
                  ),
                ],
              ),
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
        ),
      ),
    );
  }
}
