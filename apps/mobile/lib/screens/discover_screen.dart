import 'package:material_ui/material_ui.dart';
import '../models/dream_models.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_artwork.dart';
import 'upload_track_screen.dart';

class DiscoverScreen extends StatelessWidget {
  const DiscoverScreen({super.key, required this.controller});

  final DreamAppController controller;

  void _openUpload(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UploadTrackScreen(controller: controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final discover = controller.discoverData;
    if (discover == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final tracks = discover.featuredTracks;

    return SafeArea(
      bottom: false,
      child: RefreshIndicator(
        onRefresh: controller.refreshAll,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 120),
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
                          'Dream',
                          style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -1.0,
                            color: DreamColors.ink,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Âm nhạc cho mọi cảm xúc.',
                          style: TextStyle(
                            fontSize: 13.5,
                            color: DreamColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _CircleIconButton(
                    icon: Icons.upload_rounded,
                    onTap: () => _openUpload(context),
                  ),
                  const SizedBox(width: 8),
                  _CircleIconButton(
                    icon: Icons.search_rounded,
                    onTap: () => controller.setTab(1),
                  ),
                  const SizedBox(width: 8),
                  _CircleIconButton(
                    icon: Icons.notifications_none_rounded,
                    onTap: () {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Tải lên file nhạc thật để nghe ngay trên Dream.'),
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: discover.moods.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final mood = discover.moods[index];
                    final selected = mood.id == controller.selectedMood;
                    return ChoiceChip(
                      label: Text(mood.label),
                      selected: selected,
                      showCheckmark: false,
                      onSelected: (_) => controller.selectMood(mood.id),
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
              const SizedBox(height: 18),
              if (discover.heroMix != null)
                _HeroMixCard(
                  hero: discover.heroMix!,
                  onPlay: () => controller.playPlaylistById(discover.heroMix!.id),
                )
              else
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: DreamColors.darkCard,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: DreamColors.lime,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'KHÔNG GIAN ÂM NHẠC CÁ NHÂN',
                          style: TextStyle(
                            color: DreamColors.ink,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Chưa có bài nhạc nào.',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 23,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Tải lên file nhạc (.mp3, .wav, .m4a, .flac) để nghe trực tiếp và chia sẻ với mọi người.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.78),
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 16),
                      ElevatedButton.icon(
                        key: const Key('discover_upload_cta_btn'),
                        onPressed: () => _openUpload(context),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text(
                          'Tải nhạc lên ngay',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: DreamColors.lime,
                          foregroundColor: DreamColors.ink,
                          shape: const StadiumBorder(),
                          elevation: 0,
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 22),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'Kho nhạc khả dụng',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        color: DreamColors.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => controller.setTab(2),
                    child: const Row(
                      children: [
                        Text(
                          'Thư viện',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: DreamColors.muted,
                          ),
                        ),
                        SizedBox(width: 3),
                        Icon(Icons.north_east_rounded, size: 15, color: DreamColors.muted),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (tracks.isEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: DreamColors.surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: DreamColors.border),
                  ),
                  child: const Text(
                    'Kho nhạc đang sạch (không có nhạc mẫu). Hãy bấm "Tải nhạc lên ngay" để thêm bài hát thật của bạn.',
                    style: TextStyle(color: DreamColors.muted, fontSize: 13.5),
                  ),
                )
              else
                ...tracks.map(
                  (track) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Material(
                      color: DreamColors.surface,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: const BorderSide(color: DreamColors.border),
                      ),
                      child: ListTile(
                        key: Key('discover_track_${track.id}'),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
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
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          '${track.artistName} • ${track.visibility == "public" ? "Công khai" : "Riêng tư"}',
                          style: const TextStyle(fontSize: 12, color: DreamColors.muted),
                        ),
                        trailing: IconButton(
                          icon: const Icon(Icons.play_circle_filled_rounded,
                              color: DreamColors.ink, size: 32),
                          onPressed: () => controller.playTrack(track, newQueue: tracks),
                        ),
                        onTap: () => controller.playTrack(track, newQueue: tracks),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CircleIconButton extends StatelessWidget {
  const _CircleIconButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: DreamColors.surfaceSoft,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 40,
          height: 40,
          child: Icon(icon, size: 20, color: DreamColors.ink),
        ),
      ),
    );
  }
}

class _HeroMixCard extends StatelessWidget {
  const _HeroMixCard({required this.hero, required this.onPlay});

  final DreamHeroMix hero;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 200,
      child: Stack(
        children: [
          Positioned.fill(
            child: DreamArtwork(
              seed: hero.id,
              imageUrl: hero.coverUrl,
              borderRadius: 24,
              icon: Icons.headphones_rounded,
            ),
          ),
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Colors.black.withValues(alpha: 0.15),
                    Colors.black.withValues(alpha: 0.76),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: DreamColors.lime,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    hero.tag.isEmpty ? 'PLAYLIST NỔI BẬT' : hero.tag,
                    style: const TextStyle(
                      color: DreamColors.ink,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
                const Spacer(),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Text(
                        hero.title,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          height: 1.15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      width: 50,
                      height: 50,
                      decoration: const BoxDecoration(
                        color: DreamColors.lime,
                        shape: BoxShape.circle,
                      ),
                      child: IconButton(
                        key: const Key('hero_play_btn'),
                        onPressed: onPlay,
                        icon: const Icon(
                          Icons.play_arrow_rounded,
                          color: DreamColors.ink,
                          size: 28,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
