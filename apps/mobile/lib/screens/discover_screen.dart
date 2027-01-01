import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import '../models/dream_models.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_artwork.dart';
import '../widgets/dream_smooth_background.dart';
import '../widgets/spotify_embed_sheet.dart';
import '../widgets/track_action_sheet.dart';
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
                      if (combined.isNotEmpty) ...[
                        IconButton(
                          tooltip: 'Trộn bài',
                          onPressed: () {
                            final shuffled = [...combined]..shuffle();
                            Navigator.of(ctx).pop();
                            controller.playTrack(shuffled.first, newQueue: shuffled);
                          },
                          icon: Icon(Icons.shuffle_rounded, color: p.ink),
                        ),
                        FilledButton.icon(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            controller.playTrack(combined.first, newQueue: combined);
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: p.accent,
                            foregroundColor: p.accentInk,
                          ),
                          icon: const Icon(Icons.play_arrow_rounded, size: 18),
                          label: const Text(
                            'Phát hết',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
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
                              playOrOpenTrack(
                                context,
                                controller,
                                track,
                                newQueue: combined,
                              );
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

  String _contextHeadline(bool hasTracks) {
    if (!hasTracks) return 'Tạo chất nhạc\ncủa riêng bạn';
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 11) return 'Năng lượng\nbuổi sáng';
    if (hour >= 11 && hour < 18) return 'Tập trung &\ndòng chảy';
    return 'Thả lỏng\ncuối ngày';
  }

  @override
  Widget build(BuildContext context) {
    final discover = controller.discoverData;
    if (discover == null) {
      return const _DiscoverSkeleton();
    }

    final p = context.dream;
    final tracks = discover.featuredTracks;
    final recentTracks = controller.recentlyPlayedTracks;
    final communityTrending = controller.trendingCommunityTracks;
    final recommendedTracks = controller.recommendedForUserTracks;
    final topDownloads = controller.topDownloadedUserTracks;
    final speedDialQueue = controller.heroCollageTracks;
    final hasAnyPlayable = tracks.isNotEmpty || speedDialQueue.isNotEmpty;

    // Cold-start fallback for "Phát gần đây": if empty, show community trending if available
    final showCommunityFallbackInRecent =
        recentTracks.isEmpty && communityTrending.isNotEmpty;
    final recentDisplayTracks =
        recentTracks.isNotEmpty ? recentTracks : communityTrending;

    final visibleRecommended = recommendedTracks.take(6).toList();

    return RefreshIndicator(
      onRefresh: () => controller.refreshAll(force: true),
      child: CustomScrollView(
        key: const Key('discover_scroll_view'),
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: RepaintBoundary(
              child: _SpeedDialHeroBanner(
                controller: controller,
                collageTracks: speedDialQueue,
                hasFeaturedTracks: hasAnyPlayable,
                contextHeadline: discover.heroMix?.title ?? _contextHeadline(hasAnyPlayable),
                onUploadTap: () => _openUpload(context),
                onSearchTap: () => controller.setTab(1),
                onSettingsTap: () => _openSettings(context),
                onAvatarTap: () => controller.setTab(3),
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
            ),
          ),

          // Mood filter bar
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 0),
            sliver: SliverToBoxAdapter(
              child: SizedBox(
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
            ),
          ),

          // 1. Phát gần đây (or Thịnh hành cộng đồng fallback on Cold Start)
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 22, 18, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _SectionHeader(
                    title: showCommunityFallbackInRecent
                        ? 'Thịnh hành cộng đồng'
                        : 'Phát gần đây',
                    subtitle: showCommunityFallbackInRecent
                        ? 'Nhạc Public mới chia sẻ trên Dream'
                        : null,
                    actionLabel:
                        recentDisplayTracks.isNotEmpty ? '${recentDisplayTracks.length} bài' : null,
                    onActionTap: recentDisplayTracks.isNotEmpty
                        ? () => controller.playTrack(
                              recentDisplayTracks.first,
                              newQueue: recentDisplayTracks,
                            )
                        : null,
                  ),
                  const SizedBox(height: 12),
                  if (recentDisplayTracks.isEmpty)
                    const _EmptyInlineCard(
                      icon: Icons.history_rounded,
                      message:
                          'Chưa có lịch sử phát gần đây. Nhấn phát bất kỳ bài hát nào để xuất hiện tại đây.',
                    )
                  else
                    RepaintBoundary(
                      child: SizedBox(
                        height: 192,
                        child: ListView.separated(
                          key: const Key('discover_recent_carousel'),
                          scrollDirection: Axis.horizontal,
                          itemCount: recentDisplayTracks.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 12),
                          itemBuilder: (context, idx) {
                            final track = recentDisplayTracks[idx];
                            final isCurrent = controller.currentTrack?.id == track.id;
                            return _RecentSquareCard(
                              key: Key('recent_track_${track.id}'),
                              track: track,
                              isCurrent: isCurrent,
                              isPlaying: isCurrent && controller.isPlaying,
                              onTap: () => playOrOpenTrack(
                                context,
                                controller,
                                track,
                                newQueue: recentDisplayTracks,
                              ),
                              onLongPress: () => showTrackActionSheet(context, controller, track),
                            );
                          },
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // 2. Thể loại nhạc
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 24, 18, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                    RepaintBoundary(
                      child: SizedBox(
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
                    ),
                ],
              ),
            ),
          ),

          // 3. Đề xuất theo yêu thích của user
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 24, 18, 10),
            sliver: SliverToBoxAdapter(
              child: _SectionHeader(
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
            ),
          ),
          if (visibleRecommended.isEmpty)
            const SliverPadding(
              padding: EdgeInsets.symmetric(horizontal: 18),
              sliver: SliverToBoxAdapter(
                child: _EmptyInlineCard(
                  icon: Icons.auto_awesome_rounded,
                  message:
                      'Hãy thả tim hoặc tải nhạc lên để hệ thống đề xuất đúng gu âm nhạc của riêng bạn.',
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              sliver: SliverList.builder(
                itemCount: visibleRecommended.length,
                itemBuilder: (context, idx) {
                  final track = visibleRecommended[idx];
                  return _TrackRowCard(
                    key: Key('discover_recommended_${track.id}'),
                    track: track,
                    badgeText: track.isLiked ? 'Bạn yêu thích' : track.genreSlug,
                    badgeIcon: track.isLiked ? Icons.favorite_rounded : Icons.auto_awesome,
                    isCurrent: controller.currentTrack?.id == track.id,
                    isPlaying: controller.currentTrack?.id == track.id && controller.isPlaying,
                    durationLabel: _fmtDuration(track.durationMs),
                    onTap: () => playOrOpenTrack(
                      context,
                      controller,
                      track,
                      newQueue: recommendedTracks,
                    ),
                    onPlayPressed: () {
                      if (controller.currentTrack?.id == track.id) {
                        controller.togglePlayPause();
                      } else {
                        controller.playTrack(track, newQueue: recommendedTracks);
                      }
                    },
                    onMorePressed: () => showTrackActionSheet(context, controller, track),
                  );
                },
              ),
            ),

          // 4. Tải xuống nhiều nhất của từng user
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 24, 18, 0),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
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
                    RepaintBoundary(
                      child: SizedBox(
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
                              onTap: () => playOrOpenTrack(
                                context,
                                controller,
                                track,
                                newQueue: topDownloads,
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          // 5. Kho nhạc cá nhân khả dụng
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(18, 24, 18, 10),
            sliver: SliverToBoxAdapter(
              child: _SectionHeader(
                title: 'Kho nhạc khả dụng',
                actionLabel: 'Thư viện',
                onActionTap: () => controller.setTab(2),
              ),
            ),
          ),
          if (tracks.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              sliver: SliverToBoxAdapter(
                child: Container(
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
                        'Tải lên file nhạc (.mp3, .wav, .m4a, .flac) để nghe trực tiếp và chia sẻ công khai cùng cộng đồng.',
                        style: TextStyle(color: p.muted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 18),
              sliver: SliverList.builder(
                itemCount: tracks.length,
                itemBuilder: (context, idx) {
                  final track = tracks[idx];
                  return _TrackRowCard(
                    key: Key('discover_track_${track.id}'),
                    track: track,
                    badgeText: track.visibility == 'public' ? 'Công khai' : 'Riêng tư',
                    badgeIcon: track.visibility == 'public'
                        ? Icons.public_rounded
                        : Icons.lock_outline_rounded,
                    isCurrent: controller.currentTrack?.id == track.id,
                    isPlaying: controller.currentTrack?.id == track.id && controller.isPlaying,
                    durationLabel: _fmtDuration(track.durationMs),
                    onTap: () => playOrOpenTrack(
                      context,
                      controller,
                      track,
                      newQueue: tracks,
                    ),
                    onPlayPressed: () {
                      if (controller.currentTrack?.id == track.id) {
                        controller.togglePlayPause();
                      } else {
                        controller.playTrack(track, newQueue: tracks);
                      }
                    },
                    onMorePressed: () => showTrackActionSheet(context, controller, track),
                  );
                },
              ),
            ),

          // 5a. Kho nhạc Thịnh hành V-Pop / US-UK / K-Pop (Deezer + iTunes, nghe thử HD trực tiếp)
          if (controller.chartTracks.isNotEmpty || controller.isChartsLoading)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 24, 18, 0),
              sliver: SliverToBoxAdapter(
                child: _ChartsCatalogSection(
                  controller: controller,
                  fmtDuration: _fmtDuration,
                ),
              ),
            ),

          // 5b. Kho nhạc Audius — Full bài 100% miễn phí
          if (controller.audiusTracks.isNotEmpty || controller.isAudiusLoading)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 24, 18, 0),
              sliver: SliverToBoxAdapter(
                child: _AudiusCatalogSection(
                  controller: controller,
                  fmtDuration: _fmtDuration,
                ),
              ),
            ),

          // 5c. Kho nhạc Spotify (tự động hiển thị nếu có Premium Key trả về bài hát)
          if (controller.spotifyTracks.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 24, 18, 0),
              sliver: SliverToBoxAdapter(
                child: _SpotifyCatalogSection(
                  controller: controller,
                  fmtDuration: _fmtDuration,
                ),
              ),
            ),

          // 6. Kho nhạc Toàn cầu (ẩn khung API key - cấu hình trong source code server)
          if (controller.isJamendoConfigured)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(18, 24, 18, 0),
              sliver: SliverToBoxAdapter(
                child: _JamendoGlobalTracksSection(
                  controller: controller,
                  fmtDuration: _fmtDuration,
                ),
              ),
            ),

          const SliverToBoxAdapter(child: SizedBox(height: 178)),
        ],
      ),
    );
  }
}

