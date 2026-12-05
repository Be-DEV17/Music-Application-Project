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

void main() {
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
    return MaterialApp(
      title: 'Dream Music',
      debugShowCheckedModeBanner: false,
      theme: buildDreamTheme(),
      navigatorObservers: [_navObserver],
      home: AnimatedBuilder(
        animation: widget.controller,
        builder: (context, _) {
          if (!widget.controller.isAuthenticated) {
            return AuthScreen(controller: widget.controller);
          }
          return DreamHomeShell(controller: widget.controller);
        },
      ),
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

    return Scaffold(
      backgroundColor: DreamColors.background,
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
                    color: DreamColors.surface,
                    border: Border(
                      top: BorderSide(color: DreamColors.border.withValues(alpha: 0.8)),
                    ),
                  ),
                  child: BottomNavigationBar(
                    currentIndex: controller.currentTabIndex,
                    onTap: controller.setTab,
                    type: BottomNavigationBarType.fixed,
                    backgroundColor: DreamColors.surface,
                    elevation: 0,
                    selectedItemColor: DreamColors.ink,
                    unselectedItemColor: DreamColors.muted,
                    selectedFontSize: 11,
                    unselectedFontSize: 11,
                    selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w700),
                    items: const [
                      BottomNavigationBarItem(
                        icon: Icon(Icons.home_outlined),
                        activeIcon: Icon(Icons.home_rounded),
                        label: 'Khám phá',
                      ),
                      BottomNavigationBarItem(
                        icon: Icon(Icons.search_rounded),
                        label: 'Tìm kiếm',
                      ),
                      BottomNavigationBarItem(
                        icon: Icon(Icons.groups_outlined),
                        activeIcon: Icon(Icons.groups_rounded),
                        label: 'Nghe chung',
                      ),
                      BottomNavigationBarItem(
                        icon: Icon(Icons.library_music_outlined),
                        activeIcon: Icon(Icons.library_music_rounded),
                        label: 'Thư viện',
                      ),
                      BottomNavigationBarItem(
                        icon: Icon(Icons.person_outline_rounded),
                        activeIcon: Icon(Icons.person_rounded),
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
