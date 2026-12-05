import 'package:material_ui/material_ui.dart';
import '../models/dream_models.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_artwork.dart';

enum LibraryCollectionMode { liked, downloaded }

class LibraryCollectionScreen extends StatefulWidget {
  const LibraryCollectionScreen({
    super.key,
    required this.mode,
    required this.controller,
  });

  final LibraryCollectionMode mode;
  final DreamAppController controller;

  @override
  State<LibraryCollectionScreen> createState() => _LibraryCollectionScreenState();
}

class _LibraryCollectionScreenState extends State<LibraryCollectionScreen> {
  List<DreamTrack> _tracks = const [];
  bool _loading = true;
  String _filterQuery = '';

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    try {
      final items = widget.mode == LibraryCollectionMode.liked
          ? await widget.controller.fetchLikedTracks()
          : await widget.controller.fetchDownloadedTracks();
      if (mounted) {
        setState(() {
          _tracks = items;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _showAddToPlaylistSheet(DreamTrack track) async {
    final userId = widget.controller.user?.id ?? 'usr_minhanh';
    final ownPlaylists = (widget.controller.libraryData?.playlists ?? const [])
        .where((p) => !p.isEditorial && p.ownerId == userId)
        .toList();

    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Thêm vào playlist',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
            ),
            if (ownPlaylists.isEmpty)
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 0, 16, 20),
                child: Text(
                  'Bạn chưa có playlist cá nhân nào. Hãy tạo playlist mới ở Thư viện.',
                  style: TextStyle(color: DreamColors.muted),
                ),
              ),
            ...ownPlaylists.map(
              (pl) => ListTile(
                leading: DreamArtwork(
                  seed: pl.id,
                  imageUrl: pl.coverUrl,
                  width: 44,
                  height: 44,
                  borderRadius: 10,
                ),
                title: Text(pl.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${pl.trackCount} bài hát'),
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await widget.controller.addTrackToPlaylist(pl.id, track);
                  if (!mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Đã thêm "${track.title}" vào ${pl.title}')),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _fmtDuration(int ms) {
    final sec = ms ~/ 1000;
    return '${sec ~/ 60}:${(sec % 60).toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final isLikedMode = widget.mode == LibraryCollectionMode.liked;
    final accentColor = isLikedMode ? DreamColors.pastelLavender : DreamColors.pastelLime;
    final title = isLikedMode ? 'Đã yêu thích' : 'Đã tải xuống';
    final subtitle = isLikedMode
        ? '${_tracks.length} bài hát bạn đã thả tim'
        : '${_tracks.length} bài hát • Nghe ngoại tuyến';

    final filtered = _filterQuery.trim().isEmpty
        ? _tracks
        : _tracks
            .where((t) =>
                t.title.toLowerCase().contains(_filterQuery.toLowerCase()) ||
                t.artistName.toLowerCase().contains(_filterQuery.toLowerCase()))
            .toList();

    return Scaffold(
      backgroundColor: DreamColors.background,
      appBar: AppBar(
        backgroundColor: DreamColors.background,
        elevation: 0,
        leading: const BackButton(color: DreamColors.ink),
        title: Text(
          title,
          style: const TextStyle(
            color: DreamColors.ink,
            fontWeight: FontWeight.w800,
            fontSize: 19,
          ),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: accentColor,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        isLikedMode ? Icons.favorite_rounded : Icons.download_done_rounded,
                        color: DreamColors.ink,
                        size: 28,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: DreamColors.ink,
                              ),
                            ),
                            Text(
                              subtitle,
                              style: TextStyle(
                                fontSize: 13,
                                color: DreamColors.ink.withValues(alpha: 0.72),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      ElevatedButton.icon(
                        key: const Key('collection_play_all_btn'),
                        onPressed: filtered.isEmpty
                            ? null
                            : () => widget.controller.playTrack(
                                  filtered.first,
                                  newQueue: filtered,
                                ),
                        icon: const Icon(Icons.play_arrow_rounded, size: 20),
                        label: const Text(
                          'Phát tất cả',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: DreamColors.ink,
                          foregroundColor: Colors.white,
                          shape: const StadiumBorder(),
                          elevation: 0,
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: filtered.length < 2
                            ? null
                            : () {
                                final shuffled = [...filtered]..shuffle();
                                widget.controller.playTrack(
                                  shuffled.first,
                                  newQueue: shuffled,
                                );
                              },
                        icon: const Icon(Icons.shuffle_rounded, size: 18),
                        label: const Text('Trộn bài'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: DreamColors.ink,
                          side: BorderSide(color: DreamColors.ink.withValues(alpha: 0.25)),
                          shape: const StadiumBorder(),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(
                color: DreamColors.surfaceSoft,
                borderRadius: BorderRadius.circular(14),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextField(
                key: const Key('collection_filter_input'),
                onChanged: (v) => setState(() => _filterQuery = v),
                decoration: const InputDecoration(
                  icon: Icon(Icons.search_rounded, color: DreamColors.muted, size: 20),
                  hintText: 'Lọc bài hát hoặc nghệ sĩ...',
                  hintStyle: TextStyle(color: DreamColors.muted, fontSize: 13.5),
                  border: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 36),
                child: Center(
                  child: Text(
                    isLikedMode
                        ? 'Chưa có bài hát yêu thích nào.'
                        : 'Chưa có bài hát tải xuống ngoại tuyến.',
                    style: const TextStyle(color: DreamColors.muted),
                  ),
                ),
              )
            else
              ...filtered.map(
                (track) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: DreamColors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: DreamColors.border),
                    ),
                    child: ListTile(
                      key: Key('collection_track_${track.id}'),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    leading: DreamArtwork(
                      seed: track.id,
                      imageUrl: track.coverUrl,
                      width: 48,
                      height: 48,
                      borderRadius: 10,
                    ),
                    title: Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                    ),
                    subtitle: Text(
                      '${track.artistName} • ${_fmtDuration(track.durationMs)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: DreamColors.muted),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          key: Key('collection_like_${track.id}'),
                          tooltip: track.isLiked ? 'Bỏ yêu thích' : 'Yêu thích',
                          onPressed: () async {
                            await widget.controller.toggleTrackLike(track);
                            await _reload();
                          },
                          icon: Icon(
                            track.isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                            color: track.isLiked ? const Color(0xFF72A61D) : DreamColors.muted,
                            size: 20,
                          ),
                        ),
                        IconButton(
                          key: Key('collection_download_${track.id}'),
                          tooltip: track.isDownloaded ? 'Gỡ tải xuống' : 'Tải file về máy',
                          onPressed: () async {
                            if (track.isDownloaded) {
                              await widget.controller.toggleTrackDownload(track);
                            } else {
                              await widget.controller.downloadTrackToDevice(track);
                            }
                            await _reload();
                          },
                          icon: Icon(
                            track.isDownloaded
                                ? Icons.download_done_rounded
                                : Icons.download_outlined,
                            color: track.isDownloaded ? const Color(0xFF72A61D) : DreamColors.muted,
                            size: 20,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Thêm vào playlist',
                          onPressed: () => _showAddToPlaylistSheet(track),
                          icon: const Icon(Icons.playlist_add_rounded, color: DreamColors.ink, size: 20),
                        ),
                      ],
                    ),
                      onTap: () => widget.controller.playTrack(track, newQueue: filtered),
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