class _DiscoverSkeleton extends StatelessWidget {
  const _DiscoverSkeleton();

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    return ListView(
      padding: EdgeInsets.zero,
      children: [
        Container(height: 318, color: p.surfaceSoft),
        Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: List.generate(
                  3,
                  (_) => Container(
                    width: 88,
                    height: 32,
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      color: p.surfaceSoft,
                      borderRadius: BorderRadius.circular(20),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              SizedBox(
                height: 140,
                child: Row(
                  children: List.generate(
                    2,
                    (_) => Container(
                      width: 136,
                      height: 136,
                      margin: const EdgeInsets.only(right: 12),
                      decoration: BoxDecoration(
                        color: p.surfaceSoft,
                        borderRadius: BorderRadius.circular(18),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 22),
              ...List.generate(
                3,
                (_) => Container(
                  height: 66,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: p.surfaceSoft,
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SpeedDialHeroBanner extends StatelessWidget {
  const _SpeedDialHeroBanner({
    required this.controller,
    required this.collageTracks,
    required this.hasFeaturedTracks,
    required this.contextHeadline,
    required this.onUploadTap,
    required this.onSearchTap,
    required this.onSettingsTap,
    required this.onAvatarTap,
    required this.onPrimaryAction,
  });

  final DreamAppController controller;
  final List<DreamTrack> collageTracks;
  final bool hasFeaturedTracks;
  final String contextHeadline;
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

    final ctaLabel = hasFeaturedTracks ? 'Phát nhanh →' : 'Tải nhạc lên ngay';
    final wpActive =
        DreamWallpaperScope.maybeOf(context)?.isWallpaperActive ?? false;

    return ClipRect(
      child: SizedBox(
        height: 318,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (!wpActive) ...[
              Container(color: const Color(0xFF10130E)),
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
            ],
            Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomCenter,
                  stops: const [0.0, 0.48, 0.86, 1.0],
                  colors: wpActive
                      ? [
                          Colors.black.withValues(alpha: 0.14),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.24),
                          Colors.transparent,
                        ]
                      : p.isDark
                          ? [
                              const Color(0xCC3B1A7A),
                              const Color(0xA64C1D95),
                              const Color(0xE616102B),
                              p.background,
                            ]
                          : [
                              const Color(0xD85B21B6),
                              const Color(0xBF7C3AED),
                              const Color(0xD84C1D95),
                              p.background,
                            ],
                ),
              ),
            ),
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
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: Colors.white30),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.auto_awesome_rounded,
                                  color: Colors.white, size: 18),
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
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.85),
                                width: 1.8,
                              ),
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
                                contextHeadline,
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
                                  backgroundColor: Colors.white,
                                  foregroundColor: DreamColors.violetDeep,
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
                            color: Colors.white.withValues(alpha: 0.72),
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
    this.onLongPress,
  });

  final DreamTrack track;
  final bool isCurrent;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    return SizedBox(
      width: 136,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        onLongPress: onLongPress,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: isCurrent
                        ? Border.all(color: p.accent, width: 2)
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
                          ? p.accent
                          : DreamColors.violetDeep.withValues(alpha: 0.78),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      size: 18,
                      color: isCurrent ? p.accentInk : Colors.white,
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
      color: p.surfaceGlass,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isCurrent ? p.accent : p.border,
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
                          color: p.accent,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '#$rank',
                          style: TextStyle(
                            color: p.accentInk,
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
                            color: p.accent,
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
                                color: p.accent,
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
    this.onMorePressed,
  });

  final DreamTrack track;
  final String badgeText;
  final IconData badgeIcon;
  final bool isCurrent;
  final bool isPlaying;
  final String durationLabel;
  final VoidCallback onTap;
  final VoidCallback onPlayPressed;
  final VoidCallback? onMorePressed;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Material(
        color: p.surfaceGlass,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: isCurrent ? p.accent : p.border,
            width: isCurrent ? 1.5 : 1,
          ),
        ),
        child: ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          onLongPress: onMorePressed,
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
              if (onMorePressed != null)
                IconButton(
                  key: Key('track_more_${track.id}'),
                  tooltip: 'Tùy chọn',
                  icon: Icon(Icons.more_vert_rounded, color: p.muted, size: 20),
                  onPressed: onMorePressed,
                ),
              IconButton(
                icon: Icon(
                  isPlaying
                      ? Icons.pause_circle_filled_rounded
                      : Icons.play_circle_filled_rounded,
                  color: isCurrent ? p.accent : p.ink,
                  size: 32,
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
                selectedColor: p.accent,
                backgroundColor: p.surfaceGlass,
                side: BorderSide(color: active ? Colors.transparent : p.border),
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: active ? p.accentInk : p.ink,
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
              onTap: () => playOrOpenTrack(
                context,
                controller,
                track,
                newQueue: items,
              ),
              onPlayPressed: () {
                if (isCurrent) {
                  controller.togglePlayPause();
                } else {
                  controller.playTrack(track, newQueue: items);
                }
              },
              onMorePressed: () => showTrackActionSheet(context, controller, track),
            );
          }),
      ],
    );
  }
}

