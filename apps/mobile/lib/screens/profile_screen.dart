import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import '../services/dream_desktop_install.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_artwork.dart';
import '../widgets/dream_desktop_install_dialog.dart';
import '../widgets/dream_smooth_background.dart';
import '../widgets/profile_visibility_tracks_card.dart';
import 'account_security_screen.dart';
import 'admin_panel_screen.dart';
import 'listen_together_screen.dart';
import 'plus_payment_screen.dart';
import 'settings_screen.dart';
import 'upload_track_screen.dart';
import 'wallpaper_studio_screen.dart';
import 'wrapped_screen.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.controller});

  final DreamAppController controller;

  Future<void> _showQualitySheet(BuildContext context) async {
    const qualities = [
      ('auto', 'Tự động'),
      ('standard', 'Tiêu chuẩn (128 kbps)'),
      ('high', 'Cao (256 kbps)'),
      ('lossless', 'Lossless (FLAC)'),
    ];
    final p = context.dream;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.surface,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Chất lượng âm thanh',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.ink),
              ),
            ),
            ...qualities.map(
              (q) => ListTile(
                title: Text(q.$2, style: TextStyle(color: p.ink)),
                trailing: controller.user?.audioQuality == q.$1
                    ? Icon(Icons.check_rounded, color: p.accent)
                    : null,
                onTap: () {
                  controller.updateAudioQuality(q.$1);
                  Navigator.of(ctx).pop();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showSleepTimerSheet(BuildContext context) async {
    const timers = [
      (0, 'Tắt hẹn giờ'),
      (15, '15 phút'),
      (30, '30 phút'),
      (60, '60 phút'),
    ];
    final p = context.dream;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.surface,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(
                'Hẹn giờ tắt nhạc',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.ink),
              ),
            ),
            ...timers.map(
              (t) => ListTile(
                title: Text(t.$2, style: TextStyle(color: p.ink)),
                trailing: controller.user?.sleepTimerMinutes == t.$1
                    ? Icon(Icons.check_rounded, color: p.accent)
                    : null,
                onTap: () {
                  controller.updateSleepTimer(t.$1);
                  Navigator.of(ctx).pop();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = controller.user;
    if (user == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final p = context.dream;
    final qualityText = switch (user.audioQuality) {
      'standard' => 'Tiêu chuẩn',
      'high' => 'Cao',
      'lossless' => 'Lossless',
      _ => 'Tự động',
    };
    final timerText = user.sleepTimerMinutes > 0
        ? '${user.sleepTimerMinutes} phút'
        : 'Đang tắt';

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
                        'Cá nhân',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1.0,
                          color: p.ink,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Thế giới âm nhạc của riêng bạn.',
                        style: TextStyle(fontSize: 13.5, color: p.muted),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: p.surfaceSoft,
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    key: const Key('header_settings_btn'),
                    tooltip: 'Cài đặt',
                    padding: EdgeInsets.zero,
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => SettingsScreen(controller: controller),
                        ),
                      );
                    },
                    icon: Icon(Icons.settings_outlined, size: 20, color: p.ink),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: p.dangerBg,
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    key: const Key('header_logout_btn'),
                    tooltip: 'Đăng xuất',
                    padding: EdgeInsets.zero,
                    onPressed: controller.logout,
                    icon: const Icon(Icons.logout_rounded, size: 20, color: Colors.redAccent),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            DreamGlassCard(
              borderRadius: 24,
              padding: const EdgeInsets.all(18),
              child: Column(
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(2.5),
                        decoration: const BoxDecoration(
                          gradient: DreamColors.violetAccentGradient,
                          shape: BoxShape.circle,
                        ),
                        child: DreamArtwork(
                          seed: user.id,
                          imageUrl: user.avatarUrl,
                          width: 68,
                          height: 68,
                          borderRadius: 34,
                          icon: Icons.person_rounded,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user.displayName,
                              style: TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                                color: p.ink,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '@${user.handle}',
                              style: TextStyle(fontSize: 13, color: p.muted),
                            ),
                            const SizedBox(height: 8),
                            InkWell(
                              key: const Key('edit_profile_btn'),
                              borderRadius: BorderRadius.circular(20),
                              onTap: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) =>
                                        AccountSecurityScreen(controller: controller),
                                  ),
                                );
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: p.accentSoft,
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  'Chỉnh sửa hồ sơ ↗',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: p.accentSoftInk,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      color: p.surfaceSoft.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Row(
                      children: [
                        _StatColumn(value: '${user.playlistCount}', label: 'Playlist'),
                        _StatColumn(
                          value: '${user.likedTrackCount}',
                          label: 'Bài yêu thích',
                        ),
                        _StatColumn(
                          value: '${user.followingCount}',
                          label: 'Đang theo dõi',
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            InkWell(
              key: const Key('open_wrapped_btn'),
              borderRadius: BorderRadius.circular(22),
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => DreamWrappedScreen(controller: controller),
                  ),
                );
              },
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                decoration: BoxDecoration(
                  gradient: DreamColors.violetHeroGradient,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: DreamColors.violet.withValues(alpha: 0.28),
                      blurRadius: 18,
                      offset: const Offset(0, 8),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(
                        Icons.auto_graph_rounded,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Dream Wrapped • Gu nghe của bạn',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Xem tổng phút nghe, Top nghệ sĩ & Top bài hát',
                            style: TextStyle(color: Colors.white70, fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: Colors.white),
                  ],
                ),
              ),
            ),
            if (controller.publicConfig.billingEnabled) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(0xFF1E113A), Color(0xFF3B1A7A)],
                  ),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: DreamColors.violetLight.withValues(alpha: 0.28),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Expanded(
                          child: Text(
                            'Dream.plus',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            user.isPlus ? 'ĐANG HOẠT ĐỘNG' : 'NGHE TRỌN CẢM XÚC',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: user.isPlus
                                  ? DreamColors.violetLight
                                  : Colors.white.withValues(alpha: 0.65),
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Không quảng cáo. Nhạc chất lượng cao Lossless.',
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.78),
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton(
                      key: const Key('upgrade_plus_btn'),
                      onPressed: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => PlusPaymentScreen(controller: controller),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: user.isPlus ? Colors.white24 : Colors.white,
                        foregroundColor:
                            user.isPlus ? Colors.white : DreamColors.violetDeep,
                        shape: const StadiumBorder(),
                        elevation: 0,
                      ),
                      child: Text(
                        user.isPlus ? 'Đã kích hoạt Plus ✓' : 'Khám phá Plus →',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 20),
            ProfileVisibilityTracksCard(
              controller: controller,
              keyPrefix: 'profile',
              title: 'Nhạc trong Profile của tôi',
              onUploadTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => UploadTrackScreen(controller: controller),
                  ),
                );
              },
            ),
            const SizedBox(height: 22),
            Text(
              'Trải nghiệm của bạn',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: p.ink,
              ),
            ),
            const SizedBox(height: 8),
            DreamGlassCard(
              borderRadius: 22,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              child: Column(
                children: [
                  _SettingRow(
                    key: const Key('profile_listen_together_row'),
                    icon: Icons.groups_rounded,
                    title: 'Nghe nhạc cùng nhau (Nhóm)',
                    trailingText: controller.activeRoom != null
                        ? controller.activeRoom!.name
                        : '${controller.availableRooms.length} phòng',
                    highlight: true,
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              ListenTogetherScreen(controller: controller),
                        ),
                      );
                    },
                  ),
                  Divider(height: 1, color: p.border),
                  _SettingRow(
                    key: const Key('profile_wallpaper_row'),
                    icon: controller.isCurrentWallpaperVideo
                        ? Icons.movie_filter_rounded
                        : Icons.wallpaper_rounded,
                    title: 'Thay đổi hình nền (Ảnh / Video)',
                    trailingText: controller.isWallpaperActive
                        ? (controller.isCurrentWallpaperVideo
                            ? (controller.wallpaperMotionEnabled
                                ? 'Nền động'
                                : 'Ảnh tĩnh')
                            : 'Đang bật')
                        : 'Mặc định',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              WallpaperStudioScreen(controller: controller),
                        ),
                      );
                    },
                  ),
                  Divider(height: 1, color: p.border),
                  if (kIsWeb && !isDesktopPwaStandalone()) ...[
                    _SettingRow(
                      key: const Key('profile_install_desktop_row'),
                      icon: Icons.desktop_windows_rounded,
                      title: 'Cài ứng dụng trên Desktop',
                      trailingText: 'Windows / Mac',
                      onTap: () => handleDesktopAppInstallTap(
                        context,
                        appUrl: controller.api.baseUrl,
                      ),
                    ),
                    Divider(height: 1, color: p.border),
                  ],
                  if (user.isAdmin && controller.publicConfig.adminDashboardEnabled) ...[
                    _SettingRow(
                      key: const Key('profile_admin_panel_row'),
                      icon: Icons.admin_panel_settings_rounded,
                      title: 'Admin Dashboard • Thống kê & MoMo',
                      trailingText: 'Admin',
                      highlight: true,
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                AdminPanelScreen(controller: controller),
                          ),
                        );
                      },
                    ),
                    Divider(height: 1, color: p.border),
                  ],
                  _SettingRow(
                    key: const Key('profile_settings_row'),
                    icon: Icons.tune_rounded,
                    title: 'Cài đặt ứng dụng (Sáng / Tối & Máy chủ)',
                    trailingText: controller.isDarkMode ? 'Tối' : 'Sáng',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => SettingsScreen(controller: controller),
                        ),
                      );
                    },
                  ),
                  Divider(height: 1, color: p.border),
                  _SettingRow(
                    key: const Key('account_security_row'),
                    icon: Icons.person_outline_rounded,
                    title: 'Tài khoản & bảo mật',
                    trailingText: 'Thông tin & mật khẩu',
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              AccountSecurityScreen(controller: controller),
                        ),
                      );
                    },
                  ),
                  Divider(height: 1, color: p.border),
                  _SettingRow(
                    icon: Icons.graphic_eq_rounded,
                    title: 'Chất lượng âm thanh',
                    trailingText: qualityText,
                    onTap: () => _showQualitySheet(context),
                  ),
                  Divider(height: 1, color: p.border),
                  _SettingRow(
                    icon: Icons.timer_outlined,
                    title: 'Hẹn giờ tắt nhạc',
                    trailingText: timerText,
                    onTap: () => _showSleepTimerSheet(context),
                  ),
                  Divider(height: 1, color: p.border),
                  _SettingRow(
                    icon: Icons.help_outline_rounded,
                    title: 'Trợ giúp & phản hồi',
                    trailingText: '',
                    onTap: () {},
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Builder(
              builder: (ctx) {
                final isMobile = MediaQuery.sizeOf(ctx).width < 980;
                final wpActive =
                    DreamWallpaperScope.maybeOf(ctx)?.isWallpaperActive ??
                        false;
                final useMobileGlass = isMobile && wpActive;
                return SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton.icon(
                    key: const Key('logout_btn'),
                    onPressed: controller.logout,
                    icon: const Icon(Icons.logout_rounded, size: 18),
                    label: const Text(
                      'Đăng xuất',
                      style:
                          TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: useMobileGlass
                          ? Colors.redAccent.withValues(alpha: 0.16)
                          : p.dangerBg,
                      foregroundColor: Colors.redAccent,
                      shape: StadiumBorder(
                        side: useMobileGlass
                            ? BorderSide(
                                color: Colors.redAccent.withValues(alpha: 0.40),
                                width: 0.9,
                              )
                            : BorderSide.none,
                      ),
                      elevation: 0,
                    ),
                  ),
                );
              },
            ),
            if (MediaQuery.sizeOf(context).width < 980)
              const SizedBox(height: 36),
          ],
        ),
      ),
    );
  }
}

