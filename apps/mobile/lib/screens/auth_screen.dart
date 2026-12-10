import 'package:material_ui/material_ui.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, required this.controller});

  final DreamAppController controller;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  bool _isRegisterMode = false;
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _nameCtrl = TextEditingController();
  final _handleCtrl = TextEditingController();
  String? _localError;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _nameCtrl.dispose();
    _handleCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _localError = null);
    final email = _emailCtrl.text.trim();
    final password = _passwordCtrl.text.trim();
    if (email.isEmpty || password.length < 6) {
      setState(() => _localError = 'Vui lòng nhập email và mật khẩu (>= 6 ký tự).');
      return;
    }

    try {
      if (_isRegisterMode) {
        await widget.controller.registerAccount(
          email: email,
          password: password,
          displayName: _nameCtrl.text.trim().isEmpty ? 'Dream User' : _nameCtrl.text.trim(),
          handle: _handleCtrl.text.trim().isEmpty
              ? email.split('@').first
              : _handleCtrl.text.trim(),
        );
      } else {
        await widget.controller.loginWithEmail(email, password);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _localError = e.toString().replaceFirst('DreamApiException', '').trim());
      }
    }
  }

  Future<void> _loginDemo() async {
    setState(() => _localError = null);
    try {
      await widget.controller.loginWithEmail('minhanh@dreammusic.app', 'dream2026');
    } catch (e) {
      if (mounted) setState(() => _localError = e.toString());
    }
  }

  Future<void> _showServerUrlDialog() async {
    final nextUrl = await showDialog<String>(
      context: context,
      builder: (_) => _ServerUrlDialog(initialUrl: widget.controller.api.baseUrl),
    );
    if (nextUrl != null && nextUrl.trim().isNotEmpty) {
      await widget.controller.setServerBaseUrl(nextUrl);
      if (mounted) {
        setState(() => _localError = null);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = widget.controller.isLoading;
    final p = context.dream;

    return Scaffold(
      backgroundColor: p.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: DreamColors.lime,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'DREAM MUSIC 2026',
                          style: TextStyle(
                            color: DreamColors.ink,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: p.isDark ? 'Chuyển giao diện Sáng' : 'Chuyển giao diện Tối',
                        onPressed: widget.controller.toggleDarkMode,
                        icon: Icon(
                          p.isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                          color: p.ink,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Dream',
                    style: TextStyle(
                      fontSize: 38,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -1.2,
                      color: p.ink,
                    ),
                  ),
                  Text(
                    'Kho nhạc cá nhân của riêng bạn.',
                    style: TextStyle(fontSize: 14.5, color: p.muted),
                  ),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      _TabButton(
                        label: 'Đăng nhập',
                        active: !_isRegisterMode,
                        onTap: () => setState(() => _isRegisterMode = false),
                      ),
                      const SizedBox(width: 10),
                      _TabButton(
                        key: const Key('auth_register_tab'),
                        label: 'Đăng ký',
                        active: _isRegisterMode,
                        onTap: () => setState(() => _isRegisterMode = true),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  if (_isRegisterMode) ...[
                    _AuthField(
                      key: const Key('auth_name_field'),
                      controller: _nameCtrl,
                      label: 'Tên hiển thị',
                      hint: 'Ví dụ: Minh Anh',
                    ),
                    const SizedBox(height: 12),
                    _AuthField(
                      key: const Key('auth_handle_field'),
                      controller: _handleCtrl,
                      label: 'Handle (@tên)',
                      hint: 'minhanh.mo',
                    ),
                    const SizedBox(height: 12),
                  ],
                  _AuthField(
                    key: const Key('auth_email_field'),
                    controller: _emailCtrl,
                    label: 'Email',
                    hint: 'you@dreammusic.app',
                  ),
                  const SizedBox(height: 12),
                  _AuthField(
                    key: const Key('auth_password_field'),
                    controller: _passwordCtrl,
                    label: 'Mật khẩu',
                    hint: 'Ít nhất 6 ký tự',
                    obscure: true,
                  ),
                  if (_localError != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _localError!,
                      style: const TextStyle(color: Colors.redAccent, fontSize: 13),
                    ),
                  ],
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton(
                      key: const Key('auth_submit_btn'),
                      onPressed: busy ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: p.chipSelectedBg,
                        foregroundColor: p.chipSelectedFg,
                        shape: const StadiumBorder(),
                        elevation: 0,
                      ),
                      child: busy
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: p.chipSelectedFg,
                              ),
                            )
                          : Text(
                              _isRegisterMode ? 'Tạo tài khoản' : 'Đăng nhập',
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                            ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: OutlinedButton(
                      key: const Key('auth_demo_login_btn'),
                      onPressed: busy ? null : _loginDemo,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: p.ink,
                        side: BorderSide(color: p.border),
                        shape: const StadiumBorder(),
                      ),
                      child: const Text(
                        'Vào nhanh tài khoản Minh Anh',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: TextButton.icon(
                      key: const Key('server_url_btn'),
                      onPressed: busy ? null : _showServerUrlDialog,
                      icon: Icon(Icons.dns_outlined, size: 16, color: p.muted),
                      label: Text(
                        'Server: ${widget.controller.api.baseUrl}',
                        style: TextStyle(fontSize: 12, color: p.muted),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ServerUrlDialog extends StatefulWidget {
  const _ServerUrlDialog({required this.initialUrl});

  final String initialUrl;

  @override
  State<_ServerUrlDialog> createState() => _ServerUrlDialogState();
}

class _ServerUrlDialogState extends State<_ServerUrlDialog> {
  late final TextEditingController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: widget.initialUrl);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Địa chỉ máy chủ API'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            key: const Key('server_url_input'),
            controller: _ctrl,
            decoration: const InputDecoration(
              hintText: 'https://music.yourdomain.com',
              helperText: 'Khuyên dùng HTTPS để bảo mật phiên đăng nhập & phát nhạc',
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              ActionChip(
                label: const Text('https://localhost'),
                onPressed: () => _ctrl.text = 'https://localhost',
              ),
              ActionChip(
                label: const Text('localhost:8080'),
                onPressed: () => _ctrl.text = 'http://localhost:8080',
              ),
              ActionChip(
                label: const Text('10.0.2.2:8080'),
                onPressed: () => _ctrl.text = 'http://10.0.2.2:8080',
              ),
            ],
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          key: const Key('server_url_save_btn'),
          onPressed: () => Navigator.of(context).pop(_ctrl.text.trim()),
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    super.key,
    required this.label,
    required this.active,
    required this.onTap,
  });

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: active ? DreamColors.lime : p.surfaceSoft,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: active ? DreamColors.ink : p.ink,
            ),
          ),
        ),
      ),
    );
  }
}

class _AuthField extends StatelessWidget {
  const _AuthField({
    super.key,
    required this.controller,
    required this.label,
    required this.hint,
    this.obscure = false,
  });

  final TextEditingController controller;
  final String label;
  final String hint;
  final bool obscure;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    return TextField(
      controller: controller,
      obscureText: obscure,
      style: TextStyle(color: p.ink),
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: TextStyle(color: p.muted),
        hintStyle: TextStyle(color: p.muted.withValues(alpha: 0.7)),
        filled: true,
        fillColor: p.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.border),
        ),
      ),
    );
  }
}