class _SpotifyCatalogSection extends StatelessWidget {
  const _SpotifyCatalogSection({
    required this.controller,
    required this.fmtDuration,
  });

  final DreamAppController controller;
  final String Function(int ms) fmtDuration;

  @override
  Widget build(BuildContext context) {
    const genres = [
      ('v-pop', 'V-Pop'),
      ('us-uk', 'US-UK'),
      ('k-pop', 'K-Pop'),
      ('chill-lofi', 'Chill / Lo-fi'),
      ('indie', 'Indie'),
      ('ballad', 'Ballad'),
    ];
    final p = context.dream;
    final items = controller.spotifyTracks;

    return Column(
      key: const Key('discover_spotify_section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _SectionHeader(
          title: 'Khám phá từ Spotify',
          subtitle: 'Đồng bộ trực tiếp với CSDL • Thị trường ${controller.spotifyMarket}',
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: genres.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, idx) {
              final (slug, label) = genres[idx];
              final active = controller.selectedSpotifyGenre == slug;
              return ChoiceChip(
                key: Key('spotify_genre_$slug'),
                label: Text(label),
                selected: active,
                showCheckmark: false,
                selectedColor: const Color(0xFF1DB954),
                backgroundColor: p.surfaceGlass,
                side: BorderSide(color: active ? Colors.transparent : p.border),
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: active ? Colors.black : p.ink,
                ),
                onSelected: (_) => controller.loadSpotifyCatalog(genre: slug),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        if (controller.isSpotifyLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Chưa có bài hát Spotify cho thể loại này.',
              style: TextStyle(color: p.muted),
            ),
          )
        else
          ...items.map((track) {
            final isCurrent = controller.currentTrack?.id == track.id;
            return _TrackRowCard(
              key: Key('spotify_track_${track.id}'),
              track: track,
              badgeText: 'Spotify',
              badgeIcon: Icons.graphic_eq_rounded,
              isCurrent: isCurrent,
              isPlaying: isCurrent && controller.isPlaying,
              durationLabel: fmtDuration(track.durationMs),
              onTap: () => playOrOpenTrack(
                context,
                controller,
                track,
                newQueue: items,
              ),
              onPlayPressed: () => playOrOpenTrack(
                context,
                controller,
                track,
                newQueue: items,
              ),
              onMorePressed: () => showSpotifyPlayerSheet(context, track),
            );
          }),
      ],
    );
  }
}

