import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../models/dream_models.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_artwork.dart';
import 'settings_screen.dart';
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

  void _openSettings(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsScreen(controller: controller),
      ),
    );
  }

  Future<void> _openGenreSheet(BuildContext context, DreamGenre genre) async {
    final p = context.dream;
    final accent = DreamColors.parseHex(genre.accentColor);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
      ),
      builder: (ctx) => FutureBuilder<List<DreamTrack>>(
        future: controller.fetchTracksForGenre(genre),
        builder: (ctx, snapshot) {
          final dbTracks = snapshot.data ?? const <DreamTrack>[];
          final matchingGlobal = controller.isJamendoConfigured
              ? controller.globalTracks
                  .where(
                    (t) =>
                        t.genreSlug.toLowerCase().contains(genre.slug.split('-').first) ||
                        genre.slug.toLowerCase().contains(t.genreSlug.toLowerCase()),
                  )
                  .toList()
              : const <DreamTrack>[];
          final combined = [...dbTracks, ...matchingGlobal];

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: p.border,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: accent,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          genre.indexLabel,
                          style: const TextStyle(
                            color: DreamColors.ink,
                            fontWeight: FontWeight.w900,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              genre.name,
                              style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                                color: p.ink,
                              ),
                            ),
                            Text(
                              genre.subtitle,
                              style: TextStyle(fontSize: 11.5, color: p.muted),
                            ),
                          ],
                        ),
                      ),
                      if (combined.isNotEmpty)
                        FilledButton.icon(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            controller.playTrack(combined.first, newQueue: combined);
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: DreamColors.lime,
                            foregroundColor: DreamColors.ink,
                          ),
                          icon: const Icon(Icons.play_arrow_rounded, size: 18),
                          label: const Text(
                            'Phát hết',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  if (snapshot.connectionState == ConnectionState.waiting)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (combined.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        'Chưa có bài hát nào trong thể loại ${genre.name}. Hãy tải lên bài hát thuộc thể loại này!',
                        style: TextStyle(color: p.muted, fontSize: 13),
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 340),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: combined.length,
                        itemBuilder: (_, idx) {
                          final track = combined[idx];
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: DreamArtwork(
                              seed: track.id,
                              imageUrl: track.coverUrl,
                              width: 46,
                              height: 46,
                              borderRadius: 12,
                            ),
                            title: Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontWeight: FontWeight.w700, color: p.ink),
                            ),
                            subtitle: Text(
                              '${track.artistName} • ${_fmtDuration(track.durationMs)}',
                              style: TextStyle(fontSize: 12, color: p.muted),
                            ),
                            trailing: Icon(Icons.play_circle_filled_rounded, color: p.ink, size: 30),
                            onTap: () {
                              Navigator.of(ctx).pop();
                              controller.playTrack(track, newQueue: combined);
                            },
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String _fmtDuration(int ms) {
    final sec = (ms ~/ 1000).clamp(0, 35999);
    final m = sec ~/ 60;
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final discover = controller.discoverData;
    if (discover == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final p = context.dream;
    final tracks = discover.featuredTracks;
    final recentTracks = controller.recentlyPlayedTracks;
    final recommendedTracks = controller.recommendedForUserTracks;
    final topDownloads = controller.topDownloadedUserTracks;
    final speedDialQueue = controller.heroCollageTracks;

    return RefreshIndicator(
      onRefresh: controller.refreshAll,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _SpeedDialHeroBanner(
              controller: controller,
              collageTracks: speedDialQueue,
              hasFeaturedTracks: tracks.isNotEmpty || speedDialQueue.isNotEmpty,
              heroMix: discover.heroMix,
              onUploadTap: () => _openUpload(context),
              onSearchTap: () => controller.setTab(1),
              onSettingsTap: () => _openSettings(context),
              onAvatarTap: () => controller.setTab(4),
              onPrimaryAction: () {
                if (discover.heroMix != null) {
                  controller.playPlaylistById(discover.heroMix!.id);
                } else if (speedDialQueue.isNotEmpty) {
                  controller.playTrack(speedDialQueue.first, newQueue: speedDialQueue);
                } else {
                  _openUpload(context);
                }
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 165),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                // Mood filter bar
                SizedBox(
                  height: 38,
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
                        selectedColor: p.chipSelectedBg,
                        backgroundColor: p.surfaceSoft,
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
                const SizedBox(height: 22),

                // 1. Phát gần đây (Horizontal square rounded album cards like screenshot)
                _SectionHeader(
                  title: 'Phát gần đây',
                  actionLabel: recentTracks.isNotEmpty ? '${recentTracks.length} bài' : null,
                  onActionTap: recentTracks.isNotEmpty
                      ? () => controller.playTrack(recentTracks.first, newQueue: recentTracks)
                      : null,
                ),
                const SizedBox(height: 12),
                if (recentTracks.isEmpty)
                  _EmptyInlineCard(
                    icon: Icons.history_rounded,
                    message:
                        'Chưa có lịch sử phát gần đây. Nhấn phát bất kỳ bài hát nào để xuất hiện tại đây.',
                  )
                else
                  SizedBox(
                    height: 192,
                    child: ListView.separated(
                      key: const Key('discover_recent_carousel'),
                      scrollDirection: Axis.horizontal,
                      itemCount: recentTracks.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 12),
                      itemBuilder: (context, idx) {
                        final track = recentTracks[idx];
                        final isCurrent = controller.currentTrack?.id == track.id;
                        return _RecentSquareCard(
                          key: Key('recent_track_${track.id}'),
                          track: track,
                          isCurrent: isCurrent,
                          isPlaying: isCurrent && controller.isPlaying,
                          onTap: () => controller.playTrack(track, newQueue: recentTracks),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 24),

                // 2. Thể loại nhạc
                const _SectionHeader(
                  title: 'Thể loại nhạc',
                  subtitle: 'Chạm để nghe theo gu âm nhạc',
                ),
                const SizedBox(height: 12),
                if (controller.genres.isEmpty)
                  const _EmptyInlineCard(
                    icon: Icons.category_outlined,
                    message: 'Đang tải danh mục thể loại...',
                  )
                else
                  SizedBox(
                    height: 98,
                    child: ListView.separated(
                      key: const Key('discover_genres_list'),
                      scrollDirection: Axis.horizontal,
                      itemCount: controller.genres.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (context, idx) {
                        final genre = controller.genres[idx];
                        return _GenrePosterChip(
                          key: Key('discover_genre_${genre.slug}'),
                          genre: genre,
                          onTap: () => _openGenreSheet(context, genre),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 24),

                // 3. Đề xuất theo yêu thích của user
                _SectionHeader(
                  title: 'Đề xuất cho bạn',
                  subtitle: 'Dựa trên bài yêu thích & thói quen nghe của bạn',
                  actionLabel: recommendedTracks.isNotEmpty ? 'Phát tất cả' : null,
                  onActionTap: recommendedTracks.isNotEmpty
                      ? () => controller.playTrack(
                            recommendedTracks.first,
                            newQueue: recommendedTracks,
                          )
                      : null,
                ),
                const SizedBox(height: 10),
                if (recommendedTracks.isEmpty)
                  const _EmptyInlineCard(
                    icon: Icons.auto_awesome_rounded,
                    message:
                        'Hãy thả tim hoặc tải nhạc lên để hệ thống đề xuất đúng gu âm nhạc của riêng bạn.',
                  )
                else
                  ...recommendedTracks.take(6).map(
                        (track) => _TrackRowCard(
                          key: Key('discover_recommended_${track.id}'),
                          track: track,
                          badgeText: track.isLiked ? 'Bạn yêu thích' : track.genreSlug,
                          badgeIcon: track.isLiked ? Icons.favorite_rounded : Icons.auto_awesome,
                          isCurrent: controller.currentTrack?.id == track.id,
                          isPlaying:
                              controller.currentTrack?.id == track.id && controller.isPlaying,
                          durationLabel: _fmtDuration(track.durationMs),
                          onTap: () =>
                              controller.playTrack(track, newQueue: recommendedTracks),
                          onPlayPressed: () {
                            if (controller.currentTrack?.id == track.id) {
                              controller.togglePlayPause();
                            } else {
                              controller.playTrack(track, newQueue: recommendedTracks);
                            }
                          },
                          onLikePressed: () => controller.toggleTrackLike(track),
                        ),
                      ),
                const SizedBox(height: 24),

                // 4. Tải xuống nhiều nhất của bạn
                _SectionHeader(
                  title: 'Tải xuống nhiều nhất',
                  subtitle: 'Các bản nhạc được bạn tải về nghe nhiều nhất',
                  actionLabel: topDownloads.isNotEmpty ? 'Ngoại tuyến' : null,
                  onActionTap: topDownloads.isNotEmpty
                      ? () => controller.playTrack(topDownloads.first, newQueue: topDownloads)
                      : null,
                ),
                const SizedBox(height: 10),
                if (topDownloads.isEmpty)
                  const _EmptyInlineCard(
                    icon: Icons.download_for_offline_outlined,
                    message:
                        'Chưa có thống kê tải xuống. Tải bài hát yêu thích về máy để nghe ngoại tuyến và xếp hạng tại đây.',
                  )
                else
                  SizedBox(
                    height: 112,
                    child: ListView.separated(
                      key: const Key('discover_top_downloads_list'),
                      scrollDirection: Axis.horizontal,
                      itemCount: topDownloads.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 10),
                      itemBuilder: (context, idx) {
                        final track = topDownloads[idx];
                        return _TopDownloadCard(
                          key: Key('top_download_${track.id}'),
                          rank: idx + 1,
                          track: track,
                          isCurrent: controller.currentTrack?.id == track.id,
                          onTap: () => controller.playTrack(track, newQueue: topDownloads),
                        );
                      },
                    ),
                  ),
                const SizedBox(height: 24),

                // 5. Kho nhạc cá nhân khả dụng
                _SectionHeader(
                  title: 'Kho nhạc khả dụng',
                  actionLabel: 'Thư viện',
                  onActionTap: () => controller.setTab(3),
                ),
                const SizedBox(height: 10),
                if (tracks.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: p.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Chưa có bài nhạc nào.',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: p.ink,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Tải lên file nhạc (.mp3, .wav, .m4a, .flac) để nghe trực tiếp và chia sẻ với mọi người.',
                          style: TextStyle(color: p.muted, fontSize: 13),
                        ),
                      ],
                    ),
                  )
                else
                  ...tracks.map(
                    (track) => _TrackRowCard(
                      key: Key('discover_track_${track.id}'),
                      track: track,
                      badgeText: track.visibility == 'public' ? 'Công khai' : 'Riêng tư',
                      badgeIcon: track.visibility == 'public'
                          ? Icons.public_rounded
                          : Icons.lock_outline_rounded,
                      isCurrent: controller.currentTrack?.id == track.id,
                      isPlaying:
                          controller.currentTrack?.id == track.id && controller.isPlaying,
                      durationLabel: _fmtDuration(track.durationMs),
                      onTap: () => controller.playTrack(track, newQueue: tracks),
                      onPlayPressed: () {
                        if (controller.currentTrack?.id == track.id) {
                          controller.togglePlayPause();
                        } else {
                          controller.playTrack(track, newQueue: tracks);
                        }
                      },
                    ),
                  ),

                // 6. Kho nhạc Toàn cầu (ẩn khung API key - chỉ hiển thị nhạc khi đã cấu hình ở Settings)
                if (controller.isJamendoConfigured) ...[
                  const SizedBox(height: 24),
                  _JamendoGlobalTracksSection(
                    controller: controller,
                    fmtDuration: _fmtDuration,
                  ),
                ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpeedDialHeroBanner extends StatelessWidget {
  const _SpeedDialHeroBanner({
    required this.controller,
    required this.collageTracks,
    required this.hasFeaturedTracks,
    required this.heroMix,
    required this.onUploadTap,
    required this.onSearchTap,
    required this.onSettingsTap,
    required this.onAvatarTap,
    required this.onPrimaryAction,
  });

  final DreamAppController controller;
  final List<DreamTrack> collageTracks;
  final bool hasFeaturedTracks;
  final DreamHeroMix? heroMix;
  final VoidCallback onUploadTap;
  final VoidCallback onSearchTap;
  final VoidCallback onSettingsTap;
  final VoidCallback onAvatarTap;
  final VoidCallback onPrimaryAction;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    final user = controller.user;
    final collageSeeds = <String>[
      for (final t in collageTracks) t.id,
      'dream_vibe_1',
      'dream_vibe_2',
      'dream_vibe_3',
      'dream_vibe_4',
      'dream_vibe_5',
      'dream_vibe_6',
      'dream_vibe_7',
      'dream_vibe_8',
      'dream_vibe_9',
    ];
    final collageImages = <String>[
      for (final t in collageTracks) t.coverUrl,
      for (var i = 0; i < 9; i++) '',
    ];

    final headline = heroMix?.title ??
        (hasFeaturedTracks ? 'Dream\nspeed dial' : 'Tạo chất nhạc\ncủa riêng bạn');
    final ctaLabel = hasFeaturedTracks ? 'Phát nhanh →' : 'Tải nhạc lên ngay';

    return ClipRect(
      child: SizedBox(
        height: 318,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Base deep backdrop
            Container(color: const Color(0xFF10130E)),
            // Tilted album artwork collage inspired by Speed Dial poster
            Positioned(
              left: -36,
              right: -36,
              top: -40,
              bottom: -20,
              child: Transform.rotate(
                angle: -12 * math.pi / 180,
                child: GridView.builder(
                  physics: const NeverScrollableScrollPhysics(),
                  padding: EdgeInsets.zero,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 3,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                  ),
                  itemCount: 9,
                  itemBuilder: (_, idx) {
                    return Opacity(
                      opacity: 0.72,
                      child: DreamArtwork(
                        seed: collageSeeds[idx],
                        imageUrl: collageImages[idx],
                        borderRadius: 22,
                        icon: Icons.music_note_rounded,
                      ),
                    );
                  },
                ),
              ),
            ),
            // Moody readability scrim blending cleanly into scaffold background
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.45, 0.85, 1.0],
                  colors: [
                    Colors.black.withValues(alpha: 0.56),
                    Colors.black.withValues(alpha: 0.28),
                    Colors.black.withValues(alpha: 0.78),
                    p.background,
                  ],
                ),
              ),
            ),
            // Overlay content
            SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.45),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: Colors.white24),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.play_circle_filled_rounded,
                                  color: DreamColors.lime, size: 22),
                              SizedBox(width: 6),
                              Text(
                                'Dream',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: -0.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const Spacer(),
                        _HeroGlassIconBtn(
                          icon: Icons.upload_rounded,
                          tooltip: 'Tải nhạc lên',
                          onTap: onUploadTap,
                        ),
                        const SizedBox(width: 8),
                        _HeroGlassIconBtn(
                          icon: Icons.search_rounded,
                          tooltip: 'Tìm kiếm',
                          onTap: onSearchTap,
                        ),
                        const SizedBox(width: 8),
                        _HeroGlassIconBtn(
                          key: const Key('discover_settings_btn'),
                          icon: Icons.tune_rounded,
                          tooltip: 'Cài đặt & Giao diện',
                          onTap: onSettingsTap,
                        ),
                        const SizedBox(width: 8),
                        GestureDetector(
                          onTap: onAvatarTap,
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: DreamColors.lime, width: 1.8),
                            ),
                            child: DreamArtwork(
                              seed: user?.id ?? 'dream_user',
                              imageUrl: user?.avatarUrl ?? '',
                              width: 36,
                              height: 36,
                              borderRadius: 18,
                              icon: Icons.person_rounded,
                            ),
                          ),
                        ),
                      ],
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
                                headline,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 33,
                                  height: 1.08,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: -1.0,
                                ),
                              ),
                              const SizedBox(height: 12),
                              ElevatedButton(
                                key: const Key('discover_upload_cta_btn'),
                                onPressed: onPrimaryAction,
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: hasFeaturedTracks
                                      ? Colors.white.withValues(alpha: 0.9)
                                      : DreamColors.lime,
                                  foregroundColor: DreamColors.ink,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 18, vertical: 10),
                                  shape: const StadiumBorder(),
                                  elevation: 0,
                                ),
                                child: Text(
                                  ctaLabel,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: onPrimaryAction,
                          icon: Icon(
                            Icons.double_arrow_rounded,
                            size: 42,
                            color: Colors.white.withValues(alpha: 0.65),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeroGlassIconBtn extends StatelessWidget {
  const _HeroGlassIconBtn({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: 0.42),
        shape: const CircleBorder(side: BorderSide(color: Colors.white24)),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 38,
            height: 38,
            child: Icon(icon, size: 19, color: Colors.white),
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onActionTap,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onActionTap;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.4,
                        color: p.ink,
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right_rounded, size: 20, color: p.muted),
                ],
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: p.muted),
                ),
              ],
            ],
          ),
        ),
        if (actionLabel != null && onActionTap != null)
          GestureDetector(
            onTap: onActionTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: p.surfaceSoft,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: p.border),
              ),
              child: Text(
                actionLabel!,
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: p.ink,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _RecentSquareCard extends StatelessWidget {
  const _RecentSquareCard({
    super.key,
    required this.track,
    required this.isCurrent,
    required this.isPlaying,
    required this.onTap,
  });

  final DreamTrack track;
  final bool isCurrent;
  final bool isPlaying;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    return SizedBox(
      width: 136,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: isCurrent
                        ? Border.all(color: DreamColors.lime, width: 2)
                        : null,
                  ),
                  child: DreamArtwork(
                    seed: track.id,
                    imageUrl: track.coverUrl,
                    width: 136,
                    height: 136,
                    borderRadius: 18,
                  ),
                ),
                Positioned(
                  right: 8,
                  bottom: 8,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: isCurrent
                          ? DreamColors.lime
                          : Colors.black.withValues(alpha: 0.62),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      size: 18,
                      color: isCurrent ? DreamColors.ink : Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              track.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: p.ink,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              track.artistName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, color: p.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _GenrePosterChip extends StatelessWidget {
  const _GenrePosterChip({
    super.key,
    required this.genre,
    required this.onTap,
  });

  final DreamGenre genre;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bg = DreamColors.parseHex(genre.accentColor);
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          width: 152,
          padding: const EdgeInsets.all(13),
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
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: DreamColors.ink,
                      ),
                    ),
                  ),
                  const Icon(Icons.north_east_rounded, size: 15, color: DreamColors.ink),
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
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: DreamColors.ink.withValues(alpha: 0.68),
                      ),
                    ),
                  ),
                  Text(
                    genre.indexLabel,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                      color: DreamColors.ink.withValues(alpha: 0.25),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TopDownloadCard extends StatelessWidget {
  const _TopDownloadCard({
    super.key,
    required this.rank,
    required this.track,
    required this.isCurrent,
    required this.onTap,
  });

  final int rank;
  final DreamTrack track;
  final bool isCurrent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    final dlLabel = track.downloadCount > 0
        ? '${track.downloadCount} lượt tải'
        : 'Đã tải xuống';
    return Material(
      color: p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isCurrent ? DreamColors.lime : p.border,
          width: isCurrent ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: SizedBox(
          width: 230,
          child: Padding(
            padding: const EdgeInsets.all(11),
            child: Row(
              children: [
                Stack(
                  children: [
                    DreamArtwork(
                      seed: track.id,
                      imageUrl: track.coverUrl,
                      width: 66,
                      height: 66,
                      borderRadius: 14,
                    ),
                    Positioned(
                      left: 4,
                      top: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: DreamColors.lime,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '#$rank',
                          style: const TextStyle(
                            color: DreamColors.ink,
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        track.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: p.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        track.artistName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: p.muted),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Icon(
                            Icons.download_done_rounded,
                            size: 13,
                            color: p.isDark ? DreamColors.lime : const Color(0xFF4F7B12),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              dlLabel,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: p.isDark ? DreamColors.lime : const Color(0xFF4F7B12),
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
          ),
        ),
      ),
    );
  }
}

class _TrackRowCard extends StatelessWidget {
  const _TrackRowCard({
    super.key,
    required this.track,
    required this.badgeText,
    required this.badgeIcon,
    required this.isCurrent,
    required this.isPlaying,
    required this.durationLabel,
    required this.onTap,
    required this.onPlayPressed,
    this.onLikePressed,
  });

  final DreamTrack track;
  final String badgeText;
  final IconData badgeIcon;
  final bool isCurrent;
  final bool isPlaying;
  final String durationLabel;
  final VoidCallback onTap;
  final VoidCallback onPlayPressed;
  final VoidCallback? onLikePressed;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: p.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: isCurrent ? DreamColors.lime : p.border,
            width: isCurrent ? 1.5 : 1,
          ),
        ),
        child: ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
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
            style: TextStyle(fontWeight: FontWeight.w700, color: p.ink),
          ),
          subtitle: Row(
            children: [
              Icon(badgeIcon, size: 12, color: p.muted),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '${track.artistName} • $badgeText • $durationLabel',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: p.muted),
                ),
              ),
            ],
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (onLikePressed != null)
                IconButton(
                  icon: Icon(
                    track.isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                    color: track.isLiked ? DreamColors.lime : p.muted,
                    size: 20,
                  ),
                  onPressed: onLikePressed,
                ),
              IconButton(
                icon: Icon(
                  isPlaying
                      ? Icons.pause_circle_filled_rounded
                      : Icons.play_circle_filled_rounded,
                  color: isCurrent ? DreamColors.lime : p.ink,
                  size: 34,
                ),
                onPressed: onPlayPressed,
              ),
            ],
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}

