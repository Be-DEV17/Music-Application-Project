import 'dart:ui';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:material_ui/material_ui.dart';
import 'screens/auth_screen.dart';
import 'screens/discover_screen.dart';
import 'screens/library_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/search_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/upload_track_screen.dart';
import 'services/dream_api_client.dart';
import 'state/dream_app_controller.dart';
import 'theme/dream_theme.dart';
import 'widgets/dream_artwork.dart';
import 'widgets/dream_smooth_background.dart';
import 'widgets/full_player_sheet.dart';
import 'widgets/mini_player_bar.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await JustAudioBackground.init(
      androidNotificationChannelId: 'app.dreammusic.dream_music.channel.audio',
      androidNotificationChannelName: 'Dream Music Playback',
      androidNotificationOngoing: true,
    );
  } catch (_) {}
  final controller = DreamAppController(api: DreamApiClient());
  runApp(DreamMusicApp(controller: controller));
}

class DreamMusicApp extends StatefulWidget {
  const DreamMusicApp({super.key, required this.controller});

  final DreamAppController controller;

  @override
  State<DreamMusicApp> createState() => _DreamMusicAppState();
}

class _DreamMusicAppState extends State<DreamMusicApp> {
  late final _DreamRefreshNavigatorObserver _navObserver;

  @override
  void initState() {
    super.initState();
    _navObserver = _DreamRefreshNavigatorObserver(widget.controller);
    widget.controller.initialize();
  }

  @override
  void dispose() {
    widget.controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final c = widget.controller;
        final isLoggedIn = c.isAuthenticated;
        final activeCustom = isLoggedIn ? c.activeCustomWallpaper : null;
        final wpConfig = isLoggedIn
            ? DreamWallpaperConfig(
                wallpaperId: c.wallpaperId,
                imageBytes: (activeCustom != null &&
                        !activeCustom.isVideo &&
                        activeCustom.hasLocalBytes)
                    ? activeCustom.bytes
                    : null,
                imageUrl: (activeCustom != null &&
                        !activeCustom.isVideo &&
                        activeCustom.hasRemoteUrl)
                    ? activeCustom.mediaUrl
                    : null,
                videoUrl: c.isVideoPresetActive
                    ? 'backgrounds/tipsy_goddess.mp4?v=60fps'
                    : ((activeCustom != null &&
                            activeCustom.isVideo &&
                            activeCustom.hasRemoteUrl)
                        ? activeCustom.mediaUrl
                        : null),
                videoAsset: c.isVideoPresetActive
                    ? 'assets/backgrounds/tipsy_goddess.mp4'
                    : null,
                videoBytes: (activeCustom != null &&
                        activeCustom.isVideo &&
                        activeCustom.hasLocalBytes)
                    ? activeCustom.bytes
                    : null,
                staticPosterAsset: c.isVideoPresetActive
                    ? 'assets/backgrounds/tipsy_goddess_static.jpg'
                    : null,
                isLiveMotion: c.wallpaperMotionEnabled,
                fitMode: c.wallpaperFit,
                dimOpacity: c.wallpaperDim,
                blurSigma: c.wallpaperBlur,
                glassOpacity: c.wallpaperGlass,
                tone: c.wallpaperTone,
              )
            : const DreamWallpaperConfig();
        return DreamWallpaperScope(
          config: wpConfig,
          child: MaterialApp(
            title: 'Dream Music',
            debugShowCheckedModeBanner: false,
            scrollBehavior: const DreamScrollBehavior(),
            theme: buildDreamTheme(
              isDark: false,
              isWallpaperMode: wpConfig.isWallpaperActive,
              wallpaperTone: wpConfig.tone,
              wallpaperGlass: wpConfig.glassOpacity,
            ),
            darkTheme: buildDreamTheme(
              isDark: true,
              isWallpaperMode: wpConfig.isWallpaperActive,
              wallpaperTone: wpConfig.tone,
              wallpaperGlass: wpConfig.glassOpacity,
            ),
            themeMode: wpConfig.isWallpaperActive || c.isDarkMode
                ? ThemeMode.dark
                : ThemeMode.light,
            navigatorObservers: [_navObserver],
            home: !isLoggedIn
                ? AuthScreen(controller: c)
                : DreamHomeShell(controller: c),
          ),
        );
      },
    );
  }
}