class _ChartsCatalogSection extends StatelessWidget {
  const _ChartsCatalogSection({
    required this.controller,
    required this.fmtDuration,
  });

  final DreamAppController controller;
  final String Function(int ms) fmtDuration;

  @override
  Widget build(BuildContext context) {
    const genres = [
      ('v-pop', 'V-Pop'),
      ('us-uk', 'US-UK'),
      ('k-pop', 'K-Pop'),
      ('indie-viet', 'Indie Việt'),
      ('chill-lofi', 'Chill / Lo-fi'),
      ('ballad', 'Ballad'),
    ];
    final p = context.dream;
    final items = controller.chartTracks;

    return Column(
      key: const Key('discover_charts_section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionHeader(
          title: 'Thịnh hành V-Pop / Quốc tế',
          subtitle: 'Deezer & iTunes • Ảnh bìa HD & nghe thử trực tiếp',
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: genres.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, idx) {
              final (slug, label) = genres[idx];
              final active = controller.selectedChartGenre == slug;
              return ChoiceChip(
                key: Key('chart_genre_$slug'),
                label: Text(label),
                selected: active,
                showCheckmark: false,
                selectedColor: p.accent,
                backgroundColor: p.surfaceGlass,
                side: BorderSide(color: active ? Colors.transparent : p.border),
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: active ? p.accentInk : p.ink,
                ),
                onSelected: (_) => controller.loadChartsCatalog(genre: slug),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        if (controller.isChartsLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Chưa có bài hát thịnh hành cho thể loại này.',
              style: TextStyle(color: p.muted),
            ),
          )
        else
          ...items.take(8).map((track) {
            final isCurrent = controller.currentTrack?.id == track.id;
            return _TrackRowCard(
              key: Key('chart_track_${track.id}'),
              track: track,
              badgeText: '30s HD',
              badgeIcon: Icons.trending_up_rounded,
              isCurrent: isCurrent,
              isPlaying: isCurrent && controller.isPlaying,
              durationLabel: fmtDuration(track.durationMs),
              onTap: () => playOrOpenTrack(
                context,
                controller,
                track,
                newQueue: items,
              ),
              onPlayPressed: () {
                if (isCurrent) {
                  controller.togglePlayPause();
                } else {
                  controller.playTrack(track, newQueue: items);
                }
              },
              onMorePressed: () => showTrackActionSheet(context, controller, track),
            );
          }),
      ],
    );
  }
}