class _EmptyInlineCard extends StatelessWidget {
  const _EmptyInlineCard({
    required this.icon,
    required this.message,
  });

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: p.border),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: p.surfaceSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: p.muted),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              message,
              style: TextStyle(fontSize: 12.5, color: p.muted),
            ),
          ),
        ],
      ),
    );
  }
}

class _JamendoGlobalTracksSection extends StatelessWidget {
  const _JamendoGlobalTracksSection({
    required this.controller,
    required this.fmtDuration,
  });

  final DreamAppController controller;
  final String Function(int ms) fmtDuration;

  @override
  Widget build(BuildContext context) {
    const tags = [
      ('all', 'Toàn cầu'),
      ('pop', 'Pop'),
      ('indie', 'Indie'),
      ('lofi', 'Lo-fi'),
      ('chillout', 'Chill'),
    ];
    final p = context.dream;
    final items = controller.globalTracks;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionHeader(
          title: 'Khám phá Toàn cầu',
          subtitle: 'Kho nhạc Creative Commons miễn phí nghe trọn bài',
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: tags.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, idx) {
              final (slug, label) = tags[idx];
              final active = controller.selectedGlobalTag == slug;
              return ChoiceChip(
                label: Text(label),
                selected: active,
                showCheckmark: false,
                selectedColor: DreamColors.lime,
                backgroundColor: p.surfaceSoft,
                side: BorderSide(color: active ? Colors.transparent : p.border),
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: active ? DreamColors.ink : p.ink,
                ),
                onSelected: (_) => controller.loadGlobalCatalog(tag: slug),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        if (controller.isGlobalLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Không có bài hát phù hợp cho bộ lọc này.',
              style: TextStyle(color: p.muted),
            ),
          )
        else
          ...items.map((track) {
            final isCurrent = controller.currentTrack?.id == track.id;
            return _TrackRowCard(
              key: Key('global_track_${track.id}'),
              track: track,
              badgeText: 'CC',
              badgeIcon: Icons.public_rounded,
              isCurrent: isCurrent,
              isPlaying: isCurrent && controller.isPlaying,
              durationLabel: fmtDuration(track.durationMs),
              onTap: () => controller.playTrack(track, newQueue: items),
              onPlayPressed: () {
                if (isCurrent) {
                  controller.togglePlayPause();
                } else {
                  controller.playTrack(track, newQueue: items);
                }
              },
            );
          }),
      ],
    );
  }
}
