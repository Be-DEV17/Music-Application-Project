import 'package:just_audio_background/just_audio_background.dart';
import 'package:material_ui/material_ui.dart';
import 'screens/auth_screen.dart';
import 'screens/discover_screen.dart';
import 'screens/library_screen.dart';
import 'screens/listen_together_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/search_screen.dart';
import 'services/dream_api_client.dart';
import 'state/dream_app_controller.dart';
import 'theme/dream_theme.dart';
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
        return MaterialApp(
          title: 'Dream Music',
          debugShowCheckedModeBanner: false,
          theme: buildDreamTheme(isDark: false),
          darkTheme: buildDreamTheme(isDark: true),
          themeMode: widget.controller.isDarkMode ? ThemeMode.dark : ThemeMode.light,
          navigatorObservers: [_navObserver],
          home: !widget.controller.isAuthenticated
              ? AuthScreen(controller: widget.controller)
              : DreamHomeShell(controller: widget.controller),
        );
      },
    );
  }
}

class DreamHomeShell extends StatelessWidget {
  const DreamHomeShell({super.key, required this.controller});

  final DreamAppController controller;

  @override
  Widget build(BuildContext context) {
    final screens = [
      DiscoverScreen(controller: controller),
      SearchScreen(controller: controller),
      ListenTogetherScreen(controller: controller),
      LibraryScreen(controller: controller),
      ProfileScreen(controller: controller),
    ];

    final p = context.dream;
    return Scaffold(
      backgroundColor: p.background,
      body: Stack(
        children: [
          IndexedStack(
            index: controller.currentTabIndex,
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
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
                    child: Container(
                      key: const Key('rounded_bottom_nav_bar'),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                      decoration: BoxDecoration(
                        color: p.navBarBg.withValues(alpha: 0.96),
                        borderRadius: BorderRadius.circular(32),
                        border: Border.all(color: p.border.withValues(alpha: 0.9)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: p.isDark ? 0.35 : 0.1),
                            blurRadius: 18,
                            offset: const Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: [
                          _RoundedNavItem(
                            icon: Icons.home_outlined,
                            activeIcon: Icons.home_rounded,
                            label: 'Khám phá',
                            selected: controller.currentTabIndex == 0,
                            onTap: () => controller.setTab(0),
                          ),
                          _RoundedNavItem(
                            icon: Icons.search_rounded,
                            activeIcon: Icons.search_rounded,
                            label: 'Tìm kiếm',
                            selected: controller.currentTabIndex == 1,
                            onTap: () => controller.setTab(1),
                          ),
                          _RoundedNavItem(
                            icon: Icons.groups_outlined,
                            activeIcon: Icons.groups_rounded,
                            label: 'Nghe chung',
                            selected: controller.currentTabIndex == 2,
                            onTap: () => controller.setTab(2),
                          ),
                          _RoundedNavItem(
                            icon: Icons.library_music_outlined,
                            activeIcon: Icons.library_music_rounded,
                            label: 'Thư viện',
                            selected: controller.currentTabIndex == 3,
                            onTap: () => controller.setTab(3),
                          ),
                          _RoundedNavItem(
                            icon: Icons.person_outline_rounded,
                            activeIcon: Icons.person_rounded,
                            label: 'Cá nhân',
                            selected: controller.currentTabIndex == 4,
                            onTap: () => controller.setTab(4),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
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
    final activeBg = p.isDark
        ? DreamColors.lime.withValues(alpha: 0.2)
        : DreamColors.lime.withValues(alpha: 0.52);
    final activeFg = p.isDark ? DreamColors.lime : DreamColors.ink;

    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          decoration: BoxDecoration(
            color: selected ? activeBg : Colors.transparent,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                selected ? activeIcon : icon,
                size: 21,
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