class DreamScrollBehavior extends MaterialScrollBehavior {
  const DreamScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
        PointerDeviceKind.invertedStylus,
      };
}

class DreamHomeShell extends StatefulWidget {
  const DreamHomeShell({super.key, required this.controller});

  final DreamAppController controller;

  @override
  State<DreamHomeShell> createState() => _DreamHomeShellState();
}

class _DreamHomeShellState extends State<DreamHomeShell> {
  bool _nowPlayingExpanded = true;
  double _panelDragAccumDx = 0;

  DreamAppController get controller => widget.controller;

  void _toggleNowPlayingPanel() {
    setState(() => _nowPlayingExpanded = !_nowPlayingExpanded);
  }

  @override
  Widget build(BuildContext context) {
    final screens = [
      DiscoverScreen(controller: controller),
      SearchScreen(controller: controller),
      LibraryScreen(controller: controller),
      ProfileScreen(controller: controller),
    ];

    final currentTab = controller.currentTabIndex.clamp(0, 3);
    final p = context.dream;

    return Scaffold(
      backgroundColor: p.background,
      body: DreamSmoothBackground(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final isDesktop = constraints.maxWidth >= 980;
            final canShowRightPanel = constraints.maxWidth >= 1240;
            final showRightPanelNow = canShowRightPanel && _nowPlayingExpanded;

            if (isDesktop) {
              return SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _DesktopVioletSidebar(
                        controller: controller,
                        currentTab: currentTab,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Stack(
                          children: [
                            IndexedStack(
                              index: currentTab,
                              children: screens,
                            ),
                            if (!showRightPanelNow)
                              Positioned(
                                left: 0,
                                right: 0,
                                bottom: 4,
                                child: Center(
                                  child: ConstrainedBox(
                                    constraints:
                                        const BoxConstraints(maxWidth: 560),
                                    child: MiniPlayerBar(controller: controller),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      if (canShowRightPanel) ...[
                        const SizedBox(width: 6),
                        // Interactive vertical drag handle + toggle pill (drag right to hide, drag left to show)
                        MouseRegion(
                          cursor: SystemMouseCursors.resizeLeftRight,
                          child: GestureDetector(
                            key: const Key('desktop_now_playing_drag_handle'),
                            behavior: HitTestBehavior.opaque,
                            onHorizontalDragStart: (_) => _panelDragAccumDx = 0,
                            onHorizontalDragUpdate: (d) {
                              _panelDragAccumDx += d.delta.dx;
                            },
                            onHorizontalDragEnd: (d) {
                              final vx = d.primaryVelocity ?? 0;
                              if (_nowPlayingExpanded &&
                                  (_panelDragAccumDx > 36 || vx > 220)) {
                                setState(() => _nowPlayingExpanded = false);
                              } else if (!_nowPlayingExpanded &&
                                  (_panelDragAccumDx < -36 || vx < -220)) {
                                setState(() => _nowPlayingExpanded = true);
                              }
                              _panelDragAccumDx = 0;
                            },
                            child: Center(
                              child: Tooltip(
                                message: _nowPlayingExpanded
                                    ? 'Kéo sang phải hoặc bấm để ẩn khung Đang phát'
                                    : 'Kéo sang trái hoặc bấm để hiện khung Đang phát',
                                child: InkWell(
                                  key: const Key('desktop_now_playing_toggle_btn'),
                                  borderRadius: BorderRadius.circular(18),
                                  onTap: _toggleNowPlayingPanel,
                                  child: Container(
                                    width: 22,
                                    height: 82,
                                    decoration: BoxDecoration(
                                      color: p.surfaceGlass,
                                      borderRadius: BorderRadius.circular(18),
                                      border: Border.all(color: p.border),
                                    ),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          _nowPlayingExpanded
                                              ? Icons.chevron_right_rounded
                                              : Icons.chevron_left_rounded,
                                          size: 16,
                                          color: p.ink,
                                        ),
                                        const SizedBox(height: 2),
                                        Container(
                                          width: 3,
                                          height: 22,
                                          decoration: BoxDecoration(
                                            color: p.muted.withValues(alpha: 0.5),
                                            borderRadius:
                                                BorderRadius.circular(99),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 260),
                          curve: Curves.easeOutCubic,
                          width: _nowPlayingExpanded ? 326 : 0,
                          child: ClipRect(
                            child: OverflowBox(
                              alignment: Alignment.centerLeft,
                              minWidth: 326,
                              maxWidth: 326,
                              child: _nowPlayingExpanded
                                  ? Padding(
                                      padding: const EdgeInsets.only(left: 8),
                                      child: _DesktopNowPlayingPanel(
                                        controller: controller,
                                        onHidePanel: _toggleNowPlayingPanel,
                                      ),
                                    )
                                  : const SizedBox.shrink(),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              );
            }

            // Mobile & Tablet Shell with 4-item Frosted Rounded Pill Bar
            return Stack(
              children: [
                IndexedStack(
                  index: currentTab,
                  children: screens,
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        MiniPlayerBar(controller: controller),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
                          child: Builder(
                            builder: (ctx) {
                              final wp = DreamWallpaperScope.maybeOf(ctx);
                              final wpActive = wp != null && wp.isWallpaperActive;
                              return Container(
                                key: const Key('rounded_bottom_nav_bar'),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: wpActive
                                      ? const Color(0xFF0B0D14).withValues(
                                          alpha: (wp.glassOpacity + 0.42)
                                              .clamp(0.58, 0.86),
                                        )
                                      : p.navBarBg.withValues(alpha: 0.92),
                                  borderRadius: BorderRadius.circular(30),
                                  border: Border.all(
                                    color: wpActive
                                        ? Colors.white.withValues(alpha: 0.18)
                                        : p.border.withValues(alpha: 0.85),
                                    width: 0.9,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.36),
                                      blurRadius: 14,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceAround,
                                  children: [
                                    _RoundedNavItem(
                                      icon: Icons.home_outlined,
                                      activeIcon: Icons.home_rounded,
                                      label: 'Khám phá',
                                      selected: currentTab == 0,
                                      onTap: () => controller.setTab(0),
                                    ),
                                    _RoundedNavItem(
                                      icon: Icons.search_rounded,
                                      activeIcon: Icons.search_rounded,
                                      label: 'Tìm kiếm',
                                      selected: currentTab == 1,
                                      onTap: () => controller.setTab(1),
                                    ),
                                    _RoundedNavItem(
                                      icon: Icons.library_music_outlined,
                                      activeIcon: Icons.library_music_rounded,
                                      label: 'Thư viện',
                                      selected: currentTab == 2,
                                      onTap: () => controller.setTab(2),
                                    ),
                                    _RoundedNavItem(
                                      icon: Icons.person_outline_rounded,
                                      activeIcon: Icons.person_rounded,
                                      label: 'Cá nhân',
                                      selected: currentTab == 3,
                                      onTap: () => controller.setTab(3),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _DesktopVioletSidebar extends StatelessWidget {
  const _DesktopVioletSidebar({
    required this.controller,
    required this.currentTab,
  });

  final DreamAppController controller;
  final int currentTab;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    final wpActive = DreamWallpaperScope.maybeOf(context)?.isWallpaperActive ?? false;
    final items = [
      (0, Icons.home_outlined, Icons.home_rounded, 'Khám phá'),
      (1, Icons.search_rounded, Icons.search_rounded, 'Tìm kiếm'),
      (2, Icons.library_music_outlined, Icons.library_music_rounded, 'Thư viện'),
      (3, Icons.person_outline_rounded, Icons.person_rounded, 'Cá nhân'),
    ];

    return DreamGlassCard(
      borderRadius: 28,
      padding: const EdgeInsets.all(16),
      child: SizedBox(
        width: 204,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    gradient: wpActive ? null : DreamColors.violetAccentGradient,
                    color: wpActive ? p.accent : null,
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: (wpActive ? p.accent : DreamColors.violet)
                            .withValues(alpha: 0.28),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.auto_awesome_rounded,
                    color: wpActive ? p.accentInk : Colors.white,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Dream',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                          color: p.ink,
                        ),
                      ),
                      Text(
                        wpActive ? 'Personalization' : 'Violet Silk',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: p.muted,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 22),
            ...items.map((item) {
              final selected = currentTab == item.$1;
              return Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => controller.setTab(item.$1),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      gradient: selected && !wpActive
                          ? DreamColors.violetAccentGradient
                          : null,
                      color: selected && wpActive ? p.accent : null,
                      borderRadius: BorderRadius.circular(16),
                      boxShadow: selected
                          ? [
                              BoxShadow(
                                color: (wpActive ? p.accent : DreamColors.violet)
                                    .withValues(alpha: 0.24),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ]
                          : null,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          selected ? item.$3 : item.$2,
                          size: 20,
                          color: selected
                              ? (wpActive ? p.accentInk : Colors.white)
                              : p.muted,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            item.$4,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight:
                                  selected ? FontWeight.w800 : FontWeight.w600,
                              color: selected
                                  ? (wpActive ? p.accentInk : Colors.white)
                                  : p.muted,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
            const Spacer(),
            Divider(color: p.border, height: 24),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => UploadTrackScreen(controller: controller),
                    ),
                  );
                },
                style: FilledButton.styleFrom(
                  backgroundColor: p.accentSoft,
                  foregroundColor: p.accentSoftInk,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                icon: const Icon(Icons.upload_rounded, size: 18),
                label: const Text(
                  'Tải nhạc lên',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              SettingsScreen(controller: controller),
                        ),
                      );
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.settings_outlined,
                            size: 18,
                            color: p.muted,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Cài đặt',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: p.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: p.isDark ? 'Chế độ Sáng' : 'Chế độ Tối',
                  onPressed: controller.toggleDarkMode,
                  icon: Icon(
                    p.isDark
                        ? Icons.light_mode_rounded
                        : Icons.dark_mode_rounded,
                    size: 18,
                    color: p.accent,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DesktopNowPlayingPanel extends StatefulWidget {
  const _DesktopNowPlayingPanel({
    required this.controller,
    this.onHidePanel,
  });

  final DreamAppController controller;
  final VoidCallback? onHidePanel;

  @override
  State<_DesktopNowPlayingPanel> createState() =>
      _DesktopNowPlayingPanelState();
}

class _DesktopNowPlayingPanelState extends State<_DesktopNowPlayingPanel> {
  double? _scrubValue;
  double _panelSwipeDx = 0;

  DreamAppController get controller => widget.controller;

  String _fmtMs(int ms) {
    final totalSec = (ms ~/ 1000).clamp(0, 35999);
    final min = totalSec ~/ 60;
    final sec = (totalSec % 60).toString().padLeft(2, '0');
    return '$min:$sec';
  }

  void _openFullPlayer(BuildContext context) {
    showDreamFullPlayerSheet(context, controller);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    final track = controller.currentTrack;

    if (track == null) {
      return DreamGlassCard(
        borderRadius: 28,
        padding: const EdgeInsets.all(16),
        child: SizedBox(
          width: 286,
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'ĐANG PHÁT',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 1.0,
                      color: p.accent,
                    ),
                  ),
                  if (widget.onHidePanel != null)
                    IconButton(
                      tooltip: 'Ẩn khung Đang phát',
                      padding: EdgeInsets.zero,
                      constraints:
                          const BoxConstraints(minWidth: 28, minHeight: 28),
                      onPressed: widget.onHidePanel,
                      icon: Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: p.muted,
                      ),
                    ),
                ],
              ),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 68,
                      height: 68,
                      decoration: BoxDecoration(
                        color: p.accentSoft,
                        borderRadius: BorderRadius.circular(22),
                      ),
                      child: Icon(
                        Icons.music_note_rounded,
                        color: p.accent,
                        size: 32,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Chưa có bài đang phát',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: p.ink,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Chọn một bài hát bất kỳ bên trái để bắt đầu thưởng thức âm nhạc.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12.5, color: p.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final ambient = DreamArtwork.ambientColorsForSeed(track.id);
    final hasCover = track.coverUrl.trim().isNotEmpty;
    final wp = DreamWallpaperScope.maybeOf(context);
    final useCustomGlass = wp != null && wp.isWallpaperActive;

    return GestureDetector(
      onHorizontalDragStart: (_) => _panelSwipeDx = 0,
      onHorizontalDragUpdate: (d) => _panelSwipeDx += d.delta.dx,
      onHorizontalDragEnd: (d) {
        final vx = d.primaryVelocity ?? 0;
        if ((_panelSwipeDx > 70 || vx > 320) && widget.onHidePanel != null) {
          widget.onHidePanel!();
        }
        _panelSwipeDx = 0;
      },
      child: Container(
        key: const Key('desktop_now_playing_panel'),
        width: 318,
        decoration: BoxDecoration(
          color: useCustomGlass ? p.surfaceGlass : null,
          borderRadius: BorderRadius.circular(28),
          border: Border.all(
            color: useCustomGlass
                ? p.border
                : Colors.white.withValues(alpha: 0.16),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.28),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // When custom wallpaper is active, keep lightweight frosted glass (zero extra blur pass).
              // Otherwise render lightweight cached song-cover glow in a RepaintBoundary.
              if (!useCustomGlass)
                Positioned.fill(
                  child: RepaintBoundary(
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (hasCover)
                          Transform.scale(
                            scale: 1.08,
                            child: ImageFiltered(
                              imageFilter:
                                  ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                              child: CachedNetworkImage(
                                imageUrl: track.coverUrl.trim(),
                                fit: BoxFit.cover,
                                memCacheWidth: 160,
                                filterQuality: FilterQuality.low,
                                width: double.infinity,
                                height: double.infinity,
                                placeholder: (_, _) => DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: ambient,
                                    ),
                                  ),
                                ),
                                errorWidget: (_, _, _) => DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: LinearGradient(
                                      begin: Alignment.topCenter,
                                      end: Alignment.bottomCenter,
                                      colors: ambient,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          )
                        else
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: ambient,
                              ),
                            ),
                          ),
                        DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.36),
                                Colors.black.withValues(alpha: 0.54),
                                Colors.black.withValues(alpha: 0.76),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'ĐANG PHÁT',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.0,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            TextButton(
                              key: const Key('desktop_now_playing_expand_btn'),
                              onPressed: () => _openFullPlayer(context),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              child: const Text(
                                'Mở rộng ↗',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white70,
                                ),
                              ),
                            ),
                            if (widget.onHidePanel != null)
                              IconButton(
                                tooltip: 'Ẩn khung Đang phát',
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 26,
                                  minHeight: 26,
                                ),
                                onPressed: widget.onHidePanel,
                                icon: const Icon(
                                  Icons.chevron_right_rounded,
                                  size: 20,
                                  color: Colors.white70,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Center(
                      child: GestureDetector(
                        onTap: () => _openFullPlayer(context),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.42),
                                blurRadius: 24,
                                offset: const Offset(0, 10),
                              ),
                            ],
                          ),
                          child: DreamArtwork(
                            seed: track.id,
                            imageUrl: track.coverUrl,
                            width: 212,
                            height: 212,
                            borderRadius: 24,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Expanded(
                          child: GestureDetector(
                            onTap: () => _openFullPlayer(context),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  track.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  track.artistName,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    color: Colors.white70,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: controller.toggleLikeCurrentTrack,
                          icon: Icon(
                            track.isLiked
                                ? Icons.favorite_rounded
                                : Icons.favorite_border_rounded,
                            color: track.isLiked
                                ? DreamColors.orchid
                                : Colors.white70,
                            size: 21,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    // Interactive Seek/Scrubbing Slider (Tua nhạc trực tiếp)
                    ValueListenableBuilder<int>(
                      valueListenable: controller.positionMsNotifier,
                      builder: (context, posMs, _) {
                        final totalMs =
                            track.durationMs > 0 ? track.durationMs : 180000;
                        final effectiveMs = _scrubValue != null
                            ? (_scrubValue! * totalMs).round()
                            : posMs;
                        final pct =
                            (_scrubValue ?? (posMs / totalMs)).clamp(0.0, 1.0);
                        return Column(
                          children: [
                            SliderTheme(
                              data: SliderTheme.of(context).copyWith(
                                activeTrackColor: DreamColors.orchid,
                                inactiveTrackColor: Colors.white24,
                                thumbColor: Colors.white,
                                overlayColor:
                                    DreamColors.orchid.withValues(alpha: 0.22),
                                trackHeight: 3.5,
                                thumbShape: const RoundSliderThumbShape(
                                  enabledThumbRadius: 5.5,
                                ),
                                overlayShape: const RoundSliderOverlayShape(
                                  overlayRadius: 12,
                                ),
                              ),
                              child: Slider(
                                key: const Key('desktop_panel_seek_slider'),
                                value: pct,
                                onChanged: (v) {
                                  setState(() => _scrubValue = v);
                                },
                                onChangeEnd: (v) {
                                  setState(() => _scrubValue = null);
                                  controller.seekTo((v * totalMs).round());
                                },
                              ),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  _fmtMs(effectiveMs),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.white70,
                                  ),
                                ),
                                Text(
                                  _fmtMs(totalMs),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: Colors.white70,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        IconButton(
                          tooltip: 'Phát ngẫu nhiên',
                          onPressed: controller.toggleShuffle,
                          icon: Icon(
                            Icons.shuffle_rounded,
                            size: 19,
                            color: controller.isShuffleEnabled
                                ? DreamColors.orchid
                                : Colors.white70,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Bài trước',
                          onPressed: controller.skipPrevious,
                          icon: const Icon(
                            Icons.skip_previous_rounded,
                            size: 24,
                            color: Colors.white,
                          ),
                        ),
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            gradient: DreamColors.violetAccentGradient,
                            shape: BoxShape.circle,
                            boxShadow: [
                              BoxShadow(
                                color:
                                    DreamColors.violet.withValues(alpha: 0.4),
                                blurRadius: 14,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: IconButton(
                            onPressed: controller.togglePlayPause,
                            icon: Icon(
                              controller.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 24,
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Bài tiếp theo',
                          onPressed: controller.skipNext,
                          icon: const Icon(
                            Icons.skip_next_rounded,
                            size: 24,
                            color: Colors.white,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Lặp lại',
                          onPressed: controller.cycleRepeatMode,
                          icon: Icon(
                            controller.repeatMode == DreamRepeatMode.one
                                ? Icons.repeat_one_rounded
                                : Icons.repeat_rounded,
                            size: 19,
                            color: controller.repeatMode != DreamRepeatMode.off
                                ? DreamColors.orchid
                                : Colors.white70,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.28),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.14),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(
                                  Icons.lyrics_outlined,
                                  size: 15,
                                  color: DreamColors.orchid,
                                ),
                                SizedBox(width: 6),
                                Text(
                                  'Lời bài hát',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Expanded(
                              child: controller.currentLyrics.isEmpty
                                  ? Center(
                                      child: TextButton(
                                        onPressed: () =>
                                            _openFullPlayer(context),
                                        child: const Text(
                                          'Chưa có lời bài hát.\nBấm "Mở rộng" để xem hoặc thêm lời.',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 12,
                                            color: Colors.white70,
                                          ),
                                        ),
                                      ),
                                    )
                                  : ListView.builder(
                                      itemCount:
                                          controller.currentLyrics.length,
                                      itemBuilder: (_, idx) {
                                        final line =
                                            controller.currentLyrics[idx];
                                        return Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 6),
                                          child: Text(
                                            line.line,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              height: 1.4,
                                              color: Colors.white
                                                  .withValues(alpha: 0.88),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DreamRefreshNavigatorObserver extends NavigatorObserver {
  _DreamRefreshNavigatorObserver(this.controller);

  final DreamAppController controller;

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) {
    super.didPop(route, previousRoute);
    if (route is PageRoute && previousRoute is PageRoute) {
      Future.microtask(controller.refreshAll);
    }
  }
}

class _RoundedNavItem extends StatelessWidget {
  const _RoundedNavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    final wp = DreamWallpaperScope.maybeOf(context);
    final wpActive = wp != null && wp.isWallpaperActive;
    final activeFg = wpActive
        ? Colors.white
        : (p.isDark ? p.accentInk : Colors.white);

    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          decoration: BoxDecoration(
            gradient: selected && !p.isDark && !wpActive
                ? DreamColors.violetAccentGradient
                : null,
            color: selected
                ? (wpActive
                    ? Colors.white.withValues(alpha: 0.16)
                    : (p.isDark ? p.accent : Colors.transparent))
                : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
            border: selected && wpActive
                ? Border.all(
                    color: Colors.white.withValues(alpha: 0.30),
                    width: 0.9,
                  )
                : null,
            boxShadow: selected && !wpActive
                ? [
                    BoxShadow(
                      color: DreamColors.violet.withValues(alpha: 0.24),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected ? activeIcon : icon,
                size: 20,
                color: selected ? activeFg : p.muted,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? activeFg : p.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
