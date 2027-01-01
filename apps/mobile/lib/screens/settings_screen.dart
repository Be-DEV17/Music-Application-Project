import 'package:material_ui/material_ui.dart';
import '../services/dream_api_client.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import 'account_security_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.controller});

  final DreamAppController controller;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _serverUrlCtrl = TextEditingController();
  bool _testingServer = false;
  bool? _serverCheckOk;
  String? _serverCheckMsg;

  DreamAppController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _serverUrlCtrl.text = controller.api.baseUrl;
  }

  @override
  void dispose() {
    _serverUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveServerUrl() async {
    final next = DreamApiClient.normalizeServerUrl(_serverUrlCtrl.text);
    if (next.isEmpty) return;
    _serverUrlCtrl.text = next;
    final insecurePublic = DreamApiClient.isInsecurePublicHttp(next);
    await controller.setServerBaseUrl(next);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          insecurePublic
              ? 'Đã lưu ${controller.api.baseUrl} (Cảnh báo: nên chuyển sang https:// cho máy chủ công cộng)'
              : 'Đã lưu máy chủ: ${controller.api.baseUrl}',
        ),
      ),
    );
  }

  Future<void> _testServerUrl() async {
    setState(() {
      _testingServer = true;
      _serverCheckOk = null;
      _serverCheckMsg = null;
    });
    final res = await controller.api.checkServerHealth(_serverUrlCtrl.text);
    if (!mounted) return;
    if (res.normalizedUrl.isNotEmpty) {
      _serverUrlCtrl.text = res.normalizedUrl;
    }
    setState(() {
      _testingServer = false;
      _serverCheckOk = res.ok;
      _serverCheckMsg = res.message;
    });
  }

  Future<void> _showQualityPicker() async {
    final user = controller.user;
    if (user == null) return;
    final p = context.dream;
    final options = [
      ('auto', 'Tự động (Auto)', 'Điều chỉnh bitrate theo mạng'),
      ('high', 'Chất lượng cao (320kbps)', 'Âm thanh chi tiết, ít tốn dữ liệu'),
      ('lossless', 'Lossless FLAC', user.isPlus ? 'Đã mở khóa (Dream.plus)' : 'Cần gói Dream.plus'),
    ];

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Chất lượng âm thanh',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.ink),
            ),
            const SizedBox(height: 12),
            for (final opt in options)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(opt.$2, style: TextStyle(fontWeight: FontWeight.w700, color: p.ink)),
                subtitle: Text(opt.$3, style: TextStyle(fontSize: 12, color: p.muted)),
                trailing: user.audioQuality == opt.$1
                    ? const Icon(Icons.check_circle_rounded, color: DreamColors.lime)
                    : null,
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await controller.updateAudioQuality(opt.$1);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _showSleepTimerPicker() async {
    final p = context.dream;
    final options = [(0, 'Tắt hẹn giờ'), (15, '15 phút'), (30, '30 phút'), (45, '45 phút'), (60, '60 phút')];
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: p.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Hẹn giờ tắt nhạc',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.ink),
            ),
            const SizedBox(height: 12),
            for (final opt in options)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(opt.$2, style: TextStyle(fontWeight: FontWeight.w600, color: p.ink)),
                trailing: controller.user?.sleepTimerMinutes == opt.$1
                    ? const Icon(Icons.check_circle_rounded, color: DreamColors.lime)
                    : null,
                onTap: () {
                  Navigator.of(ctx).pop();
                  controller.updateSleepTimer(opt.$1);
                },
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final p = context.dream;
        final user = controller.user;
        final isDark = controller.isDarkMode;
        final timerMinutes = user?.sleepTimerMinutes ?? 0;

        return Scaffold(
          backgroundColor: p.background,
          appBar: AppBar(
            backgroundColor: p.background,
            foregroundColor: p.ink,
            title: Text(
              'Cài đặt',
              style: TextStyle(fontWeight: FontWeight.w800, color: p.ink),
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 40),
            children: [
              _SettingsSectionCard(
                title: 'Giao diện & Hiển thị',
                child: SwitchListTile(
                  key: const Key('settings_dark_mode_switch'),
                  contentPadding: EdgeInsets.zero,
                  value: isDark,
                  activeThumbColor: Colors.white,
                  activeTrackColor: p.accent,
                  secondary: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: p.accentSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                      color: p.accent,
                    ),
                  ),
                  title: Text(
                    'Chế độ Tối (Dark Mode)',
                    style: TextStyle(fontWeight: FontWeight.w700, color: p.ink),
                  ),
                  subtitle: Text(
                    isDark
                        ? 'Đang bật nền tối Midnight Amethyst'
                        : 'Đang bật nền sáng Violet Silk',
                    style: TextStyle(fontSize: 12.5, color: p.muted),
                  ),
                  onChanged: controller.setDarkMode,
                ),
              ),
              const SizedBox(height: 16),
              _SettingsSectionCard(
                title: 'Trải nghiệm phát nhạc',
                child: Column(
                  children: [
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.graphic_eq_rounded, color: p.ink),
                      title: Text('Chất lượng âm thanh',
                          style: TextStyle(fontWeight: FontWeight.w600, color: p.ink)),
                      trailing: Text(
                        (user?.audioQuality ?? 'high').toUpperCase(),
                        style: TextStyle(fontSize: 12.5, color: p.muted, fontWeight: FontWeight.w700),
                      ),
                      onTap: _showQualityPicker,
                    ),
                    Divider(height: 1, color: p.border),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.timer_outlined, color: p.ink),
                      title: Text('Hẹn giờ tắt nhạc',
                          style: TextStyle(fontWeight: FontWeight.w600, color: p.ink)),
                      trailing: Text(
                        timerMinutes > 0 ? '$timerMinutes phút' : 'Tắt',
                        style: TextStyle(
                          fontSize: 12.5,
                          color: timerMinutes > 0
                              ? (isDark ? DreamColors.lime : p.ink)
                              : p.muted,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      onTap: _showSleepTimerPicker,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              _SettingsSectionCard(
                title: 'Kết nối & Tài khoản',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Địa chỉ API Server',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: p.muted),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _serverUrlCtrl,
                            style: TextStyle(fontSize: 13, color: p.ink),
                            decoration: InputDecoration(
                              isDense: true,
                              filled: true,
                              fillColor: p.surfaceSoft,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: p.border),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: p.border),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          onPressed: _saveServerUrl,
                          style: FilledButton.styleFrom(
                            backgroundColor: DreamColors.lime,
                            foregroundColor: DreamColors.ink,
                          ),
                          child: const Text('Lưu', style: TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        OutlinedButton.icon(
                          key: const Key('settings_test_server_btn'),
                          onPressed: _testingServer ? null : _testServerUrl,
                          icon: _testingServer
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.wifi_tethering_rounded, size: 16),
                          label: const Text(
                            'Kiểm tra kết nối',
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                          ),
                        ),
                        if (_serverCheckMsg != null) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              _serverCheckMsg!,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: _serverCheckOk == true
                                    ? (isDark ? DreamColors.lime : Colors.green.shade700)
                                    : Colors.redAccent,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (user != null) ...[
                      const SizedBox(height: 10),
                      Divider(height: 1, color: p.border),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.shield_outlined, color: p.ink),
                        title: Text('Tài khoản & bảo mật',
                            style: TextStyle(fontWeight: FontWeight.w600, color: p.ink)),
                        trailing: Icon(Icons.chevron_right_rounded, color: p.muted),
                        onTap: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => AccountSecurityScreen(controller: controller),
                            ),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SettingsSectionCard extends StatelessWidget {
  const _SettingsSectionCard({
    required this.title,
    required this.child,
  });

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    return Material(
      color: p.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: p.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                fontSize: 15.5,
                fontWeight: FontWeight.w800,
                color: p.ink,
              ),
            ),
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}
