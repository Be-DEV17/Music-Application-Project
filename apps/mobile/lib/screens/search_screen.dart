import 'package:material_ui/material_ui.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_artwork.dart';
import '../widgets/dream_smooth_background.dart';
import '../widgets/spotify_embed_sheet.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key, required this.controller});

  final DreamAppController controller;

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final TextEditingController _textController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _syncControllerText();
  }

  @override
  void didUpdateWidget(covariant SearchScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncControllerText();
  }

  void _syncControllerText() {
    final q = widget.controller.searchQuery;
    if (q.isEmpty && _textController.text.isNotEmpty) {
      _textController.clear();
    }
  }

  @override
  void dispose() {
    _textController.dispose();
    super.dispose();
  }

  Future<void> _openRecognizeDialog() async {
    final track = await widget.controller.recognizeMelody();
    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Đã nhận diện giai điệu'),
        content: Text(
          track != null
              ? '${track.title} — ${track.artistName}'
              : 'Chưa nhận diện được giai điệu phù hợp.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Đóng'),
          ),
          if (track != null)
            FilledButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                widget.controller.playTrack(track);
              },
              child: const Text('Phát ngay'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final p = context.dream;
    final hasQuery = c.searchQuery.trim().isNotEmpty;

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 165),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Tìm kiếm',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.0,
                          color: p.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Tìm giai điệu dành cho bạn.',
                        style: TextStyle(fontSize: 13.5, color: p.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Dream',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: p.ink,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            DreamGlassCard(
              borderRadius: 20,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Row(
                children: [
                  Icon(Icons.search_rounded, color: p.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      key: const Key('search_input_field'),
                      controller: _textController,
                      onChanged: c.updateSearch,
                      style: TextStyle(color: p.ink),
                      decoration: InputDecoration(
                        hintText: 'Bài hát, nghệ sĩ, playlist...',
                        hintStyle: TextStyle(color: p.muted, fontSize: 14),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  if (hasQuery)
                    IconButton(
                      key: const Key('search_clear_btn'),
                      tooltip: 'Xóa tìm kiếm',
                      icon: Icon(Icons.close_rounded, color: p.muted),
                      onPressed: () {
                        _textController.clear();
                        c.updateSearch('');
                      },
                    ),
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      gradient: DreamColors.violetAccentGradient,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: IconButton(
                      padding: EdgeInsets.zero,
                      tooltip: 'Nhận diện giai điệu',
                      icon: const Icon(
                        Icons.mic_none_rounded,
                        color: Colors.white,
                        size: 19,
                      ),
                      onPressed: _openRecognizeDialog,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (hasQuery) ...[
              Text(
                'Kết quả tìm kiếm',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.ink),
              ),
              const SizedBox(height: 10),
              if (c.searchTracks.isEmpty &&
                  c.searchPlaylists.isEmpty &&
                  c.chartSearchTracks.isEmpty &&
                  c.audiusSearchTracks.isEmpty &&
                  c.spotifySearchTracks.isEmpty &&
                  c.globalSearchTracks.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text('Không tìm thấy kết quả phù hợp.', style: TextStyle(color: p.muted)),
                ),
              ...c.searchTracks.map(
                (t) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: DreamArtwork(seed: t.id, imageUrl: t.coverUrl, width: 48, height: 48, borderRadius: 10),
                  title: Text(t.title, style: TextStyle(fontWeight: FontWeight.w700, color: p.ink)),
                  subtitle: Text('${t.artistName} • Bài hát của bạn', style: TextStyle(color: p.muted)),
                  onTap: () => playOrOpenTrack(context, c, t),
                ),
              ),
              if (c.chartSearchTracks.isNotEmpty) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Icon(Icons.trending_up_rounded, color: p.accent, size: 18),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Thịnh hành V-Pop / Quốc tế (Nghe thử HD)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: p.ink,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ...c.chartSearchTracks.map(
                  (t) => ListTile(
                    key: Key('chart_search_${t.id}'),
                    contentPadding: EdgeInsets.zero,
                    leading: DreamArtwork(
                      seed: t.id,
                      imageUrl: t.coverUrl,
                      width: 48,
                      height: 48,
                      borderRadius: 10,
                    ),
                    title: Text(
                      t.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w700, color: p.ink),
                    ),
                    subtitle: Text(
                      '${t.artistName} • ${t.sourceType == 'itunes' ? 'iTunes 30s' : 'Deezer 30s'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.muted),
                    ),
                    trailing: Icon(
                      Icons.play_circle_fill_rounded,
                      color: p.accent,
                      size: 28,
                    ),
                    onTap: () => playOrOpenTrack(
                      context,
                      c,
                      t,
                      newQueue: c.chartSearchTracks,
                    ),
                  ),
                ),
              ],
              if (c.audiusSearchTracks.isNotEmpty) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Icon(
                      Icons.audiotrack_rounded,
                      color: Color(0xFFCC0FE0),
                      size: 18,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Audius (Nghe trọn bài Miễn phí)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: p.ink,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ...c.audiusSearchTracks.map(
                  (t) => ListTile(
                    key: Key('audius_search_${t.id}'),
                    contentPadding: EdgeInsets.zero,
                    leading: DreamArtwork(
                      seed: t.id,
                      imageUrl: t.coverUrl,
                      width: 48,
                      height: 48,
                      borderRadius: 10,
                    ),
                    title: Text(
                      t.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w700, color: p.ink),
                    ),
                    subtitle: Text(
                      '${t.artistName} • Full Track Audius',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.muted),
                    ),
                    trailing: const Icon(
                      Icons.play_circle_fill_rounded,
                      color: Color(0xFFCC0FE0),
                      size: 28,
                    ),
                    onTap: () => playOrOpenTrack(
                      context,
                      c,
                      t,
                      newQueue: c.audiusSearchTracks,
                    ),
                  ),
                ),
              ],
              if (c.spotifySearchTracks.isNotEmpty) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Icon(
                      Icons.graphic_eq_rounded,
                      color: Color(0xFF1DB954),
                      size: 18,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Spotify (Đồng bộ CSDL)',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: p.ink,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ...c.spotifySearchTracks.map(
                  (t) => ListTile(
                    key: Key('spotify_search_${t.id}'),
                    contentPadding: EdgeInsets.zero,
                    leading: DreamArtwork(
                      seed: t.id,
                      imageUrl: t.coverUrl,
                      width: 48,
                      height: 48,
                      borderRadius: 10,
                    ),
                    title: Text(
                      t.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w700, color: p.ink),
                    ),
                    subtitle: Text(
                      '${t.artistName} • Spotify',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.muted),
                    ),
                    trailing: const Icon(
                      Icons.play_circle_fill_rounded,
                      color: Color(0xFF1DB954),
                      size: 28,
                    ),
                    onTap: () => playOrOpenTrack(
                      context,
                      c,
                      t,
                      newQueue: c.spotifySearchTracks,
                    ),
                  ),
                ),
              ],
              if (c.globalSearchTracks.isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Kho toàn cầu (Jamendo CC)',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: p.ink),
                ),
                const SizedBox(height: 6),
                ...c.globalSearchTracks.map(
                  (t) => ListTile(
                    key: Key('global_search_${t.id}'),
                    contentPadding: EdgeInsets.zero,
                    leading: DreamArtwork(seed: t.id, imageUrl: t.coverUrl, width: 48, height: 48, borderRadius: 10),
                    title: Text(t.title, style: TextStyle(fontWeight: FontWeight.w700, color: p.ink)),
                    subtitle: Text('${t.artistName} • Full Track CC', style: TextStyle(color: p.muted)),
                    onTap: () => playOrOpenTrack(
                      context,
                      c,
                      t,
                      newQueue: c.globalSearchTracks,
                    ),
                  ),
                ),
              ],
              ...c.searchPlaylists.map(
                (pl) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: DreamArtwork(seed: pl.id, imageUrl: pl.coverUrl, width: 48, height: 48, borderRadius: 10),
                  title: Text(pl.title, style: TextStyle(fontWeight: FontWeight.w700, color: p.ink)),
                  subtitle: Text('Playlist • ${pl.curator}', style: TextStyle(color: p.muted)),
                  onTap: () => c.playPlaylistById(pl.id),
                ),
              ),
            ] else ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Tìm kiếm gần đây',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: p.ink,
                    ),
                  ),
                  if (c.recentSearches.isNotEmpty)
                    GestureDetector(
                      onTap: c.clearAllRecentSearch,
                      child: Text(
                        'Xóa tất cả',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: p.muted,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              ...c.recentSearches.map(
                (item) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    children: [
                      DreamArtwork(
                        seed: item.targetId,
                        imageUrl: item.coverUrl,
                        width: 46,
                        height: 46,
                        borderRadius: 10,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: p.ink),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              item.subtitle,
                              style: TextStyle(fontSize: 12, color: p.muted),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => c.deleteRecentSearch(item.id),
                        icon: Icon(Icons.close_rounded, size: 18, color: p.muted),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Khám phá theo gu',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: p.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    key: const Key('toggle_search_categories_btn'),
                    onPressed: c.toggleHideSearchCategories,
                    style: TextButton.styleFrom(
                      foregroundColor: p.muted,
                      backgroundColor: p.surfaceGlass,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      shape: StadiumBorder(
                        side: BorderSide(color: p.border),
                      ),
                      minimumSize: Size.zero,
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    ),
                    icon: Icon(
                      c.hideSearchCategories
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 15,
                    ),
                    label: Text(
                      c.hideSearchCategories ? 'Hiện danh mục' : 'Ẩn danh mục',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AnimatedCrossFade(
                duration: const Duration(milliseconds: 240),
                sizeCurve: Curves.easeOutCubic,
                crossFadeState: c.hideSearchCategories
                    ? CrossFadeState.showSecond
                    : CrossFadeState.showFirst,
                secondChild: const SizedBox.shrink(),
                firstChild: GridView.builder(
                  key: const Key('search_categories_grid'),
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: c.genres.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 1.55,
                  ),
                  itemBuilder: (context, index) {
                    final genre = c.genres[index];
                    const violetPalettes = [
                      [Color(0xFF6D28D9), Color(0xFFA78BFA)],
                      [Color(0xFF7E22CE), Color(0xFFD946EF)],
                      [Color(0xFF4338CA), Color(0xFF818CF8)],
                      [Color(0xFF581C87), Color(0xFFC084FC)],
                      [Color(0xFF6B21A8), Color(0xFFE879F9)],
                      [Color(0xFF3730A3), Color(0xFFA855F7)],
                    ];
                    final pair = violetPalettes[index % violetPalettes.length];
                    final cardAlpha = c.isWallpaperActive
                        ? (c.wallpaperGlass + 0.12).clamp(0.18, 0.92)
                        : 1.0;
                    final displayColors = c.isWallpaperActive
                        ? pair
                            .map((col) => col.withValues(alpha: cardAlpha))
                            .toList()
                        : pair;
                    return GestureDetector(
                      onTap: () {
                        _textController.text = genre.name;
                        c.updateSearch(genre.slug);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: displayColors,
                          ),
                          borderRadius: BorderRadius.circular(20),
                          border: c.isWallpaperActive
                              ? Border.all(color: p.border)
                              : null,
                          boxShadow: [
                            BoxShadow(
                              color: pair.first.withValues(
                                alpha: c.isWallpaperActive ? 0.14 : 0.24,
                              ),
                              blurRadius: 14,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    genre.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 15.5,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                                const Icon(
                                  Icons.north_east_rounded,
                                  size: 16,
                                  color: Colors.white,
                                ),
                              ],
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    genre.subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: Colors.white.withValues(alpha: 0.82),
                                    ),
                                  ),
                                ),
                                Text(
                                  genre.indexLabel,
                                  style: TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white.withValues(alpha: 0.35),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              InkWell(
                key: const Key('recognize_melody_card'),
                borderRadius: BorderRadius.circular(20),
                onTap: _openRecognizeDialog,
                child: DreamGlassCard(
                  borderRadius: 20,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: p.accentSoft,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.graphic_eq_rounded,
                          color: p.accent,
                          size: 21,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Giai điệu này là gì?',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14.5,
                                color: p.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Chạm để nhận diện bài hát đang nghe',
                              style: TextStyle(fontSize: 12, color: p.muted),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right_rounded, color: p.accent),
                    ],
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