class _StatColumn extends StatelessWidget {
  const _StatColumn({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    return Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: p.ink,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            style: TextStyle(fontSize: 12, color: p.muted),
          ),
        ],
      ),
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({
    super.key,
    required this.icon,
    required this.title,
    required this.trailingText,
    required this.onTap,
    this.highlight = false,
  });

  final IconData icon;
  final String title;
  final String trailingText;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    final isMobile = MediaQuery.sizeOf(context).width < 980;
    final wpActive =
        DreamWallpaperScope.maybeOf(context)?.isWallpaperActive ?? false;
    final useMobileGlass = isMobile && wpActive;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          gradient: highlight && !useMobileGlass
              ? DreamColors.violetAccentGradient
              : null,
          color: useMobileGlass
              ? (highlight
                  ? DreamColors.violet.withValues(alpha: 0.34)
                  : Colors.white.withValues(alpha: 0.09))
              : (highlight ? null : p.accentSoft),
          borderRadius: BorderRadius.circular(11),
          border: useMobileGlass
              ? Border.all(
                  color: highlight
                      ? DreamColors.orchid.withValues(alpha: 0.50)
                      : Colors.white.withValues(alpha: 0.16),
                  width: 0.85,
                )
              : null,
        ),
        child: Icon(
          icon,
          color: highlight ? Colors.white : p.accentSoftInk,
          size: 19,
        ),
      ),
      title: Text(
        title,
        style: TextStyle(
          fontSize: 14,
          fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
          color: p.ink,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trailingText.isNotEmpty)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 110),
              child: Text(
                trailingText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
                  color: highlight ? p.accent : p.muted,
                ),
              ),
            ),
          const SizedBox(width: 4),
          Icon(
            Icons.chevron_right_rounded,
            color: highlight ? p.accent : p.muted,
          ),
        ],
      ),
      onTap: onTap,
    );
  }
}
