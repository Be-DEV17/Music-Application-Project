import 'package:material_ui/material_ui.dart';
import '../models/dream_models.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_artwork.dart';

class AccountSecurityScreen extends StatefulWidget {
  const AccountSecurityScreen({super.key, required this.controller});

  final DreamAppController controller;

  @override
  State<AccountSecurityScreen> createState() => _AccountSecurityScreenState();
}

class _AccountSecurityScreenState extends State<AccountSecurityScreen> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _handleCtrl;
  late final TextEditingController _avatarCtrl;

  final _currentPassCtrl = TextEditingController();
  final _newPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();

  List<DreamUserSession> _sessions = const [];
  bool _loadingSessions = true;
  bool _savingProfile = false;
  bool _savingPassword = false;
  String? _profileMessage;
  String? _passwordMessage;
  bool _passwordError = false;

  @override
  void initState() {
    super.initState();
    final user = widget.controller.user;
    _nameCtrl = TextEditingController(text: user?.displayName ?? '');
    _handleCtrl = TextEditingController(text: user?.handle ?? '');
    _avatarCtrl = TextEditingController(text: user?.avatarUrl ?? '');
    _loadSessions();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _handleCtrl.dispose();
    _avatarCtrl.dispose();
    _currentPassCtrl.dispose();
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadSessions() async {
    setState(() => _loadingSessions = true);
    try {
      final list = await widget.controller.fetchActiveSessions();
      if (mounted) {
        setState(() {
          _sessions = list;
          _loadingSessions = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingSessions = false);
    }
  }

  Future<void> _saveProfile() async {
    final name = _nameCtrl.text.trim();
    final handle = _handleCtrl.text.trim().replaceFirst('@', '');
    final avatar = _avatarCtrl.text.trim();
    if (name.isEmpty || handle.isEmpty) {
      setState(() => _profileMessage = 'Tên hiển thị và @handle không được để trống.');
      return;
    }

    setState(() {
      _savingProfile = true;
      _profileMessage = null;
    });
    try {
      await widget.controller.updateProfileName(
        name,
        handle,
        avatarUrl: avatar.isEmpty ? null : avatar,
      );
      if (mounted) {
        setState(() => _profileMessage = 'Đã cập nhật thông tin cá nhân ✓');
      }
    } catch (e) {
      if (mounted) setState(() => _profileMessage = e.toString());
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  Future<void> _changePassword() async {
    final current = _currentPassCtrl.text.trim();
    final next = _newPassCtrl.text.trim();
    final confirm = _confirmPassCtrl.text.trim();
    if (current.isEmpty || next.length < 6) {
      setState(() {
        _passwordError = true;
        _passwordMessage = 'Mật khẩu mới phải có ít nhất 6 ký tự.';
      });
      return;
    }
    if (next != confirm) {
      setState(() {
        _passwordError = true;
        _passwordMessage = 'Xác nhận mật khẩu mới chưa khớp.';
      });
      return;
    }

    setState(() {
      _savingPassword = true;
      _passwordMessage = null;
      _passwordError = false;
    });
    try {
      await widget.controller.changeAccountPassword(
        currentPassword: current,
        newPassword: next,
      );
      _currentPassCtrl.clear();
      _newPassCtrl.clear();
      _confirmPassCtrl.clear();
      if (mounted) {
        setState(() {
          _passwordError = false;
          _passwordMessage = 'Đổi mật khẩu thành công ✓';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _passwordError = true;
          _passwordMessage = e.toString();
        });
      }
    } finally {
      if (mounted) setState(() => _savingPassword = false);
    }
  }

  Future<void> _logoutCurrent() async {
    await widget.controller.logout();
    if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _revokeAllDevices() async {
    await widget.controller.revokeAllSessionsAndLogout();
    if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.controller.user;

    return Scaffold(
      backgroundColor: DreamColors.background,
      appBar: AppBar(
        backgroundColor: DreamColors.background,
        elevation: 0,
        leading: const BackButton(color: DreamColors.ink),
        title: const Text(
          'Tài khoản & bảo mật',
          style: TextStyle(
            color: DreamColors.ink,
            fontWeight: FontWeight.w800,
            fontSize: 19,
          ),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 36),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Account Overview Card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: DreamColors.darkCard,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  children: [
                    DreamArtwork(
                      seed: user?.id ?? 'usr',
                      imageUrl: user?.avatarUrl ?? '',
                      width: 60,
                      height: 60,
                      borderRadius: 30,
                      icon: Icons.person_rounded,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            user?.displayName ?? 'Dream User',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            user?.email ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.72),
                              fontSize: 12.5,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: (user?.isPlus ?? false) ? DreamColors.lime : Colors.white12,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              (user?.isPlus ?? false) ? 'Dream.plus' : 'Dream Free',
                              style: TextStyle(
                                color: (user?.isPlus ?? false) ? DreamColors.ink : Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              // Section 1: Personal Information
              const Text(
                'Thông tin cá nhân',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: DreamColors.ink),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: DreamColors.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: DreamColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      key: const Key('account_display_name_input'),
                      controller: _nameCtrl,
                      decoration: InputDecoration(
                        labelText: 'Tên hiển thị',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('account_handle_input'),
                      controller: _handleCtrl,
                      decoration: InputDecoration(
                        labelText: 'Tên người dùng (@handle)',
                        prefixText: '@',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('account_avatar_input'),
                      controller: _avatarCtrl,
                      decoration: InputDecoration(
                        labelText: 'URL ảnh đại diện (tùy chọn)',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    if (_profileMessage != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _profileMessage!,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _profileMessage!.contains('✓')
                              ? const Color(0xFF5F8D18)
                              : Colors.redAccent,
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton(
                        key: const Key('save_profile_btn'),
                        onPressed: _savingProfile ? null : _saveProfile,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: DreamColors.lime,
                          foregroundColor: DreamColors.ink,
                          shape: const StadiumBorder(),
                          elevation: 0,
                        ),
                        child: Text(
                          _savingProfile ? 'Đang lưu...' : 'Lưu thông tin cá nhân',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              // Section 2: Security & Password
              const Text(
                'Bảo mật & Mật khẩu',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: DreamColors.ink),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: DreamColors.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: DreamColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      key: const Key('current_password_input'),
                      controller: _currentPassCtrl,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: 'Mật khẩu hiện tại',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('new_password_input'),
                      controller: _newPassCtrl,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: 'Mật khẩu mới (>= 6 ký tự)',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('confirm_password_input'),
                      controller: _confirmPassCtrl,
                      obscureText: true,
                      decoration: InputDecoration(
                        labelText: 'Xác nhận mật khẩu mới',
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                    ),
                    if (_passwordMessage != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        _passwordMessage!,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: _passwordError ? Colors.redAccent : const Color(0xFF5F8D18),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: ElevatedButton(
                        key: const Key('change_password_btn'),
                        onPressed: _savingPassword ? null : _changePassword,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: DreamColors.ink,
                          foregroundColor: Colors.white,
                          shape: const StadiumBorder(),
                          elevation: 0,
                        ),
                        child: Text(
                          _savingPassword ? 'Đang cập nhật...' : 'Đổi mật khẩu',
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              // Section 3: Active Login Sessions
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'Phiên đăng nhập hoạt động',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: DreamColors.ink,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded, color: DreamColors.ink),
                    onPressed: _loadSessions,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: DreamColors.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: DreamColors.border),
                ),
                child: _loadingSessions
                    ? const Center(
                        child: Padding(
                          padding: EdgeInsets.all(12),
                          child: CircularProgressIndicator(),
                        ),
                      )
                    : _sessions.isEmpty
                        ? const Text(
                            'Phiên hiện tại đang hoạt động.',
                            style: TextStyle(color: DreamColors.muted, fontSize: 13),
                          )
                        : Column(
                            children: _sessions
                                .map(
                                  (s) => ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: const Icon(Icons.devices_rounded, color: DreamColors.ink),
                                    title: Text(
                                      s.deviceLabel,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                      ),
                                    ),
                                    subtitle: Text(
                                      'Mã phiên: ${s.id}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: DreamColors.muted,
                                        fontSize: 11.5,
                                      ),
                                    ),
                                    trailing: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 3,
                                      ),
                                      decoration: BoxDecoration(
                                        color: DreamColors.pastelLime,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: const Text(
                                        'Đang bật',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: DreamColors.ink,
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: OutlinedButton.icon(
                  key: const Key('revoke_all_sessions_btn'),
                  onPressed: _revokeAllDevices,
                  icon: const Icon(Icons.security_update_warning_outlined,
                      size: 18, color: DreamColors.ink),
                  label: const Text(
                    'Đăng xuất khỏi tất cả thiết bị',
                    style: TextStyle(color: DreamColors.ink, fontWeight: FontWeight.w700),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: DreamColors.border),
                    shape: const StadiumBorder(),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  key: const Key('account_logout_btn'),
                  onPressed: _logoutCurrent,
                  icon: const Icon(Icons.logout_rounded, size: 18),
                  label: const Text(
                    'Đăng xuất',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFFDECEC),
                    foregroundColor: Colors.redAccent,
                    shape: const StadiumBorder(),
                    elevation: 0,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
