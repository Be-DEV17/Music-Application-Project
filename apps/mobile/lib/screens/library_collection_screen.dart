import 'package:material_ui/material_ui.dart';
import '../models/dream_models.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_artwork.dart';
import '../widgets/spotify_embed_sheet.dart';

enum LibraryCollectionMode { liked, downloaded, recent }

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
      final items = switch (widget.mode) {
        LibraryCollectionMode.liked => await widget.controller.fetchLikedTracks(),
        LibraryCollectionMode.downloaded => await widget.controller.fetchDownloadedTracks(),
        LibraryCollectionMode.recent => await widget.controller.fetchListeningHistoryTracks(),
      };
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

  Future<void> _confirmClearOfflineVault() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Dọn sạch Kho Ngoại tuyến?'),
        content: Text(
          'Xóa toàn bộ ${widget.controller.offlineEntries.length} tệp âm thanh lưu cục bộ trên thiết bị để giải phóng dung lượng?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const Key('confirm_clear_offline_vault_btn'),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Xóa sạch'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.controller.clearOfflineVault();
      await _reload();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã dọn sạch bộ nhớ ngoại tuyến.')),
      );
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

  String _fmtMb(int bytes) {
    if (bytes <= 0) return '0 MB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final isLikedMode = widget.mode == LibraryCollectionMode.liked;
    final isDownloadedMode = widget.mode == LibraryCollectionMode.downloaded;
    final p = context.dream;

    final title = switch (widget.mode) {
      LibraryCollectionMode.liked => 'Đã yêu thích',
      LibraryCollectionMode.downloaded => 'Kho Ngoại tuyến',
      LibraryCollectionMode.recent => 'Nghe gần đây',
    };

    final vaultMb = _fmtMb(widget.controller.offlineTotalBytes);
    final subtitle = switch (widget.mode) {
      LibraryCollectionMode.liked => '${_tracks.length} bài hát bạn đã thả tim',
      LibraryCollectionMode.downloaded =>
        '${_tracks.length} bài hát • $vaultMb lưu cục bộ (Không giới hạn)',
      LibraryCollectionMode.recent => '${_tracks.length} bài hát bạn nghe gần nhất',
    };

    final heroColors = switch (widget.mode) {
      LibraryCollectionMode.liked => const [Color(0xFF4C1D95), Color(0xFF7C3AED), Color(0xFFC026D3)],
      LibraryCollectionMode.downloaded => const [Color(0xFF0E7490), Color(0xFF4F46E5), Color(0xFF7C3AED)],
      LibraryCollectionMode.recent => const [Color(0xFF5B21B6), Color(0xFF9333EA), Color(0xFFEC4899)],
    };

    final headerIcon = switch (widget.mode) {
      LibraryCollectionMode.liked => Icons.favorite_rounded,
      LibraryCollectionMode.downloaded => Icons.download_done_rounded,
      LibraryCollectionMode.recent => Icons.history_rounded,
    };

    final foldedQuery = DreamAppController.foldVietnamese(_filterQuery.trim());
    final filtered = foldedQuery.isEmpty
        ? _tracks
        : _tracks
            .where((t) => DreamAppController.foldVietnamese(
                  '${t.title} ${t.artistName} ${t.albumTitle}',
                ).contains(foldedQuery))
            .toList();

    return Scaffold(
      backgroundColor: p.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: BackButton(color: p.ink),
        title: Text(
          title,
          style: TextStyle(
            color: p.ink,
            fontWeight: FontWeight.w800,
            fontSize: 19,
          ),
        ),
        actions: [
          if (isDownloadedMode && widget.controller.offlineEntries.isNotEmpty)
            TextButton.icon(
              key: const Key('clear_offline_vault_btn'),
              onPressed: _confirmClearOfflineVault,
              icon: const Icon(Icons.delete_sweep_outlined, size: 18, color: Colors.redAccent),
              label: const Text('Dọn đệm', style: TextStyle(color: Colors.redAccent)),
            ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: heroColors,
                ),
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                boxShadow: [
                  BoxShadow(
                    color: DreamColors.violet.withValues(alpha: 0.28),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(headerIcon, color: Colors.white, size: 24),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                            Text(
                              subtitle,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: Colors.white.withValues(alpha: 0.85),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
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
                          backgroundColor: Colors.white,
                          foregroundColor: DreamColors.violetDeep,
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
                          foregroundColor: Colors.white,
                          side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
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
                color: p.surfaceGlass,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: p.border),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: TextField(
                key: const Key('collection_filter_input'),
                onChanged: (v) => setState(() => _filterQuery = v),
                style: TextStyle(color: p.ink),
                decoration: InputDecoration(
                  icon: Icon(Icons.search_rounded, color: p.muted, size: 20),
                  hintText: 'Lọc bài hát hoặc nghệ sĩ (không dấu)...',
                  hintStyle: TextStyle(color: p.muted, fontSize: 13.5),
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
                        : isDownloadedMode
                            ? 'Chưa có bài hát tải xuống ngoại tuyến.'
                            : 'Chưa có lịch sử phát gần đây.',
                    style: TextStyle(color: p.muted),
                  ),
                ),
              )
            else
              ...filtered.map(
                (track) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Material(
                    color: p.surfaceGlass,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: p.border),
                    ),
                    child: ListTile(
                      key: Key('collection_track_${track.id}'),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      leading: DreamArtwork(
                        seed: track.id,
                        imageUrl: track.coverUrl,
                        width: 48,
                        height: 48,
                        borderRadius: 12,
                      ),
                      title: Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14.5,
                          color: p.ink,
                        ),
                      ),
                      subtitle: Text(
                        '${track.artistName} • ${_fmtDuration(track.durationMs)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: p.muted),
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
                              track.isLiked
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              color: track.isLiked ? DreamColors.orchid : p.muted,
                              size: 20,
                            ),
                          ),
                          IconButton(
                            key: Key('collection_download_${track.id}'),
                            tooltip: track.isDownloaded ? 'Gỡ tải xuống' : 'Tải ngoại tuyến',
                            onPressed: () async {
                              if (track.isDownloaded) {
                                await widget.controller.removeOfflineTrack(track.id);
                              } else {
                                await widget.controller.downloadTrackToDevice(track);
                              }
                              await _reload();
                            },
                            icon: Icon(
                              track.isDownloaded
                                  ? Icons.download_done_rounded
                                  : Icons.download_outlined,
                              color: track.isDownloaded ? const Color(0xFF38BDF8) : p.muted,
                              size: 20,
                            ),
                          ),
                          IconButton(
                            tooltip: 'Thêm vào playlist',
                            onPressed: () => _showAddToPlaylistSheet(track),
                            icon: Icon(Icons.playlist_add_rounded, color: p.ink, size: 20),
                          ),
                        ],
                      ),
                      onTap: () => playOrOpenTrack(
                        context,
                        widget.controller,
                        track,
                        newQueue: filtered,
                      ),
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
