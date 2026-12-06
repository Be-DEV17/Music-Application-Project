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
      KeyedSubtree(
        key: ValueKey('tab_0_${controller.tabRefreshEpochs[0]}'),
        child: DiscoverScreen(controller: controller),
      ),
      KeyedSubtree(
        key: ValueKey('tab_1_${controller.tabRefreshEpochs[1]}'),
        child: SearchScreen(controller: controller),
      ),
      KeyedSubtree(
        key: ValueKey('tab_2_${controller.tabRefreshEpochs[2]}'),
        child: ListenTogetherScreen(controller: controller),
      ),
      KeyedSubtree(
        key: ValueKey('tab_3_${controller.tabRefreshEpochs[3]}'),
        child: LibraryScreen(controller: controller),
      ),
      KeyedSubtree(
        key: ValueKey('tab_4_${controller.tabRefreshEpochs[4]}'),
        child: ProfileScreen(controller: controller),
      ),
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
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                MiniPlayerBar(controller: controller),
                Container(
                  decoration: BoxDecoration(
                    color: p.navBarBg,
                    border: Border(
                      top: BorderSide(color: p.border.withValues(alpha: 0.9)),
                    ),
                  ),
                  child: BottomNavigationBar(
                    currentIndex: controller.currentTabIndex,
                    onTap: controller.setTab,
                    type: BottomNavigationBarType.fixed,
                    backgroundColor: p.navBarBg,
                    elevation: 0,
                    selectedItemColor: p.isDark ? DreamColors.lime : p.ink,
                    unselectedItemColor: p.muted,
                    selectedFontSize: 11,
                    unselectedFontSize: 11,
                    selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w800),
                    items: const [
                      BottomNavigationBarItem(
                        icon: Icon(Icons.home_outlined),
                        activeIcon: _NavActiveIcon(icon: Icons.home_rounded),
                        label: 'Khám phá',
                      ),
                      BottomNavigationBarItem(
                        icon: Icon(Icons.search_rounded),
                        activeIcon: _NavActiveIcon(icon: Icons.search_rounded),
                        label: 'Tìm kiếm',
                      ),
                      BottomNavigationBarItem(
                        icon: Icon(Icons.groups_outlined),
                        activeIcon: _NavActiveIcon(icon: Icons.groups_rounded),
                        label: 'Nghe chung',
                      ),
                      BottomNavigationBarItem(
                        icon: Icon(Icons.library_music_outlined),
                        activeIcon: _NavActiveIcon(icon: Icons.library_music_rounded),
                        label: 'Thư viện',
                      ),
                      BottomNavigationBarItem(
                        icon: Icon(Icons.person_outline_rounded),
                        activeIcon: _NavActiveIcon(icon: Icons.person_rounded),
                        label: 'Cá nhân',
                      ),
                    ],
                  ),
                ),
              ],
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

class _NavActiveIcon extends StatelessWidget {
  const _NavActiveIcon({required this.icon});

  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final isDark = context.dream.isDark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: isDark
            ? DreamColors.lime.withValues(alpha: 0.16)
            : DreamColors.lime.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Icon(icon),
    );
  }
}
