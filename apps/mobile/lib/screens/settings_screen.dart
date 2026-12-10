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
  final _clientIdCtrl = TextEditingController();
  final _serverUrlCtrl = TextEditingController();
  String? _jamendoFeedback;
  bool _jamendoIsError = false;

  DreamAppController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _serverUrlCtrl.text = controller.api.baseUrl;
  }

  @override
  void dispose() {
    _clientIdCtrl.dispose();
    _serverUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _connectJamendo() async {
    final clean = _clientIdCtrl.text.trim();
    if (clean.isEmpty) {
      setState(() {
        _jamendoIsError = true;
        _jamendoFeedback = 'Vui lòng nhập Client ID từ developer.jamendo.com';
      });
      return;
    }
    setState(() {
      _jamendoFeedback = null;
      _jamendoIsError = false;
    });
    try {
      await controller.configureJamendoClientId(clean);
      if (!mounted) return;
      _clientIdCtrl.clear();
      setState(() {
        _jamendoIsError = false;
        _jamendoFeedback =
            'Đã kết nối thành công (${controller.globalTracks.length} bài hát sẵn sàng).';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _jamendoIsError = true;
        _jamendoFeedback = e.toString().replaceFirst('DreamApiException', '').trim();
      });
    }
  }

  Future<void> _saveServerUrl() async {
    final next = _serverUrlCtrl.text.trim();
    if (next.isEmpty) return;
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
                  activeThumbColor: DreamColors.ink,
                  activeTrackColor: DreamColors.lime,
                  secondary: Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: isDark
                          ? DreamColors.lime.withValues(alpha: 0.16)
                          : p.surfaceSoft,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      isDark ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                      color: isDark ? DreamColors.lime : p.ink,
                    ),
                  ),
                  title: Text(
                    'Chế độ Tối (Dark Mode)',
                    style: TextStyle(fontWeight: FontWeight.w700, color: p.ink),
                  ),
                  subtitle: Text(
                    isDark ? 'Đang bật nền tối Midnight Lime' : 'Đang bật nền sáng Neo Cream',
                    style: TextStyle(fontSize: 12.5, color: p.muted),
                  ),
                  onChanged: controller.setDarkMode,
                ),
              ),
              const SizedBox(height: 16),
              _SettingsSectionCard(
                title: 'Kho nhạc Toàn cầu (Jamendo CC)',
                subtitle:
                    'Cấu hình Jamendo Client ID để mở rộng kho 500.000+ bài hát Creative Commons trên màn hình Khám phá.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                          decoration: BoxDecoration(
                            color: controller.isJamendoConfigured
                                ? DreamColors.lime.withValues(alpha: isDark ? 0.18 : 0.45)
                                : p.surfaceSoft,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                controller.isJamendoConfigured
                                    ? Icons.check_circle_rounded
                                    : Icons.key_off_rounded,
                                size: 15,
                                color: controller.isJamendoConfigured
                                    ? (isDark ? DreamColors.lime : DreamColors.ink)
                                    : p.muted,
                              ),
                              const SizedBox(width: 6),
                              Text(
                                controller.isJamendoConfigured
                                    ? 'Đã kết nối (${controller.globalTracks.length} bài)'
                                    : 'Chưa kết nối API Key',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: p.ink,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('jamendo_client_id_input'),
                      controller: _clientIdCtrl,
                      style: TextStyle(color: p.ink),
                      decoration: InputDecoration(
                        hintText: controller.isJamendoConfigured
                            ? 'Nhập Client ID mới để thay thế...'
                            : 'Dán Jamendo Client ID (developer.jamendo.com)...',
                        hintStyle: TextStyle(color: p.muted, fontSize: 13),
                        filled: true,
                        fillColor: p.surfaceSoft,
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: p.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: p.border),
                        ),
                      ),
                    ),
                    if (_jamendoFeedback != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _jamendoFeedback!,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _jamendoIsError
                              ? Colors.redAccent
                              : (isDark ? DreamColors.lime : Colors.green.shade700),
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 44,
                      child: FilledButton.icon(
                        key: const Key('jamendo_connect_btn'),
                        onPressed: controller.isGlobalLoading ? null : _connectJamendo,
                        icon: controller.isGlobalLoading
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.public_rounded, size: 18),
                        label: Text(
                          controller.isJamendoConfigured
                              ? 'Cập nhật Jamendo API Key'
                              : 'Kết nối Jamendo ngay',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: p.chipSelectedBg,
                          foregroundColor: p.chipSelectedFg,
                          shape: const StadiumBorder(),
                        ),
                      ),
                    ),
                  ],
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
    this.subtitle,
    required this.child,
  });

  final String title;
  final String? subtitle;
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
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                style: TextStyle(fontSize: 12.5, color: p.muted),
              ),
            ],
            const SizedBox(height: 10),
            child,
          ],
        ),
      ),
    );
  }
}
