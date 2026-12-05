import 'package:material_ui/material_ui.dart';
import '../models/dream_models.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_artwork.dart';

class PlaylistDetailScreen extends StatefulWidget {
  const PlaylistDetailScreen({
    super.key,
    required this.playlistId,
    required this.controller,
  });

  final String playlistId;
  final DreamAppController controller;

  @override
  State<PlaylistDetailScreen> createState() => _PlaylistDetailScreenState();
}

class _PlaylistDetailScreenState extends State<PlaylistDetailScreen> {
  DreamPlaylist? _playlist;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final pl = await widget.controller.loadPlaylistDetail(widget.playlistId);
      if (mounted) {
        setState(() {
          _playlist = pl;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool get _canEdit {
    final pl = _playlist;
    final userId = widget.controller.user?.id ?? 'usr_minhanh';
    return pl != null && !pl.isEditorial && (pl.ownerId == userId || pl.ownerId.isEmpty);
  }

  Future<void> _showAddTrackSheet() async {
    final catalog = await widget.controller.fetchCatalogTracks();
    final existingIds = (_playlist?.tracks ?? const []).map((t) => t.id).toSet();
    final candidates = catalog.where((t) => !existingIds.contains(t.id)).toList();
    if (!mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Thêm bài hát vào playlist',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              if (candidates.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'Tất cả bài hát trong kho đã nằm trong playlist này.',
                    style: TextStyle(color: DreamColors.muted),
                  ),
                )
              else
                ...candidates.map(
                  (track) => ListTile(
                    key: Key('pick_track_${track.id}'),
                    contentPadding: EdgeInsets.zero,
                    leading: DreamArtwork(
                      seed: track.id,
                      imageUrl: track.coverUrl,
                      width: 44,
                      height: 44,
                      borderRadius: 10,
                    ),
                    title: Text(track.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(track.artistName),
                    trailing: FilledButton(
                      onPressed: () async {
                        Navigator.of(ctx).pop();
                        final updated = await widget.controller.addTrackToPlaylist(
                          widget.playlistId,
                          track,
                        );
                        if (mounted && updated != null) {
                          setState(() => _playlist = updated);
                        }
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: DreamColors.lime,
                        foregroundColor: DreamColors.ink,
                      ),
                      child: const Text('Thêm', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showEditDialog() async {
    final pl = _playlist;
    if (pl == null) return;
    final titleCtrl = TextEditingController(text: pl.title);
    final descCtrl = TextEditingController(text: pl.description);

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Chỉnh sửa playlist'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('edit_playlist_title_input'),
              controller: titleCtrl,
              decoration: const InputDecoration(labelText: 'Tên playlist'),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('edit_playlist_desc_input'),
              controller: descCtrl,
              decoration: const InputDecoration(labelText: 'Mô tả'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const Key('edit_playlist_save_btn'),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Lưu'),
          ),
        ],
      ),
    );

    if (saved == true && titleCtrl.text.trim().isNotEmpty) {
      final updated = await widget.controller.updatePlaylistDetails(
        widget.playlistId,
        title: titleCtrl.text.trim(),
        description: descCtrl.text.trim(),
      );
      if (mounted && updated != null) {
        setState(() => _playlist = updated);
      }
    }
  }

  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa playlist?'),
        content: Text('Bạn có chắc muốn xóa "${_playlist?.title ?? ""}" không?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const Key('confirm_delete_playlist_btn'),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await widget.controller.deletePlaylist(widget.playlistId);
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final pl = _playlist;

    return Scaffold(
      backgroundColor: DreamColors.background,
      appBar: AppBar(
        backgroundColor: DreamColors.background,
        elevation: 0,
        leading: const BackButton(color: DreamColors.ink),
        title: Text(
          pl?.title ?? 'Playlist',
          style: const TextStyle(
            color: DreamColors.ink,
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
        actions: [
          if (_canEdit)
            IconButton(
              key: const Key('playlist_edit_btn'),
              tooltip: 'Chỉnh sửa playlist',
              icon: const Icon(Icons.edit_outlined, color: DreamColors.ink),
              onPressed: _showEditDialog,
            ),
          if (_canEdit)
            IconButton(
              key: const Key('playlist_delete_btn'),
              tooltip: 'Xóa playlist',
              icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
              onPressed: _confirmDelete,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : pl == null
              ? const Center(child: Text('Không tìm thấy playlist.'))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
                    children: [
                      Container(
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: DreamColors.darkCard,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                DreamArtwork(
                                  seed: pl.id,
                                  imageUrl: pl.coverUrl,
                                  width: 88,
                                  height: 88,
                                  borderRadius: 16,
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      if (pl.badge.isNotEmpty)
                                        Container(
                                          margin: const EdgeInsets.only(bottom: 6),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: DreamColors.lime,
                                            borderRadius: BorderRadius.circular(10),
                                          ),
                                          child: Text(
                                            pl.badge,
                                            style: const TextStyle(
                                              fontSize: 9.5,
                                              fontWeight: FontWeight.w800,
                                              color: DreamColors.ink,
                                            ),
                                          ),
                                        ),
                                      Text(
                                        pl.title,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 20,
                                          fontWeight: FontWeight.w800,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${pl.curator} • ${pl.tracks.length} bài hát',
                                        style: TextStyle(
                                          color: Colors.white.withValues(alpha: 0.72),
                                          fontSize: 12.5,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            if (pl.description.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              Text(
                                pl.description,
                                style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.78),
                                  fontSize: 13,
                                ),
                              ),
                            ],
                            const SizedBox(height: 16),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                ElevatedButton.icon(
                                  key: const Key('playlist_play_all_btn'),
                                  onPressed: pl.tracks.isEmpty
                                      ? null
                                      : () => widget.controller.playTrack(
                                            pl.tracks.first,
                                            newQueue: pl.tracks,
                                          ),
                                  icon: const Icon(Icons.play_arrow_rounded, size: 20),
                                  label: const Text(
                                    'Phát tất cả',
                                    style: TextStyle(fontWeight: FontWeight.w800),
                                  ),
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: DreamColors.lime,
                                    foregroundColor: DreamColors.ink,
                                    shape: const StadiumBorder(),
                                    elevation: 0,
                                  ),
                                ),
                                OutlinedButton.icon(
                                  key: const Key('playlist_download_all_btn'),
                                  onPressed: pl.tracks.isEmpty
                                      ? null
                                      : () async {
                                          final updated = await widget.controller
                                              .downloadPlaylist(widget.playlistId);
                                          if (mounted && updated != null) {
                                            setState(() => _playlist = updated);
                                          }
                                        },
                                  icon: Icon(
                                    pl.isDownloaded
                                        ? Icons.download_done_rounded
                                        : Icons.download_rounded,
                                    size: 18,
                                  ),
                                  label: Text(pl.isDownloaded ? 'Đã tải xuống' : 'Tải xuống'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    side: const BorderSide(color: Colors.white24),
                                    shape: const StadiumBorder(),
                                  ),
                                ),
                                if (_canEdit)
                                  OutlinedButton.icon(
                                    key: const Key('playlist_add_track_btn'),
                                    onPressed: _showAddTrackSheet,
                                    icon: const Icon(Icons.add_rounded, size: 18),
                                    label: const Text('Thêm bài hát'),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: DreamColors.lime,
                                      side: const BorderSide(color: DreamColors.lime),
                                      shape: const StadiumBorder(),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Danh sách bài hát',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: DreamColors.ink,
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (pl.tracks.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: DreamColors.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: DreamColors.border),
                          ),
                          child: Column(
                            children: [
                              const Text(
                                'Playlist này chưa có bài hát nào.',
                                style: TextStyle(color: DreamColors.muted),
                              ),
                              if (_canEdit) ...[
                                const SizedBox(height: 10),
                                FilledButton.icon(
                                  onPressed: _showAddTrackSheet,
                                  icon: const Icon(Icons.add_rounded),
                                  label: const Text('Thêm bài hát ngay'),
                                  style: FilledButton.styleFrom(
                                    backgroundColor: DreamColors.lime,
                                    foregroundColor: DreamColors.ink,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        )
                      else
                        ...pl.tracks.map(
                          (track) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Material(
                              color: DreamColors.surface,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: const BorderSide(color: DreamColors.border),
                              ),
                              child: ListTile(
                                key: Key('playlist_track_${track.id}'),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                contentPadding:
                                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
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
                                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                              ),
                              subtitle: Text(
                                track.artistName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, color: DreamColors.muted),
                              ),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    onPressed: () async {
                                      await widget.controller.toggleTrackLike(track);
                                      await _load();
                                    },
                                    icon: Icon(
                                      track.isLiked
                                          ? Icons.favorite_rounded
                                          : Icons.favorite_border_rounded,
                                      color: track.isLiked
                                          ? const Color(0xFF72A61D)
                                          : DreamColors.muted,
                                      size: 20,
                                    ),
                                  ),
                                  if (_canEdit)
                                    IconButton(
                                      key: Key('remove_track_${track.id}'),
                                      tooltip: 'Xóa khỏi playlist',
                                      onPressed: () async {
                                        final updated = await widget.controller
                                            .removeTrackFromPlaylist(widget.playlistId, track.id);
                                        if (mounted && updated != null) {
                                          setState(() => _playlist = updated);
                                        }
                                      },
                                      icon: const Icon(
                                        Icons.remove_circle_outline_rounded,
                                        color: Colors.redAccent,
                                        size: 20,
                                      ),
                                    ),
                                ],
                              ),
                                onTap: () => widget.controller.playTrack(track, newQueue: pl.tracks),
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
