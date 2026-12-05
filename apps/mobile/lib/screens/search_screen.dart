import 'package:material_ui/material_ui.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_artwork.dart';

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
    final hasQuery = c.searchQuery.trim().isNotEmpty;

    return SafeArea(
      bottom: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 110),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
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
                          color: DreamColors.ink,
                        ),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Tìm giai điệu dành cho bạn.',
                        style: TextStyle(fontSize: 13.5, color: DreamColors.muted),
                      ),
                    ],
                  ),
                ),
                SizedBox(width: 10),
                Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text(
                    'Dream',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: DreamColors.ink,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              decoration: BoxDecoration(
                color: DreamColors.surfaceSoft,
                borderRadius: BorderRadius.circular(18),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
              child: Row(
                children: [
                  const Icon(Icons.search_rounded, color: DreamColors.muted),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      key: const Key('search_input_field'),
                      controller: _textController,
                      onChanged: c.updateSearch,
                      decoration: const InputDecoration(
                        hintText: 'Bài hát, nghệ sĩ, playlist...',
                        hintStyle: TextStyle(color: DreamColors.muted, fontSize: 14),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.mic_none_rounded, color: DreamColors.ink),
                    onPressed: _openRecognizeDialog,
                  ),
                  if (hasQuery)
                    IconButton(
                      key: const Key('search_clear_btn'),
                      tooltip: 'Xóa tìm kiếm',
                      icon: const Icon(Icons.close_rounded, color: DreamColors.muted),
                      onPressed: () {
                        _textController.clear();
                        c.updateSearch('');
                      },
                    ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            if (hasQuery) ...[
              const Text(
                'Kết quả tìm kiếm',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 10),
              if (c.searchTracks.isEmpty &&
                  c.searchPlaylists.isEmpty &&
                  c.globalSearchTracks.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Text('Không tìm thấy kết quả phù hợp.', style: TextStyle(color: DreamColors.muted)),
                ),
              ...c.searchTracks.map(
                (t) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: DreamArtwork(seed: t.id, imageUrl: t.coverUrl, width: 48, height: 48, borderRadius: 10),
                  title: Text(t.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${t.artistName} • Bài hát của bạn', style: const TextStyle(color: DreamColors.muted)),
                  onTap: () => c.playTrack(t),
                ),
              ),
              if (c.globalSearchTracks.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text(
                  'Kho toàn cầu (Jamendo CC)',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                ...c.globalSearchTracks.map(
                  (t) => ListTile(
                    key: Key('global_search_${t.id}'),
                    contentPadding: EdgeInsets.zero,
                    leading: DreamArtwork(seed: t.id, imageUrl: t.coverUrl, width: 48, height: 48, borderRadius: 10),
                    title: Text(t.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${t.artistName} • Full Track CC', style: const TextStyle(color: DreamColors.muted)),
                    onTap: () => c.playTrack(t, newQueue: c.globalSearchTracks),
                  ),
                ),
              ],
              ...c.searchPlaylists.map(
                (p) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: DreamArtwork(seed: p.id, imageUrl: p.coverUrl, width: 48, height: 48, borderRadius: 10),
                  title: Text(p.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('Playlist • ${p.curator}', style: const TextStyle(color: DreamColors.muted)),
                  onTap: () => c.playPlaylistById(p.id),
                ),
              ),
            ] else ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Tìm kiếm gần đây',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: DreamColors.ink,
                    ),
                  ),
                  if (c.recentSearches.isNotEmpty)
                    GestureDetector(
                      onTap: c.clearAllRecentSearch,
                      child: const Text(
                        'Xóa tất cả',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: DreamColors.muted,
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
                              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              item.subtitle,
                              style: const TextStyle(fontSize: 12, color: DreamColors.muted),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: () => c.deleteRecentSearch(item.id),
                        icon: const Icon(Icons.close_rounded, size: 18, color: DreamColors.muted),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Khám phá theo gu',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: DreamColors.ink,
                ),
              ),
              const SizedBox(height: 12),
              GridView.builder(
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
                  return GestureDetector(
                    onTap: () {
                      _textController.text = genre.name;
                      c.updateSearch(genre.slug);
                    },
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: DreamColors.parseHex(genre.accentColor),
                        borderRadius: BorderRadius.circular(18),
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
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                    color: DreamColors.ink,
                                  ),
                                ),
                              ),
                              const Icon(Icons.north_east_rounded, size: 16, color: DreamColors.ink),
                            ],
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  genre.subtitle,
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w700,
                                    color: DreamColors.ink.withValues(alpha: 0.65),
                                  ),
                                ),
                              ),
                              Text(
                                genre.indexLabel,
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: DreamColors.ink.withValues(alpha: 0.25),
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
              const SizedBox(height: 14),
              InkWell(
                key: const Key('recognize_melody_card'),
                borderRadius: BorderRadius.circular(18),
                onTap: _openRecognizeDialog,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                  decoration: BoxDecoration(
                    color: DreamColors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: DreamColors.border),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: const BoxDecoration(
                          color: DreamColors.surfaceSoft,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.graphic_eq_rounded, color: DreamColors.ink, size: 20),
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Giai điệu này là gì?',
                              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Chạm để nhận diện bài hát đang nghe',
                              style: TextStyle(fontSize: 12, color: DreamColors.muted),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: DreamColors.muted),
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
