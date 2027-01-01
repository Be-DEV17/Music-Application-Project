import 'package:material_ui/material_ui.dart';
import '../models/dream_models.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_artwork.dart';
import '../widgets/spotify_embed_sheet.dart';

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
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => _AddTrackPickerSheet(
        candidates: candidates,
        onPickTrack: (track) async {
          Navigator.of(ctx).pop();
          final updated = await widget.controller.addTrackToPlaylist(
            widget.playlistId,
            track,
          );
          if (mounted && updated != null) {
            setState(() => _playlist = updated);
          }
        },
      ),
    );
  }

  Future<void> _showEditDialog() async {
    final pl = _playlist;
    if (pl == null) return;

    final result = await showDialog<({String title, String description, bool isPublic})>(
      context: context,
      builder: (_) => _EditPlaylistDialog(playlist: pl),
    );

    if (result != null && result.title.isNotEmpty) {
      final updated = await widget.controller.updatePlaylistDetails(
        widget.playlistId,
        title: result.title,
        description: result.description,
        isPublic: result.isPublic,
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

  Future<void> _handleReorder(int oldIndex, int newIndex) async {
    final pl = _playlist;
    if (pl == null || !_canEdit) return;
    if (oldIndex == newIndex || newIndex < 0 || newIndex >= pl.tracks.length) return;

    final previousTracks = List<DreamTrack>.from(pl.tracks);
    final reordered = List<DreamTrack>.from(pl.tracks);
    final moved = reordered.removeAt(oldIndex);
    reordered.insert(newIndex, moved);

    setState(() {
      _playlist = DreamPlaylist(
        id: pl.id,
        ownerId: pl.ownerId,
        title: pl.title,
        description: pl.description,
        curator: pl.curator,
        badge: pl.badge,
        genreLabel: pl.genreLabel,
        trackCount: reordered.length,
        coverUrl: pl.coverUrl,
        isDownloaded: pl.isDownloaded,
        isEditorial: pl.isEditorial,
        isPublic: pl.isPublic,
        tracks: reordered,
      );
    });

    try {
      final updated = await widget.controller.reorderPlaylistTracks(
        widget.playlistId,
        reordered.map((t) => t.id).toList(),
      );
      if (mounted && updated != null) {
        setState(() => _playlist = updated);
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _playlist = DreamPlaylist(
            id: pl.id,
            ownerId: pl.ownerId,
            title: pl.title,
            description: pl.description,
            curator: pl.curator,
            badge: pl.badge,
            genreLabel: pl.genreLabel,
            trackCount: previousTracks.length,
            coverUrl: pl.coverUrl,
            isDownloaded: pl.isDownloaded,
            isEditorial: pl.isEditorial,
            isPublic: pl.isPublic,
            tracks: previousTracks,
          );
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pl = _playlist;
    final p = context.dream;

    return Scaffold(
      backgroundColor: p.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: BackButton(color: p.ink),
        title: Text(
          pl?.title ?? 'Playlist',
          style: TextStyle(
            color: p.ink,
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
        actions: [
          if (_canEdit)
            IconButton(
              key: const Key('playlist_edit_btn'),
              tooltip: 'Chỉnh sửa playlist',
              icon: Icon(Icons.edit_outlined, color: p.ink),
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
                      // Vinyl Sanctuary Hero Card
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          gradient: DreamColors.violetHeroGradient,
                          borderRadius: BorderRadius.circular(28),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                          boxShadow: [
                            BoxShadow(
                              color: DreamColors.violet.withValues(alpha: 0.28),
                              blurRadius: 22,
                              offset: const Offset(0, 10),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                SizedBox(
                                  width: 118,
                                  height: 92,
                                  child: Stack(
                                    clipBehavior: Clip.none,
                                    children: [
                                      Positioned(
                                        left: 34,
                                        top: 6,
                                        child: Container(
                                          width: 80,
                                          height: 80,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: const Color(0xFF100A1F),
                                            border: Border.all(
                                              color: Colors.white.withValues(alpha: 0.25),
                                            ),
                                          ),
                                          child: Center(
                                            child: Container(
                                              width: 26,
                                              height: 26,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: DreamColors.orchid,
                                                border: Border.all(
                                                  color: Colors.white70,
                                                  width: 1.5,
                                                ),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                      DreamArtwork(
                                        seed: pl.id,
                                        imageUrl: pl.coverUrl,
                                        width: 90,
                                        height: 90,
                                        borderRadius: 18,
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        margin: const EdgeInsets.only(bottom: 6),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 9,
                                          vertical: 3,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.black.withValues(alpha: 0.25),
                                          borderRadius: BorderRadius.circular(999),
                                        ),
                                        child: Text(
                                          pl.badge.isNotEmpty
                                              ? pl.badge
                                              : (pl.isPublic ? 'CÔNG KHAI' : 'RIÊNG TƯ'),
                                          style: const TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w800,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                      Text(
                                        pl.title,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 21,
                                          fontWeight: FontWeight.w800,
                                          letterSpacing: -0.4,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${pl.curator} • ${pl.tracks.length} bài hát',
                                        style: TextStyle(
                                          color: Colors.white.withValues(alpha: 0.8),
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
                                  color: Colors.white.withValues(alpha: 0.85),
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
                                    backgroundColor: Colors.white,
                                    foregroundColor: DreamColors.violetDeep,
                                    shape: const StadiumBorder(),
                                    elevation: 0,
                                  ),
                                ),
                                OutlinedButton.icon(
                                  key: const Key('playlist_shuffle_btn'),
                                  onPressed: pl.tracks.length < 2
                                      ? null
                                      : () {
                                          final shuffled = [...pl.tracks]..shuffle();
                                          widget.controller.playTrack(
                                            shuffled.first,
                                            newQueue: shuffled,
                                          );
                                        },
                                  icon: const Icon(Icons.shuffle_rounded, size: 18),
                                  label: const Text('Trộn bài'),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    side: const BorderSide(color: Colors.white30),
                                    shape: const StadiumBorder(),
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
                                    side: const BorderSide(color: Colors.white30),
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
                                      foregroundColor: Colors.white,
                                      backgroundColor: Colors.black.withValues(alpha: 0.22),
                                      side: const BorderSide(color: Colors.white38),
                                      shape: const StadiumBorder(),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Danh sách bài hát',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: p.ink,
                            ),
                          ),
                          if (_canEdit && pl.tracks.length > 1)
                            Text(
                              'Kéo biểu tượng ≡ để đổi thứ tự',
                              style: TextStyle(fontSize: 11.5, color: p.muted),
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      if (pl.tracks.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(
                            color: p.surfaceGlass,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: p.border),
                          ),
                          child: Column(
                            children: [
                              Text(
                                'Playlist này chưa có bài hát nào.',
                                style: TextStyle(color: p.muted),
                              ),
                              if (_canEdit) ...[
                                const SizedBox(height: 12),
                                FilledButton.icon(
                                  onPressed: _showAddTrackSheet,
                                  icon: const Icon(Icons.add_rounded),
                                  label: const Text('Thêm bài hát ngay'),
                                ),
                              ],
                            ],
                          ),
                        )
                      else if (_canEdit)
                        ReorderableListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          buildDefaultDragHandles: false,
                          itemCount: pl.tracks.length,
                          onReorderItem: _handleReorder,
                          itemBuilder: (_, idx) {
                            final track = pl.tracks[idx];
                            return Padding(
                              key: ValueKey('reorder_item_${track.id}'),
                              padding: const EdgeInsets.only(bottom: 8),
                              child: _buildTrackTile(pl, track, idx, p, draggable: true),
                            );
                          },
                        )
                      else
                        ...pl.tracks.asMap().entries.map(
                              (entry) => Padding(
                                padding: const EdgeInsets.only(bottom: 8),
                                child: _buildTrackTile(
                                  pl,
                                  entry.value,
                                  entry.key,
                                  p,
                                  draggable: false,
                                ),
                              ),
                            ),
                    ],
                  ),
                ),
    );
  }

  Widget _buildTrackTile(
    DreamPlaylist pl,
    DreamTrack track,
    int index,
    DreamPalette p, {
    required bool draggable,
  }) {
    return Material(
      color: p.surfaceGlass,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: p.border),
      ),
      child: ListTile(
        key: Key('playlist_track_${track.id}'),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        leading: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (draggable)
              ReorderableDragStartListener(
                index: index,
                child: Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Icon(Icons.drag_handle_rounded, size: 20, color: p.muted),
                ),
              ),
            DreamArtwork(
              seed: track.id,
              imageUrl: track.coverUrl,
              width: 46,
              height: 46,
              borderRadius: 11,
            ),
          ],
        ),
        title: Text(
          track.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: p.ink),
        ),
        subtitle: Text(
          track.artistName,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 12, color: p.muted),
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
                track.isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                color: track.isLiked ? DreamColors.orchid : p.muted,
                size: 20,
              ),
            ),
            if (_canEdit)
              IconButton(
                key: Key('remove_track_${track.id}'),
                tooltip: 'Xóa khỏi playlist',
                onPressed: () async {
                  final updated = await widget.controller.removeTrackFromPlaylist(
                    widget.playlistId,
                    track.id,
                  );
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
        onTap: () => playOrOpenTrack(
          context,
          widget.controller,
          track,
          newQueue: pl.tracks,
        ),
      ),
    );
  }
}

class _AddTrackPickerSheet extends StatefulWidget {
  const _AddTrackPickerSheet({
    required this.candidates,
    required this.onPickTrack,
  });

  final List<DreamTrack> candidates;
  final Future<void> Function(DreamTrack track) onPickTrack;

  @override
  State<_AddTrackPickerSheet> createState() => _AddTrackPickerSheetState();
}

class _AddTrackPickerSheetState extends State<_AddTrackPickerSheet> {
  final _queryCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    final folded = DreamAppController.foldVietnamese(_query.trim());
    final filtered = folded.isEmpty
        ? widget.candidates
        : widget.candidates
            .where((t) =>
                DreamAppController.foldVietnamese('${t.title} ${t.artistName} ${t.albumTitle}')
                    .contains(folded))
            .toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Thêm bài hát vào playlist',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.ink),
            ),
            const SizedBox(height: 10),
            Container(
              decoration: BoxDecoration(
                color: p.surfaceSoft,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: p.border),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextField(
                key: const Key('playlist_add_track_search_input'),
                controller: _queryCtrl,
                onChanged: (v) => setState(() => _query = v),
                style: TextStyle(color: p.ink, fontSize: 13.5),
                decoration: InputDecoration(
                  icon: Icon(Icons.search_rounded, color: p.muted, size: 19),
                  hintText: 'Tìm nhanh bài hát hoặc nghệ sĩ...',
                  hintStyle: TextStyle(color: p.muted, fontSize: 13),
                  border: InputBorder.none,
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (filtered.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 18),
                child: Text(
                  widget.candidates.isEmpty
                      ? 'Tất cả bài hát trong kho đã nằm trong playlist này.'
                      : 'Không tìm thấy bài hát phù hợp.',
                  style: TextStyle(color: p.muted),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 340),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: filtered.length,
                  itemBuilder: (_, idx) {
                    final track = filtered[idx];
                    return ListTile(
                      key: Key('pick_track_${track.id}'),
                      contentPadding: EdgeInsets.zero,
                      leading: DreamArtwork(
                        seed: track.id,
                        imageUrl: track.coverUrl,
                        width: 44,
                        height: 44,
                        borderRadius: 10,
                      ),
                      title: Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w700, color: p.ink),
                      ),
                      subtitle: Text(
                        track.artistName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: p.muted, fontSize: 12),
                      ),
                      trailing: FilledButton(
                        onPressed: () => widget.onPickTrack(track),
                        style: FilledButton.styleFrom(
                          backgroundColor: DreamColors.violet,
                          foregroundColor: Colors.white,
                        ),
                        child: const Text('Thêm', style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _EditPlaylistDialog extends StatefulWidget {
  const _EditPlaylistDialog({required this.playlist});

  final DreamPlaylist playlist;

  @override
  State<_EditPlaylistDialog> createState() => _EditPlaylistDialogState();
}

class _EditPlaylistDialogState extends State<_EditPlaylistDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late bool _isPublic;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.playlist.title);
    _descCtrl = TextEditingController(text: widget.playlist.description);
    _isPublic = widget.playlist.isPublic;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Chỉnh sửa playlist'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('edit_playlist_title_input'),
              controller: _titleCtrl,
              decoration: const InputDecoration(labelText: 'Tên playlist'),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('edit_playlist_desc_input'),
              controller: _descCtrl,
              decoration: const InputDecoration(labelText: 'Mô tả'),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Hiển thị công khai', style: TextStyle(fontSize: 13.5)),
              value: _isPublic,
              onChanged: (v) => setState(() => _isPublic = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          key: const Key('edit_playlist_save_btn'),
          onPressed: () {
            final title = _titleCtrl.text.trim();
            if (title.isEmpty) return;
            Navigator.of(context).pop((
              title: title,
              description: _descCtrl.text.trim(),
              isPublic: _isPublic,
            ));
          },
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}
