import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../models/dream_models.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_artwork.dart';
import '../widgets/spotify_embed_sheet.dart';
import 'library_collection_screen.dart';
import 'playlist_detail_screen.dart';
import 'upload_track_screen.dart';

class LibraryScreen extends StatefulWidget {
  const LibraryScreen({super.key, required this.controller});

  final DreamAppController controller;

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  final _searchCtrl = TextEditingController();
  String _localQuery = '';

  DreamAppController get controller => widget.controller;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    final mb = bytes / (1024 * 1024);
    if (mb >= 1) return '${mb.toStringAsFixed(1)} MB';
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }

  bool _matchesQuery(String text) {
    final q = DreamAppController.foldVietnamese(_localQuery.trim());
    if (q.isEmpty) return true;
    return DreamAppController.foldVietnamese(text).contains(q);
  }

  Future<void> _showCreatePlaylistDialog(BuildContext context) async {
    final result = await showDialog<({String title, String description, bool isPublic})>(
      context: context,
      builder: (_) => const _CreatePlaylistDialog(),
    );
    if (result != null && result.title.isNotEmpty) {
      await controller.createPlaylist(
        result.title,
        description: result.description,
        isPublic: result.isPublic,
      );
    }
  }

  Future<void> _showEditPlaylistDialog(BuildContext context, DreamPlaylist playlist) async {
    final result = await showDialog<({String title, String description, bool isPublic})>(
      context: context,
      builder: (_) => _EditPlaylistFromLibraryDialog(playlist: playlist),
    );
    if (result != null && result.title.isNotEmpty) {
      await controller.updatePlaylistDetails(
        playlist.id,
        title: result.title,
        description: result.description,
        isPublic: result.isPublic,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã cập nhật playlist "${result.title}"')),
      );
    }
  }

  Future<void> _confirmDeletePlaylist(BuildContext context, DreamPlaylist playlist) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận xóa playlist?'),
        content: Text(
          'Bạn có chắc muốn xóa "${playlist.title}" (${playlist.trackCount} bài hát)? Bài hát gốc của bạn vẫn được giữ nguyên.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const Key('library_confirm_delete_playlist_btn'),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Xóa playlist'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.deletePlaylist(playlist.id);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã xóa playlist "${playlist.title}"')),
      );
    }
  }

  Future<void> _showEditUploadedTrackDialog(BuildContext context, DreamTrack track) async {
    final result = await showDialog<
        ({
          String title,
          String artistName,
          String albumTitle,
          String genreSlug,
          String visibility,
          Uint8List? coverBytes,
          String? coverFilename,
        })>(
      context: context,
      builder: (_) => _EditUploadedTrackDialog(track: track),
    );
    if (result == null) return;
    try {
      await controller.updateUploadedTrackDetails(
        track.id,
        title: result.title,
        artistName: result.artistName,
        albumTitle: result.albumTitle,
        genreSlug: result.genreSlug,
        visibility: result.visibility,
        coverBytes: result.coverBytes,
        coverFilename: result.coverFilename,
      );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã lưu cập nhật "${result.title}"')),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không thể cập nhật bài hát: $e')),
      );
    }
  }

  Future<void> _confirmDeleteUploadedTrack(BuildContext context, DreamTrack track) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận xóa bài hát?'),
        content: Text(
          'Bài hát "${track.title}" sẽ bị xóa khỏi thư viện và bộ nhớ ngoại tuyến.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const Key('confirm_delete_uploaded_track_btn'),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Xóa vĩnh viễn'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.deleteUploadedTrack(track.id);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã xóa bài hát "${track.title}"')),
      );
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

  Future<void> _openAlbumSheet(BuildContext context, DreamAlbum album) async {
    final detailed = await controller.fetchAlbumDetail(album.id) ?? album;
    if (!context.mounted) return;
    final p = context.dream;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  DreamArtwork(
                    seed: detailed.id,
                    imageUrl: detailed.coverUrl,
                    width: 64,
                    height: 64,
                    borderRadius: 16,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          detailed.albumType.toUpperCase(),
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: p.accent,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          detailed.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: p.ink,
                          ),
                        ),
                        Text(
                          detailed.artistName,
                          style: TextStyle(fontSize: 12.5, color: p.muted),
                        ),
                      ],
                    ),
                  ),
                  if (detailed.tracks.isNotEmpty)
                    FilledButton.icon(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        controller.playTrack(
                          detailed.tracks.first,
                          newQueue: detailed.tracks,
                        );
                      },
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('Phát'),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              if (detailed.tracks.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'Album này chưa có bài hát nào.',
                    style: TextStyle(color: p.muted),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: detailed.tracks.length,
                    itemBuilder: (_, idx) {
                      final t = detailed.tracks[idx];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: DreamArtwork(
                          seed: t.id,
                          imageUrl: t.coverUrl,
                          width: 44,
                          height: 44,
                          borderRadius: 10,
                        ),
                        title: Text(
                          t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w700, color: p.ink),
                        ),
                        subtitle: Text(t.artistName, style: TextStyle(color: p.muted, fontSize: 12)),
                        trailing: Icon(Icons.play_circle_outline_rounded, color: p.accent),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          playOrOpenTrack(context, controller, t, newQueue: detailed.tracks);
                        },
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

  Future<void> _openArtistSheet(BuildContext context, DreamArtist artist) async {
    final detailed = await controller.fetchArtistDetail(artist.id) ?? artist;
    if (!context.mounted) return;
    final p = context.dream;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: p.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  DreamArtwork(
                    seed: detailed.id,
                    imageUrl: detailed.avatarUrl,
                    width: 60,
                    height: 60,
                    borderRadius: 30,
                    icon: Icons.person_rounded,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          detailed.name,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: p.ink,
                          ),
                        ),
                        Text(
                          '${detailed.topTracks.length} bài hát nổi bật',
                          style: TextStyle(fontSize: 12.5, color: p.muted),
                        ),
                      ],
                    ),
                  ),
                  OutlinedButton(
                    onPressed: () async {
                      Navigator.of(ctx).pop();
                      await controller.toggleFollowArtist(detailed.id, !detailed.isFollowing);
                    },
                    child: Text(detailed.isFollowing ? 'Bỏ theo dõi' : 'Theo dõi'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (detailed.topTracks.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    'Chưa có bài hát nổi bật của nghệ sĩ này.',
                    style: TextStyle(color: p.muted),
                  ),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 320),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: detailed.topTracks.length,
                    itemBuilder: (_, idx) {
                      final t = detailed.topTracks[idx];
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: DreamArtwork(
                          seed: t.id,
                          imageUrl: t.coverUrl,
                          width: 44,
                          height: 44,
                          borderRadius: 10,
                        ),
                        title: Text(
                          t.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.w700, color: p.ink),
                        ),
                        subtitle: Text(t.albumTitle, style: TextStyle(color: p.muted, fontSize: 12)),
                        trailing: Icon(Icons.play_arrow_rounded, color: p.accent),
                        onTap: () {
                          Navigator.of(ctx).pop();
                          playOrOpenTrack(context, controller, t, newQueue: detailed.topTracks);
                        },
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
              title: const Text('Xem chi tiết & sắp xếp bài hát'),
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
                key: Key('playlist_menu_edit_${playlist.id}'),
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Chỉnh sửa tên & mô tả'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _showEditPlaylistDialog(context, playlist);
                },
              ),
            if (isOwn)
              ListTile(
                key: Key('playlist_menu_delete_${playlist.id}'),
                leading: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent),
                title: const Text('Xóa playlist', style: TextStyle(color: Colors.redAccent)),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _confirmDeletePlaylist(context, playlist);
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

    final p = context.dream;
    final userId = controller.user?.id ?? 'usr_minhanh';
    final width = MediaQuery.sizeOf(context).width;
    final isWide = width >= 720;

    final filters = [
      ('all', 'Tất cả', null),
      ('playlist', 'Playlist', lib.playlists.length),
      ('uploads', 'Đã tải lên', controller.myUploadedTracks.length),
      ('album', 'Album', lib.albums.length),
      ('artist', 'Nghệ sĩ', lib.artists.length),
    ];

    final sortLabel = switch (controller.librarySort) {
      'alpha' => 'Tên A-Z',
      'track_count' => 'Nhiều bài nhất',
      _ => 'Gần đây',
    };

    final filteredPlaylists = lib.playlists
        .where((pl) => _matchesQuery('${pl.title} ${pl.description} ${pl.curator}'))
        .toList();
    final filteredUploads = controller.myUploadedTracks
        .where((t) => _matchesQuery('${t.title} ${t.artistName} ${t.albumTitle} ${t.genreSlug}'))
        .toList();
    final filteredAlbums = lib.albums
        .where((a) => _matchesQuery('${a.title} ${a.artistName}'))
        .toList();
    final filteredArtists = lib.artists
        .where((ar) => _matchesQuery(ar.name))
        .toList();

    final recentTracks = controller.recentlyPlayedTracks;
    final offlineVaultCount = controller.offlineEntries.length;
    final effectiveOfflineCount =
        offlineVaultCount > lib.downloadedCount ? offlineVaultCount : lib.downloadedCount;
    final offlineSizeLabel = _formatBytes(controller.offlineTotalBytes);
    final showBento = controller.libraryFilter == 'all' && _localQuery.trim().isEmpty;

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 165),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Sanctuary Editorial Header
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: p.surfaceGlass,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: p.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: DreamColors.orchid,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'KHÔNG GIAN ÂM NHẠC CÁ NHÂN',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: 0.6,
                                  color: p.muted,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Thư viện',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.0,
                          color: p.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${lib.playlists.length} playlist • ${controller.myUploadedTracks.length} bản thu • $offlineSizeLabel ngoại tuyến',
                        style: TextStyle(fontSize: 12.5, color: p.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: p.surfaceGlass,
                    shape: BoxShape.circle,
                    border: Border.all(color: p.border),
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
                    icon: Icon(Icons.upload_rounded, color: p.ink, size: 20),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    gradient: DreamColors.violetAccentGradient,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: DreamColors.violet.withValues(alpha: 0.35),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: IconButton(
                    key: const Key('create_playlist_btn'),
                    tooltip: 'Tạo playlist mới',
                    padding: EdgeInsets.zero,
                    onPressed: () => _showCreatePlaylistDialog(context),
                    icon: const Icon(Icons.add_rounded, color: Colors.white, size: 22),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // 2. Liquid Glass 0ms Instant Search Pill
            Container(
              decoration: BoxDecoration(
                color: p.surfaceGlass,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: p.border),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, size: 19, color: p.muted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      key: const Key('library_filter_input'),
                      controller: _searchCtrl,
                      onChanged: (v) => setState(() => _localQuery = v),
                      style: TextStyle(fontSize: 13.5, color: p.ink),
                      decoration: InputDecoration(
                        hintText: 'Lọc nhanh trong thư viện (không dấu)...',
                        hintStyle: TextStyle(fontSize: 13, color: p.muted),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(vertical: 11),
                      ),
                    ),
                  ),
                  if (_localQuery.isNotEmpty)
                    IconButton(
                      key: const Key('library_filter_clear_btn'),
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.close_rounded, size: 18, color: p.muted),
                      onPressed: () {
                        _searchCtrl.clear();
                        setState(() => _localQuery = '');
                      },
                    ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 3. Filter Pills with Counts
            SizedBox(
              height: 38,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: filters.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final (key, label, count) = filters[index];
                  final selected = controller.libraryFilter == key;
                  return ChoiceChip(
                    key: Key('library_tab_$key'),
                    label: Text(count == null ? label : '$label ($count)'),
                    selected: selected,
                    showCheckmark: false,
                    onSelected: (_) => controller.setLibraryFilter(key),
                    selectedColor: p.chipSelectedBg,
                    backgroundColor: p.surfaceGlass,
                    labelStyle: TextStyle(
                      color: selected ? p.chipSelectedFg : p.ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                    shape: const StadiumBorder(),
                    side: BorderSide(color: selected ? Colors.transparent : p.border),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),

            // 4. Asymmetric Prism Bento Sanctuary (Liked Hero + Offline Vault + Recently Played)
            if (showBento) ...[
              if (isWide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 7,
                      child: _LikedHeroSanctuaryCard(
                        likedCount: lib.likedCount,
                        onOpen: () => _openCollection(context, LibraryCollectionMode.liked),
                        onPlayNow: () => _playCollectionQuick(context, lib.likedTracks, shuffle: false),
                        onShuffle: () => _playCollectionQuick(context, lib.likedTracks, shuffle: true),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 5,
                      child: Column(
                        children: [
                          _OfflineVaultBentoCard(
                            count: effectiveOfflineCount,
                            sizeLabel: offlineSizeLabel,
                            totalBytes: controller.offlineTotalBytes,
                            onTap: () => _openCollection(context, LibraryCollectionMode.downloaded),
                          ),
                          const SizedBox(height: 12),
                          _RecentPulseBentoCard(
                            recentTracks: recentTracks,
                            onTap: () => _openCollection(context, LibraryCollectionMode.recent),
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              else ...[
                _LikedHeroSanctuaryCard(
                  likedCount: lib.likedCount,
                  onOpen: () => _openCollection(context, LibraryCollectionMode.liked),
                  onPlayNow: () => _playCollectionQuick(context, lib.likedTracks, shuffle: false),
                  onShuffle: () => _playCollectionQuick(context, lib.likedTracks, shuffle: true),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _OfflineVaultBentoCard(
                        count: effectiveOfflineCount,
                        sizeLabel: offlineSizeLabel,
                        totalBytes: controller.offlineTotalBytes,
                        onTap: () => _openCollection(context, LibraryCollectionMode.downloaded),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _RecentPulseBentoCard(
                        recentTracks: recentTracks,
                        onTap: () => _openCollection(context, LibraryCollectionMode.recent),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 22),
            ],

            // 5. Filtered Body
            if (controller.libraryFilter == 'artist') ...[
              Text(
                'Nghệ sĩ đang theo dõi',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: p.ink),
              ),
              const SizedBox(height: 12),
              if (filteredArtists.isEmpty)
                _SanctuaryEmptyCard(
                  icon: Icons.person_search_rounded,
                  title: 'Chưa có nghệ sĩ phù hợp',
                  subtitle: 'Khám phá nghệ sĩ yêu thích và bấm Theo dõi để lưu vào thư viện.',
                )
              else
                ...filteredArtists.map(
                  (artist) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Material(
                      color: p.surfaceGlass,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                        side: BorderSide(color: p.border),
                      ),
                      child: ListTile(
                        key: Key('library_artist_${artist.id}'),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                        onTap: () => _openArtistSheet(context, artist),
                        leading: DreamArtwork(
                          seed: artist.id,
                          imageUrl: artist.avatarUrl,
                          width: 50,
                          height: 50,
                          borderRadius: 25,
                          icon: Icons.person_rounded,
                        ),
                        title: Text(
                          artist.name,
                          style: TextStyle(fontWeight: FontWeight.w700, color: p.ink),
                        ),
                        subtitle: Text(
                          'Nghệ sĩ • Bấm để xem bài hát nổi bật',
                          style: TextStyle(color: p.muted, fontSize: 12),
                        ),
                        trailing: TextButton(
                          onPressed: () => controller.unfollowArtist(artist.id),
                          child: const Text('Bỏ theo dõi'),
                        ),
                      ),
                    ),
                  ),
                ),
            ] else if (controller.libraryFilter == 'album') ...[
              Text(
                'Album tuyển chọn',
                style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: p.ink),
              ),
              const SizedBox(height: 12),
              if (filteredAlbums.isEmpty)
                _SanctuaryEmptyCard(
                  icon: Icons.album_outlined,
                  title: 'Chưa có album nào',
                  subtitle: 'Các album bạn yêu thích và bài tải lên sẽ xuất hiện tại đây.',
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: filteredAlbums.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: isWide ? 4 : 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.82,
                  ),
                  itemBuilder: (_, idx) {
                    final album = filteredAlbums[idx];
                    return InkWell(
                      key: Key('library_album_${album.id}'),
                      borderRadius: BorderRadius.circular(20),
                      onTap: () => _openAlbumSheet(context, album),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: p.surfaceGlass,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: p.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  DreamArtwork(
                                    seed: album.id,
                                    imageUrl: album.coverUrl,
                                    width: double.infinity,
                                    height: double.infinity,
                                    borderRadius: 14,
                                  ),
                                  Positioned(
                                    right: 8,
                                    bottom: 8,
                                    child: Container(
                                      width: 32,
                                      height: 32,
                                      decoration: const BoxDecoration(
                                        color: Colors.white,
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Icon(
                                        Icons.play_arrow_rounded,
                                        color: DreamColors.violetDeep,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              album.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                fontSize: 13.5,
                                color: p.ink,
                              ),
                            ),
                            Text(
                              '${album.artistName} • ${album.albumType.toUpperCase()}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(color: p.muted, fontSize: 11.5),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
            ] else ...[
              // PLAYLISTS SECTION (Vinyl Sleeve Shelf OR Compact Editorial List)
              if (controller.libraryFilter == 'all' || controller.libraryFilter == 'playlist') ...[
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Kệ Playlist của bạn',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: p.ink,
                            ),
                          ),
                          Text(
                            'Bấm vào bìa đĩa để mở chi tiết & sắp xếp bài',
                            style: TextStyle(fontSize: 11.5, color: p.muted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    InkWell(
                      onTap: controller.cycleLibrarySort,
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: p.surfaceGlass,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: p.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.swap_vert_rounded, size: 15, color: p.muted),
                            const SizedBox(width: 4),
                            Text(
                              sortLabel,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: p.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    InkWell(
                      key: const Key('library_view_toggle_btn'),
                      onTap: controller.toggleLibraryLayout,
                      borderRadius: BorderRadius.circular(999),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: p.surfaceGlass,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: p.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              controller.libraryVinylGrid
                                  ? Icons.album_rounded
                                  : Icons.view_list_rounded,
                              size: 15,
                              color: p.accent,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              controller.libraryVinylGrid ? 'Kệ đĩa' : 'Danh sách',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: p.ink,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (filteredPlaylists.isEmpty)
                  _SanctuaryEmptyCard(
                    icon: Icons.album_outlined,
                    title: _localQuery.isNotEmpty
                        ? 'Không tìm thấy playlist phù hợp'
                        : 'Bạn chưa có playlist nào',
                    subtitle: 'Tạo playlist cá nhân để gom những bài hát đúng tâm trạng của bạn.',
                    actionLabel: 'Tạo playlist ngay',
                    onAction: () => _showCreatePlaylistDialog(context),
                  )
                else if (controller.libraryVinylGrid)
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: filteredPlaylists.length,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: width >= 1020
                          ? 3
                          : width >= 620
                              ? 2
                              : 1,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      mainAxisExtent: 192,
                    ),
                    itemBuilder: (ctx, idx) {
                      final playlist = filteredPlaylists[idx];
                      final isOwn = !playlist.isEditorial &&
                          (playlist.ownerId == userId || playlist.ownerId.isEmpty);
                      return _VinylPlaylistSleeveCard(
                        key: Key('playlist_row_${playlist.id}'),
                        playlist: playlist,
                        isOwn: isOwn,
                        onOpen: () => _openPlaylistDetail(context, playlist.id),
                        onPlay: () => controller.playPlaylistById(playlist.id),
                        onEdit: isOwn ? () => _showEditPlaylistDialog(context, playlist) : null,
                        onDelete: isOwn ? () => _confirmDeletePlaylist(context, playlist) : null,
                        onMenu: () => _showPlaylistMenu(context, playlist),
                      );
                    },
                  )
                else
                  ...filteredPlaylists.map((playlist) {
                    final isOwn = !playlist.isEditorial &&
                        (playlist.ownerId == userId || playlist.ownerId.isEmpty);
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: p.surfaceGlass,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                          side: BorderSide(color: p.border),
                        ),
                        child: InkWell(
                          key: Key('playlist_row_${playlist.id}'),
                          borderRadius: BorderRadius.circular(18),
                          onTap: () => _openPlaylistDetail(context, playlist.id),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            child: Row(
                              children: [
                                DreamArtwork(
                                  seed: playlist.id,
                                  imageUrl: playlist.coverUrl,
                                  width: 52,
                                  height: 52,
                                  borderRadius: 13,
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
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w700,
                                          color: p.ink,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Row(
                                        children: [
                                          if (playlist.isDownloaded) ...[
                                            Icon(
                                              Icons.arrow_circle_down_rounded,
                                              size: 14,
                                              color: p.accent,
                                            ),
                                            const SizedBox(width: 4),
                                          ],
                                          Expanded(
                                            child: Text(
                                              '${playlist.trackCount} bài hát • ${playlist.isPublic ? "Công khai" : "Riêng tư"}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(fontSize: 12, color: p.muted),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Phát ngay',
                                  onPressed: () => controller.playPlaylistById(playlist.id),
                                  icon: Icon(Icons.play_circle_fill_rounded, color: p.accent, size: 28),
                                ),
                                if (isOwn)
                                  IconButton(
                                    tooltip: 'Chỉnh sửa playlist',
                                    icon: Icon(Icons.edit_outlined, size: 19, color: p.ink),
                                    onPressed: () => _showEditPlaylistDialog(context, playlist),
                                  ),
                                IconButton(
                                  key: Key('playlist_menu_${playlist.id}'),
                                  icon: Icon(Icons.more_horiz_rounded, color: p.muted),
                                  onPressed: () => _showPlaylistMenu(context, playlist),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                const SizedBox(height: 22),
              ],

              // UPLOADED TRACKS SECTION (Personal Studio Rack — Full CRUD)
              if (controller.libraryFilter == 'all' || controller.libraryFilter == 'uploads') ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Phòng thu của bạn',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w800,
                              color: p.ink,
                            ),
                          ),
                          Text(
                            'Nhạc bạn tải lên • Sửa thông tin, đổi ảnh bìa & quản lý',
                            style: TextStyle(fontSize: 11.5, color: p.muted),
                          ),
                        ],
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
                const SizedBox(height: 10),
                if (filteredUploads.isEmpty)
                  _SanctuaryEmptyCard(
                    icon: Icons.graphic_eq_rounded,
                    title: _localQuery.isNotEmpty
                        ? 'Không có bản thu khớp từ khóa'
                        : 'Bạn chưa tải lên bài hát nào',
                    subtitle: 'Tải lên file MP3, WAV, M4A, FLAC (tối đa 100 MB) để nghe mọi lúc.',
                    actionLabel: 'Tải bài hát đầu tiên',
                    onAction: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => UploadTrackScreen(controller: controller),
                        ),
                      );
                    },
                  )
                else
                  ...filteredUploads.map((track) {
                    final isOffline = controller.isTrackStoredOffline(track.id) || track.isDownloaded;
                    final sizeStr = track.fileSizeBytes > 0
                        ? ' • ${_formatBytes(track.fileSizeBytes)}'
                        : '';
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Material(
                        color: p.surfaceGlass,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(18),
                          side: BorderSide(color: p.border),
                        ),
                        child: ListTile(
                          key: Key('uploaded_track_${track.id}'),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          leading: Stack(
                            clipBehavior: Clip.none,
                            children: [
                              DreamArtwork(
                                seed: track.id,
                                imageUrl: track.coverUrl,
                                width: 48,
                                height: 48,
                                borderRadius: 12,
                              ),
                              if (isOffline)
                                Positioned(
                                  right: -3,
                                  bottom: -3,
                                  child: Container(
                                    width: 17,
                                    height: 17,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFF06B6D4),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(
                                      Icons.download_done_rounded,
                                      size: 11,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          title: Text(
                            track.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontWeight: FontWeight.w700, color: p.ink),
                          ),
                          subtitle: Text(
                            '${track.artistName} • ${track.visibility == "public" ? "Công khai" : "Riêng tư"}$sizeStr',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: p.muted),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                key: Key('edit_track_${track.id}'),
                                tooltip: 'Chỉnh sửa thông tin & ảnh bìa',
                                icon: Icon(Icons.edit_outlined, size: 19, color: p.ink),
                                onPressed: () => _showEditUploadedTrackDialog(context, track),
                              ),
                              IconButton(
                                tooltip: track.visibility == 'public'
                                    ? 'Chuyển sang Riêng tư'
                                    : 'Chuyển sang Công khai',
                                icon: Icon(
                                  track.visibility == 'public'
                                      ? Icons.public_rounded
                                      : Icons.lock_outline_rounded,
                                  size: 19,
                                  color: track.visibility == 'public' ? p.accent : p.muted,
                                ),
                                onPressed: () => controller.toggleTrackVisibility(track),
                              ),
                              IconButton(
                                key: Key('download_file_${track.id}'),
                                tooltip: 'Tải file về máy',
                                icon: Icon(Icons.download_rounded, size: 19, color: p.ink),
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
                                icon: const Icon(
                                  Icons.delete_outline_rounded,
                                  size: 19,
                                  color: Colors.redAccent,
                                ),
                                onPressed: () => _confirmDeleteUploadedTrack(context, track),
                              ),
                            ],
                          ),
                          onTap: () => playOrOpenTrack(
                            context,
                            controller,
                            track,
                            newQueue: filteredUploads,
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _playCollectionQuick(
    BuildContext context,
    List<DreamTrack> tracks, {
    required bool shuffle,
  }) async {
    var source = tracks;
    if (source.isEmpty) {
      try {
        source = await controller.fetchLikedTracks();
      } catch (_) {}
    }
    if (source.isEmpty) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Chưa có bài hát yêu thích nào để phát.')),
      );
      return;
    }
    final list = [...source];
    if (shuffle) list.shuffle();
    await controller.playTrack(list.first, newQueue: list);
  }
}

class _LikedHeroSanctuaryCard extends StatelessWidget {
  const _LikedHeroSanctuaryCard({
    required this.likedCount,
    required this.onOpen,
    required this.onPlayNow,
    required this.onShuffle,
  });

  final int likedCount;
  final VoidCallback onOpen;
  final VoidCallback onPlayNow;
  final VoidCallback onShuffle;

  @override
  Widget build(BuildContext context) {
    return Material(
      key: const Key('library_liked_card'),
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(26),
      child: Ink(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFF4C1D95), Color(0xFF7C3AED), Color(0xFFC026D3)],
          ),
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
          boxShadow: [
            BoxShadow(
              color: DreamColors.violet.withValues(alpha: 0.32),
              blurRadius: 22,
              offset: const Offset(0, 10),
            ),
          ],
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(26),
          onTap: onOpen,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: Stack(
              children: [
                // Decorative Vinyl Record Artwork (static, smooth & test-safe)
                Positioned(
                  right: -34,
                  bottom: -34,
                  child: IgnorePointer(
                    child: Container(
                      width: 148,
                      height: 148,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF0E081B).withValues(alpha: 0.45),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.18),
                          width: 2,
                        ),
                      ),
                      child: Center(
                        child: Container(
                          width: 104,
                          height: 104,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.12),
                            ),
                          ),
                          child: Center(
                            child: Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: const LinearGradient(
                                  colors: [Color(0xFFF472B6), Color(0xFF7C3AED)],
                                ),
                                border: Border.all(color: Colors.white70, width: 2),
                              ),
                              child: Center(
                                child: Container(
                                  width: 10,
                                  height: 10,
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(15),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.favorite_rounded, color: Colors.white, size: 13),
                                SizedBox(width: 5),
                                Text(
                                  'Bộ sưu tập yêu thích',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const Spacer(),
                          Icon(
                            Icons.north_east_rounded,
                            color: Colors.white.withValues(alpha: 0.8),
                            size: 18,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Đã yêu thích',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$likedCount giai điệu bạn đã thả tim',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.84),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ElevatedButton.icon(
                            onPressed: onPlayNow,
                            icon: const Icon(Icons.play_arrow_rounded, size: 18),
                            label: const Text(
                              'Phát ngay',
                              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: DreamColors.violetDeep,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              shape: const StadiumBorder(),
                              elevation: 0,
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: onShuffle,
                            icon: const Icon(Icons.shuffle_rounded, size: 16),
                            label: const Text(
                              'Trộn bài',
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: BorderSide(color: Colors.white.withValues(alpha: 0.35)),
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              shape: const StadiumBorder(),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _OfflineVaultBentoCard extends StatelessWidget {
  const _OfflineVaultBentoCard({
    required this.count,
    required this.sizeLabel,
    required this.totalBytes,
    required this.onTap,
  });

  final int count;
  final String sizeLabel;
  final int totalBytes;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    final progress = (totalBytes / (50 * 1024 * 1024)).clamp(0.06, 1.0);
    return Material(
      key: const Key('library_downloaded_card'),
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      child: Ink(
        decoration: BoxDecoration(
          color: p.surfaceGlass,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: p.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFF06B6D4), Color(0xFF6366F1)],
                        ),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: const Icon(Icons.download_done_rounded, color: Colors.white, size: 18),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: p.surfaceSoft,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: p.border),
                      ),
                      child: Text(
                        sizeLabel,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: p.ink,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Kho Ngoại tuyến',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: p.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$count bài hát • Nghe không mạng',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: p.muted),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: count == 0 ? 0.0 : progress,
                    minHeight: 4,
                    backgroundColor: p.border,
                    valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF38BDF8)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentPulseBentoCard extends StatelessWidget {
  const _RecentPulseBentoCard({
    required this.recentTracks,
    required this.onTap,
  });

  final List<DreamTrack> recentTracks;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    final preview = recentTracks.take(3).toList();
    return Material(
      key: const Key('library_recent_card'),
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(22),
      child: Ink(
        decoration: BoxDecoration(
          color: p.surfaceGlass,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: p.border),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    if (preview.isEmpty)
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: p.accentSoft,
                          borderRadius: BorderRadius.circular(11),
                        ),
                        child: Icon(Icons.history_rounded, color: p.accent, size: 18),
                      )
                    else
                      SizedBox(
                        width: 34 + (preview.length - 1) * 18.0,
                        height: 34,
                        child: Stack(
                          children: [
                            for (var i = 0; i < preview.length; i++)
                              Positioned(
                                left: i * 18.0,
                                child: Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(9),
                                    border: Border.all(color: p.surface, width: 1.5),
                                  ),
                                  child: DreamArtwork(
                                    seed: preview[i].id,
                                    imageUrl: preview[i].coverUrl,
                                    width: 31,
                                    height: 31,
                                    borderRadius: 8,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    const Spacer(),
                    Icon(Icons.north_east_rounded, size: 16, color: p.muted),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'Nghe gần đây',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: p.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  preview.isNotEmpty
                      ? 'Vừa nghe: ${preview.first.title}'
                      : 'Lịch sử phát của bạn',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: p.muted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _VinylPlaylistSleeveCard extends StatefulWidget {
  const _VinylPlaylistSleeveCard({
    super.key,
    required this.playlist,
    required this.isOwn,
    required this.onOpen,
    required this.onPlay,
    required this.onMenu,
    this.onEdit,
    this.onDelete,
  });

  final DreamPlaylist playlist;
  final bool isOwn;
  final VoidCallback onOpen;
  final VoidCallback onPlay;
  final VoidCallback onMenu;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  State<_VinylPlaylistSleeveCard> createState() => _VinylPlaylistSleeveCardState();
}

class _VinylPlaylistSleeveCardState extends State<_VinylPlaylistSleeveCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    final pl = widget.playlist;
    return MouseRegion(
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(24),
        child: Ink(
          decoration: BoxDecoration(
            color: p.surfaceGlass,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: _hovered ? p.accent.withValues(alpha: 0.6) : p.border,
            ),
            boxShadow: [
              BoxShadow(
                color: p.glowShadow,
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(24),
            onTap: widget.onOpen,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Vinyl Sleeve + Sliding Vinyl Record
                      SizedBox(
                        width: 140,
                        height: 102,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            AnimatedPositioned(
                              duration: const Duration(milliseconds: 240),
                              curve: Curves.easeOutCubic,
                              left: _hovered ? 52 : 38,
                              top: 6,
                              child: Container(
                                width: 90,
                                height: 90,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: const Color(0xFF100A1F),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.2),
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x55000000),
                                      blurRadius: 10,
                                      offset: Offset(2, 4),
                                    ),
                                  ],
                                ),
                                child: Center(
                                  child: Container(
                                    width: 62,
                                    height: 62,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white.withValues(alpha: 0.12),
                                      ),
                                    ),
                                    child: Center(
                                      child: Container(
                                        width: 28,
                                        height: 28,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: DreamColors.violetAccentGradient,
                                          border: Border.all(color: Colors.white70, width: 1.5),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 0,
                              top: 0,
                              child: SizedBox(
                                width: 102,
                                height: 102,
                                child: Stack(
                                  children: [
                                    DreamArtwork(
                                      seed: pl.id,
                                      imageUrl: pl.coverUrl,
                                      width: 102,
                                      height: 102,
                                      borderRadius: 18,
                                    ),
                                    Positioned(
                                      right: 6,
                                      bottom: 6,
                                      child: Material(
                                        color: Colors.white,
                                        shape: const CircleBorder(),
                                        elevation: 3,
                                        child: InkWell(
                                          customBorder: const CircleBorder(),
                                          onTap: widget.onPlay,
                                          child: const Padding(
                                            padding: EdgeInsets.all(6),
                                            child: Icon(
                                              Icons.play_arrow_rounded,
                                              size: 18,
                                              color: DreamColors.violetDeep,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Spacer(),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: p.surfaceSoft,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: p.border),
                            ),
                            child: Text(
                              pl.isPublic ? 'Công khai' : 'Riêng tư',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: p.muted,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (widget.onEdit != null)
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Sửa playlist',
                                  icon: Icon(Icons.edit_outlined, size: 18, color: p.ink),
                                  onPressed: widget.onEdit,
                                ),
                              if (widget.onDelete != null)
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: 'Xóa playlist',
                                  icon: const Icon(
                                    Icons.delete_outline_rounded,
                                    size: 18,
                                    color: Colors.redAccent,
                                  ),
                                  onPressed: widget.onDelete,
                                ),
                              IconButton(
                                key: Key('playlist_menu_${pl.id}'),
                                visualDensity: VisualDensity.compact,
                                tooltip: 'Tùy chọn',
                                icon: Icon(Icons.more_horiz_rounded, size: 19, color: p.muted),
                                onPressed: widget.onMenu,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    pl.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w800,
                      color: p.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      if (pl.isDownloaded) ...[
                        Icon(Icons.arrow_circle_down_rounded, size: 13, color: p.accent),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: Text(
                          '${pl.trackCount} bài hát • ${pl.description.isNotEmpty ? pl.description : pl.curator}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: p.muted),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SanctuaryEmptyCard extends StatelessWidget {
  const _SanctuaryEmptyCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        color: p.surfaceGlass,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: p.border),
      ),
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: p.accentSoft,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: p.accent, size: 24),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: p.ink),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: p.muted),
          ),
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: onAction,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
  }
}

class _CreatePlaylistDialog extends StatefulWidget {
  const _CreatePlaylistDialog();

  @override
  State<_CreatePlaylistDialog> createState() => _CreatePlaylistDialogState();
}

class _CreatePlaylistDialogState extends State<_CreatePlaylistDialog> {
  final _titleCtrl = TextEditingController();
  final _descCtrl = TextEditingController();
  bool _isPublic = false;

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tạo playlist mới'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('create_playlist_input'),
              controller: _titleCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Tên playlist',
                hintText: 'Ví dụ: Đêm mưa Hà Nội',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('create_playlist_desc_input'),
              controller: _descCtrl,
              decoration: const InputDecoration(
                labelText: 'Mô tả ngắn (tùy chọn)',
                hintText: 'Giai điệu indie chill cho buổi tối...',
              ),
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Playlist công khai', style: TextStyle(fontSize: 13.5)),
              subtitle: const Text(
                'Cho phép chia sẻ trong phòng nghe chung',
                style: TextStyle(fontSize: 11.5),
              ),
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
          key: const Key('create_playlist_confirm'),
          onPressed: () {
            final title = _titleCtrl.text.trim();
            if (title.isEmpty) return;
            Navigator.of(context).pop((
              title: title,
              description: _descCtrl.text.trim(),
              isPublic: _isPublic,
            ));
          },
          child: const Text('Tạo'),
        ),
      ],
    );
  }
}

class _EditPlaylistFromLibraryDialog extends StatefulWidget {
  const _EditPlaylistFromLibraryDialog({required this.playlist});

  final DreamPlaylist playlist;

  @override
  State<_EditPlaylistFromLibraryDialog> createState() => _EditPlaylistFromLibraryDialogState();
}

class _EditPlaylistFromLibraryDialogState extends State<_EditPlaylistFromLibraryDialog> {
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
              key: const Key('library_edit_playlist_title_input'),
              controller: _titleCtrl,
              decoration: const InputDecoration(labelText: 'Tên playlist'),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('library_edit_playlist_desc_input'),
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
          key: const Key('library_edit_playlist_save_btn'),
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

class _EditUploadedTrackDialog extends StatefulWidget {
  const _EditUploadedTrackDialog({required this.track});

  final DreamTrack track;

  @override
  State<_EditUploadedTrackDialog> createState() => _EditUploadedTrackDialogState();
}

class _EditUploadedTrackDialogState extends State<_EditUploadedTrackDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _artistCtrl;
  late final TextEditingController _albumCtrl;
  late String _genreSlug;
  late String _visibility;
  Uint8List? _coverBytes;
  String? _coverFilename;

  static const _genres = [
    ('indie-viet', 'Indie Việt'),
    ('rnb-soul', 'R&B / Soul'),
    ('v-pop', 'V-Pop'),
    ('chill-lofi', 'Chill / Lo-fi'),
  ];

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.track.title);
    _artistCtrl = TextEditingController(text: widget.track.artistName);
    _albumCtrl = TextEditingController(text: widget.track.albumTitle);
    _genreSlug = _genres.any((g) => g.$1 == widget.track.genreSlug)
        ? widget.track.genreSlug
        : 'indie-viet';
    _visibility = widget.track.visibility == 'private' ? 'private' : 'public';
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _artistCtrl.dispose();
    _albumCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickCover() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
      withData: true,
    );
    if (res == null || res.files.isEmpty) return;
    final picked = res.files.first;
    final bytes = picked.bytes;
    if (bytes == null || bytes.isEmpty || bytes.length > 5 * 1024 * 1024) return;
    if (mounted) {
      setState(() {
        _coverBytes = bytes;
        _coverFilename = picked.name;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Chỉnh sửa bài hát'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 52,
                    height: 52,
                    child: _coverBytes != null
                        ? Image.memory(_coverBytes!, fit: BoxFit.cover)
                        : DreamArtwork(
                            seed: widget.track.id,
                            imageUrl: widget.track.coverUrl,
                            width: 52,
                            height: 52,
                            borderRadius: 12,
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _pickCover,
                    icon: const Icon(Icons.add_photo_alternate_outlined, size: 18),
                    label: Text(
                      _coverFilename ?? 'Đổi ảnh bìa',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('edit_track_title_input'),
              controller: _titleCtrl,
              decoration: const InputDecoration(labelText: 'Tên bài hát'),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('edit_track_artist_input'),
              controller: _artistCtrl,
              decoration: const InputDecoration(labelText: 'Nghệ sĩ'),
            ),
            const SizedBox(height: 8),
            TextField(
              key: const Key('edit_track_album_input'),
              controller: _albumCtrl,
              decoration: const InputDecoration(labelText: 'Album'),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _genreSlug,
              decoration: const InputDecoration(labelText: 'Thể loại'),
              items: _genres
                  .map((g) => DropdownMenuItem(value: g.$1, child: Text(g.$2)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _genreSlug = v);
              },
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Công khai (Public)', style: TextStyle(fontSize: 13.5)),
              value: _visibility == 'public',
              onChanged: (v) => setState(() => _visibility = v ? 'public' : 'private'),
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
          key: const Key('edit_track_save_btn'),
          onPressed: () {
            final title = _titleCtrl.text.trim();
            if (title.isEmpty) return;
            Navigator.of(context).pop((
              title: title,
              artistName: _artistCtrl.text.trim().isEmpty
                  ? widget.track.artistName
                  : _artistCtrl.text.trim(),
              albumTitle: _albumCtrl.text.trim(),
              genreSlug: _genreSlug,
              visibility: _visibility,
              coverBytes: _coverBytes,
              coverFilename: _coverFilename,
            ));
          },
          child: const Text('Lưu cập nhật'),
        ),
      ],
    );
  }
}
