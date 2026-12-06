import 'package:material_ui/material_ui.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_artwork.dart';
import '../widgets/profile_visibility_tracks_card.dart';
import 'account_security_screen.dart';
import 'plus_payment_screen.dart';
import 'settings_screen.dart';
import 'upload_track_screen.dart';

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
                    ? Icon(Icons.check_rounded, color: p.isDark ? DreamColors.lime : p.ink)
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
                    ? Icon(Icons.check_rounded, color: p.isDark ? DreamColors.lime : p.ink)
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
            Row(
              children: [
                DreamArtwork(
                  seed: user.id,
                  imageUrl: user.avatarUrl,
                  width: 72,
                  height: 72,
                  borderRadius: 36,
                  icon: Icons.person_rounded,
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
                              builder: (_) => AccountSecurityScreen(controller: controller),
                            ),
                          );
                        },
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: p.surfaceSoft,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            'Chỉnh sửa hồ sơ ↗',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: p.ink,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              padding: const EdgeInsets.symmetric(vertical: 16),
              decoration: BoxDecoration(
                color: p.surfaceSoft,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  _StatColumn(value: '${user.playlistCount}', label: 'Playlist'),
                  _StatColumn(value: '${user.likedTrackCount}', label: 'Bài yêu thích'),
                  _StatColumn(value: '${user.followingCount}', label: 'Đang theo dõi'),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: DreamColors.darkCard,
                borderRadius: BorderRadius.circular(20),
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
                                ? DreamColors.lime
                                : Colors.white.withValues(alpha: 0.55),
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
                    'Không quảng cáo. Nhạc chất lượng cao.',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.72),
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
                      backgroundColor: user.isPlus ? Colors.white24 : DreamColors.lime,
                      foregroundColor: user.isPlus ? Colors.white : DreamColors.ink,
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
            _SettingRow(
              key: const Key('profile_settings_row'),
              icon: Icons.tune_rounded,
              title: 'Cài đặt ứng dụng (Sáng / Tối & Jamendo)',
              trailingText: controller.isDarkMode ? 'Tối' : 'Sáng',
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => SettingsScreen(controller: controller),
                  ),
                );
              },
            ),
            _SettingRow(
              key: const Key('profile_listen_together_row'),
              icon: Icons.groups_rounded,
              title: 'Nghe nhạc cùng nhau (Nhóm)',
              trailingText: controller.activeRoom != null
                  ? controller.activeRoom!.name
                  : '${controller.availableRooms.length} phòng',
              onTap: () => controller.setTab(2),
            ),
            _SettingRow(
              key: const Key('account_security_row'),
              icon: Icons.person_outline_rounded,
              title: 'Tài khoản & bảo mật',
              trailingText: 'Thông tin & mật khẩu',
              onTap: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AccountSecurityScreen(controller: controller),
                  ),
                );
              },
            ),
            _SettingRow(
              icon: Icons.graphic_eq_rounded,
              title: 'Chất lượng âm thanh',
              trailingText: qualityText,
              onTap: () => _showQualitySheet(context),
            ),
            _SettingRow(
              icon: Icons.timer_outlined,
              title: 'Hẹn giờ tắt nhạc',
              trailingText: timerText,
              onTap: () => _showSleepTimerSheet(context),
            ),
            _SettingRow(
              icon: Icons.help_outline_rounded,
              title: 'Trợ giúp & phản hồi',
              trailingText: '',
              onTap: () {},
            ),
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                key: const Key('logout_btn'),
                onPressed: controller.logout,
                icon: const Icon(Icons.logout_rounded, size: 18),
                label: const Text(
                  'Đăng xuất',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: p.dangerBg,
                  foregroundColor: Colors.redAccent,
                  shape: const StadiumBorder(),
                  elevation: 0,
                ),
              ),
            ),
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
  });

  final IconData icon;
  final String title;
  final String trailingText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(icon, color: p.ink, size: 22),
      title: Text(
        title,
        style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: p.ink),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trailingText.isNotEmpty)
            Text(
              trailingText,
              style: TextStyle(fontSize: 13, color: p.muted),
            ),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right_rounded, color: p.muted),
        ],
      ),
      onTap: onTap,
    );
  }
}
