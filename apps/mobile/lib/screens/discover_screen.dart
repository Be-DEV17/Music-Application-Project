import 'package:material_ui/material_ui.dart';
import '../models/dream_models.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_artwork.dart';

class DiscoverScreen extends StatelessWidget {
  const DiscoverScreen({super.key, required this.controller});

  final DreamAppController controller;

  @override
  Widget build(BuildContext context) {
    final discover = controller.discoverData;
    if (discover == null) {
      return const Center(child: CircularProgressIndicator());
    }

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
                  icon: Icons.search_rounded,
                  onTap: () => controller.setTab(1),
                ),
                const SizedBox(width: 8),
                _CircleIconButton(
                  icon: Icons.notifications_none_rounded,
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Bản phối mới hôm nay đã sẵn sàng trên Dream.'),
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
            _HeroMixCard(
              hero: discover.heroMix,
              onPlay: () => controller.playPlaylistById(discover.heroMix.id),
            ),
            const SizedBox(height: 22),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Đúng gu của bạn',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.4,
                    color: DreamColors.ink,
                  ),
                ),
                GestureDetector(
                  onTap: () => controller.setTab(2),
                  child: const Row(
                    children: [
                      Text(
                        'Xem tất cả',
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
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: discover.tasteMatches.length.clamp(0, 4),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 12,
                mainAxisSpacing: 14,
                childAspectRatio: 0.78,
              ),
              itemBuilder: (context, index) {
                final playlist = discover.tasteMatches[index];
                return _TasteMatchCard(
                  playlist: playlist,
                  onTap: () => controller.playPlaylistById(playlist.id),
                );
              },
            ),
          ],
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
      height: 220,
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
                    hero.tag,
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
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hero.title,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 25,
                              height: 1.12,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            hero.subtitle,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.8),
                              fontSize: 12.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Container(
                      width: 52,
                      height: 52,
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
                          size: 30,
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

class _TasteMatchCard extends StatelessWidget {
  const _TasteMatchCard({required this.playlist, required this.onTap});

  final DreamPlaylist playlist;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isIndie = playlist.badge.contains('INDIE');
    return GestureDetector(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: DreamArtwork(
                    seed: playlist.id,
                    imageUrl: playlist.coverUrl,
                    borderRadius: 18,
                  ),
                ),
                Positioned(
                  top: 10,
                  left: 10,
                  child: Text(
                    playlist.curator,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
                const Positioned(
                  top: 10,
                  right: 10,
                  child: Icon(Icons.north_east_rounded, color: Colors.white, size: 16),
                ),
                if (playlist.badge.isNotEmpty)
                  Positioned(
                    bottom: 10,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: isIndie ? DreamColors.lime : DreamColors.pastelPeach,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        playlist.badge,
                        style: const TextStyle(
                          color: DreamColors.ink,
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            playlist.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: DreamColors.ink,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${playlist.genreLabel} • ${playlist.trackCount} bài hát',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              color: DreamColors.muted,
            ),
          ),
        ],
      ),
    );
  }
}