class _AudiusCatalogSection extends StatelessWidget {
  const _AudiusCatalogSection({
    required this.controller,
    required this.fmtDuration,
  });

  final DreamAppController controller;
  final String Function(int ms) fmtDuration;

  @override
  Widget build(BuildContext context) {
    const genres = [
      ('all', 'Trending'),
      ('electronic', 'Electronic'),
      ('pop', 'Pop'),
      ('hiphop-rap', 'Hip-Hop/Rap'),
      ('lofi', 'Lo-Fi'),
      ('rnb-soul', 'R&B/Soul'),
    ];
    final p = context.dream;
    final items = controller.audiusTracks;

    return Column(
      key: const Key('discover_audius_section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _SectionHeader(
          title: 'Audius — Nghe trọn bài Miễn phí',
          subtitle: 'Phát Full bài 100% không giới hạn • Đồng bộ CSDL',
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 36,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: genres.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, idx) {
              final (slug, label) = genres[idx];
              final active = controller.selectedAudiusGenre == slug;
              return ChoiceChip(
                key: Key('audius_genre_$slug'),
                label: Text(label),
                selected: active,
                showCheckmark: false,
                selectedColor: const Color(0xFFCC0FE0),
                backgroundColor: p.surfaceGlass,
                side: BorderSide(color: active ? Colors.transparent : p.border),
                labelStyle: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: active ? Colors.white : p.ink,
                ),
                onSelected: (_) => controller.loadAudiusCatalog(genre: slug),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        if (controller.isAudiusLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 18),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'Chưa có bài hát Audius cho thể loại này.',
              style: TextStyle(color: p.muted),
            ),
          )
        else
          ...items.take(8).map((track) {
            final isCurrent = controller.currentTrack?.id == track.id;
            return _TrackRowCard(
              key: Key('audius_track_${track.id}'),
              track: track,
              badgeText: 'FULL',
              badgeIcon: Icons.audiotrack_rounded,
              isCurrent: isCurrent,
              isPlaying: isCurrent && controller.isPlaying,
              durationLabel: fmtDuration(track.durationMs),
              onTap: () => playOrOpenTrack(
                context,
                controller,
                track,
                newQueue: items,
              ),
              onPlayPressed: () {
                if (isCurrent) {
                  controller.togglePlayPause();
                } else {
                  controller.playTrack(track, newQueue: items);
                }
              },
              onMorePressed: () => showTrackActionSheet(context, controller, track),
            );
          }),
      ],
    );
  }
}
