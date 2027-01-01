import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart';
import '../services/dream_api_client.dart';
import '../services/dream_desktop_install.dart';
import '../services/dream_file_downloader.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_desktop_install_dialog.dart';
import '../widgets/dream_smooth_background.dart';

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
  String? _androidApkUrl;
  int _androidApkBytes = 0;

  @override
  void initState() {
    super.initState();
    widget.controller.loadPublicConfig();
    if (kIsWeb) {
      _loadAndroidApkInfo();
      _checkGoogleOAuthCallbackFragment();
    }
  }

  Future<void> _checkGoogleOAuthCallbackFragment() async {
    final frag = Uri.base.fragment;
    if (!frag.contains('google_access=')) return;
    final params = Uri.splitQueryString(frag);
    final access = (params['google_access'] ?? '').trim();
    final refresh = (params['google_refresh'] ?? '').trim();
    if (access.isEmpty || refresh.isEmpty) return;
    try {
      await widget.controller.completeGoogleOAuthTokens(
        accessToken: access,
        refreshToken: refresh,
      );
    } catch (e) {
      if (mounted) {
        setState(() => _localError = 'Đăng nhập Google thất bại: $e');
      }
    }
  }

  Future<void> _loadAndroidApkInfo() async {
    final info = await widget.controller.api.getAndroidAppInfo();
    if (!mounted) return;
    if (info.available && info.downloadUrl.isNotEmpty) {
      setState(() {
        _androidApkUrl = info.downloadUrl;
        _androidApkBytes = info.sizeBytes;
      });
    }
  }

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

  Future<void> _showForgotPasswordDialog() async {
    final successMessage = await showDialog<String>(
      context: context,
      builder: (_) => _ForgotPasswordDialog(
        initialEmail: _emailCtrl.text.trim(),
        controller: widget.controller,
      ),
    );
    if (successMessage != null && successMessage.isNotEmpty && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(successMessage)),
      );
    }
  }

  Future<void> _handleGoogleLogin() async {
    final cfg = widget.controller.publicConfig;
    if (kIsWeb && cfg.googleOAuthRedirectEnabled) {
      final frontendOrigin = Uri.base.origin;
      final startUrl = widget.controller.api.googleOAuthStartUrl(
        frontendRedirect: frontendOrigin,
      );
      await openExternalDownloadUrl(startUrl);
      return;
    }
    if (!cfg.googleAuthEnabled && !cfg.googleOAuthRedirectEnabled) {
      final callbackUrl = '${widget.controller.api.baseUrl}/api/v1/auth/google/callback';
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Kích hoạt Đăng nhập Google Email'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Máy chủ đã tích hợp sẵn Google OAuth 2.0. Để đăng nhập bằng tài khoản Google thật, hãy thêm 2 khóa từ Google Cloud Console vào file .env rồi khởi động lại server:',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 10),
              SelectableText(
                'GOOGLE_CLIENT_ID=<your-client-id>\n'
                'GOOGLE_CLIENT_SECRET=<your-client-secret>\n\n'
                'Authorized Redirect URI:\n$callbackUrl',
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Đã hiểu'),
            ),
          ],
        ),
      );
      return;
    }
    final idToken = await showDialog<String>(
      context: context,
      builder: (_) => const _GoogleTokenDialog(),
    );
    if (idToken == null || idToken.isEmpty) return;
    setState(() => _localError = null);
    try {
      await widget.controller.loginWithGoogleIdToken(idToken);
    } catch (e) {
      if (mounted) {
        setState(() => _localError = e.toString().replaceFirst('DreamApiException', '').trim());
      }
    }
  }

  Future<void> _showServerUrlDialog() async {
    final nextUrl = await showDialog<String>(
      context: context,
      builder: (_) => _ServerUrlDialog(
        initialUrl: widget.controller.api.baseUrl,
        api: widget.controller.api,
      ),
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
      body: DreamSmoothBackground(
        ignoreCustomWallpaper: true,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(22),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: DreamGlassCard(
                  borderRadius: 28,
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              gradient: DreamColors.violetAccentGradient,
                              borderRadius: BorderRadius.circular(20),
                              boxShadow: [
                                BoxShadow(
                                  color: DreamColors.violet.withValues(alpha: 0.28),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: const Text(
                              'DREAM MUSIC 2026',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                          Container(
                            decoration: BoxDecoration(
                              color: p.surfaceSoft,
                              shape: BoxShape.circle,
                              border: Border.all(color: p.border),
                            ),
                            child: IconButton(
                              tooltip: p.isDark
                                  ? 'Chuyển giao diện Sáng'
                                  : 'Chuyển giao diện Tối',
                              onPressed: widget.controller.toggleDarkMode,
                              icon: Icon(
                                p.isDark
                                    ? Icons.light_mode_rounded
                                    : Icons.dark_mode_rounded,
                                color: p.accent,
                                size: 20,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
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
                        'Kho nhạc cá nhân mượt mà của riêng bạn.',
                        style: TextStyle(fontSize: 14.5, color: p.muted),
                      ),
                      const SizedBox(height: 22),
                      _SlidingAuthSwitch(
                        key: const Key('auth_mode_slider'),
                        isRegister: _isRegisterMode,
                        onChanged: (next) {
                          if (_isRegisterMode != next) {
                            setState(() {
                              _isRegisterMode = next;
                              _localError = null;
                            });
                          }
                        },
                      ),
                      const SizedBox(height: 18),
                      AnimatedSize(
                        duration: const Duration(milliseconds: 320),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.topCenter,
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 260),
                          switchInCurve: Curves.easeOutCubic,
                          switchOutCurve: Curves.easeInCubic,
                          transitionBuilder: (child, animation) {
                            final slide = Tween<Offset>(
                              begin: const Offset(0, -0.06),
                              end: Offset.zero,
                            ).animate(animation);
                            return FadeTransition(
                              opacity: animation,
                              child: SlideTransition(
                                position: slide,
                                child: child,
                              ),
                            );
                          },
                          child: _isRegisterMode
                              ? Column(
                                  key: const ValueKey('register_extra_fields'),
                                  children: [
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
                                )
                              : const SizedBox.shrink(
                                  key: ValueKey('login_no_extra_fields'),
                                ),
                        ),
                      ),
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
                      if (!_isRegisterMode)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            key: const Key('auth_forgot_password_btn'),
                            onPressed: busy ? null : _showForgotPasswordDialog,
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              minimumSize: const Size(0, 30),
                            ),
                            child: Text(
                              'Quên mật khẩu?',
                              style: TextStyle(
                                color: p.accent,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ),
                      if (_localError != null) ...[
                        const SizedBox(height: 12),
                        Text(
                          _localError!,
                          style: const TextStyle(
                            color: Colors.redAccent,
                            fontSize: 13,
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: ElevatedButton(
                          key: const Key('auth_submit_btn'),
                          onPressed: busy ? null : _submit,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: p.accent,
                            foregroundColor: p.accentInk,
                            shape: const StadiumBorder(),
                            elevation: 0,
                          ),
                          child: busy
                              ? SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: p.accentInk,
                                  ),
                                )
                              : AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 220),
                                  switchInCurve: Curves.easeOutCubic,
                                  switchOutCurve: Curves.easeInCubic,
                                  child: Text(
                                    _isRegisterMode ? 'Tạo tài khoản' : 'Đăng nhập',
                                    key: ValueKey(_isRegisterMode),
                                    style: const TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        width: double.infinity,
                        height: 46,
                        child: OutlinedButton.icon(
                          key: const Key('auth_google_login_btn'),
                          onPressed: busy ? null : _handleGoogleLogin,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: p.ink,
                            side: BorderSide(color: p.border),
                            shape: const StadiumBorder(),
                          ),
                          icon: const Icon(Icons.g_mobiledata_rounded, size: 26),
                          label: const Text(
                            'Đăng nhập bằng Google Email',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ),
                      if (widget.controller.publicConfig.demoLoginEnabled) ...[
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          height: 46,
                          child: FilledButton.tonal(
                            key: const Key('auth_demo_login_btn'),
                            onPressed: busy ? null : _loginDemo,
                            style: FilledButton.styleFrom(
                              backgroundColor: p.accentSoft,
                              foregroundColor: p.accentSoftInk,
                              shape: const StadiumBorder(),
                            ),
                            child: const Text(
                              'Vào nhanh tài khoản Minh Anh',
                              style: TextStyle(fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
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
                      if (kIsWeb) ...[
                        const SizedBox(height: 8),
                        Center(
                          child: Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              if (!isDesktopPwaStandalone())
                                OutlinedButton.icon(
                                  key: const Key('install_desktop_app_btn'),
                                  onPressed: () => handleDesktopAppInstallTap(
                                    context,
                                    appUrl: widget.controller.api.baseUrl,
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: p.accentSoftInk,
                                    side: BorderSide(color: p.border),
                                    shape: const StadiumBorder(),
                                  ),
                                  icon: const Icon(
                                    Icons.desktop_windows_rounded,
                                    size: 17,
                                  ),
                                  label: const Text(
                                    'Cài App Desktop',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              if (_androidApkUrl != null)
                                OutlinedButton.icon(
                                  key: const Key('download_android_apk_btn'),
                                  onPressed: () => openExternalDownloadUrl(
                                    _androidApkUrl!,
                                    filename: 'dream-music.apk',
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    foregroundColor: p.accentSoftInk,
                                    side: BorderSide(color: p.border),
                                    shape: const StadiumBorder(),
                                  ),
                                  icon: const Icon(
                                    Icons.android_rounded,
                                    size: 18,
                                  ),
                                  label: Text(
                                    'Tải App Android (.apk${_androidApkBytes > 0 ? ' • ${(_androidApkBytes / (1024 * 1024)).toStringAsFixed(1)} MB' : ''})',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ForgotPasswordDialog extends StatefulWidget {
  const _ForgotPasswordDialog({
    required this.initialEmail,
    required this.controller,
  });

  final String initialEmail;
  final DreamAppController controller;

  @override
  State<_ForgotPasswordDialog> createState() => _ForgotPasswordDialogState();
}

class _ForgotPasswordDialogState extends State<_ForgotPasswordDialog> {
  late final TextEditingController _emailCtrl;
  final TextEditingController _otpCtrl = TextEditingController();
  final TextEditingController _newPassCtrl = TextEditingController();
  bool _otpSent = false;
  bool _busy = false;
  String? _feedback;
  bool _isError = false;

  @override
  void initState() {
    super.initState();
    _emailCtrl = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _emailCtrl.dispose();
    _otpCtrl.dispose();
    _newPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _sendOtp() async {
    setState(() {
      _busy = true;
      _feedback = null;
    });
    try {
      final msg = await widget.controller.requestPasswordResetOtp(_emailCtrl.text.trim());
      if (!mounted) return;
      setState(() {
        _otpSent = true;
        _isError = false;
        _feedback = msg;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _feedback = e.toString();
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmReset() async {
    setState(() {
      _busy = true;
      _feedback = null;
    });
    try {
      final msg = await widget.controller.confirmPasswordResetOtp(
        email: _emailCtrl.text.trim(),
        otp: _otpCtrl.text.trim(),
        newPassword: _newPassCtrl.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(msg);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _feedback = e.toString();
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Quên mật khẩu (OTP Email)'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('forgot_email_input'),
              controller: _emailCtrl,
              decoration: const InputDecoration(
                labelText: 'Email đã đăng ký',
                hintText: 'you@dreammusic.app',
              ),
            ),
            if (_otpSent) ...[
              const SizedBox(height: 12),
              TextField(
                key: const Key('forgot_otp_input'),
                controller: _otpCtrl,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(
                  labelText: 'Mã OTP 6 số',
                  hintText: '123456',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('forgot_new_password_input'),
                controller: _newPassCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: 'Mật khẩu mới (>= 6 ký tự)',
                ),
              ),
            ],
            if (_feedback != null) ...[
              const SizedBox(height: 10),
              Text(
                _feedback!,
                style: TextStyle(
                  fontSize: 12.5,
                  color: _isError ? Colors.redAccent : Colors.green,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Đóng'),
        ),
        if (!_otpSent)
          FilledButton(
            key: const Key('forgot_send_otp_btn'),
            onPressed: _busy ? null : _sendOtp,
            child: const Text('Gửi mã OTP'),
          )
        else
          FilledButton(
            key: const Key('forgot_reset_confirm_btn'),
            onPressed: _busy ? null : _confirmReset,
            child: const Text('Đặt lại mật khẩu'),
          ),
      ],
    );
  }
}

class _GoogleTokenDialog extends StatefulWidget {
  const _GoogleTokenDialog();

  @override
  State<_GoogleTokenDialog> createState() => _GoogleTokenDialogState();
}

class _GoogleTokenDialogState extends State<_GoogleTokenDialog> {
  final TextEditingController _tokenCtrl = TextEditingController();

  @override
  void dispose() {
    _tokenCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Đăng nhập bằng Google'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Dán Google ID Token từ phiên Google Sign-In để xác thực trực tiếp với máy chủ Dream Music.',
            style: TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('google_id_token_input'),
            controller: _tokenCtrl,
            decoration: const InputDecoration(
              labelText: 'Google ID Token',
              hintText: 'eyJhbGciOiJSUzI1NiIs...',
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          key: const Key('google_id_token_submit_btn'),
          onPressed: () => Navigator.of(context).pop(_tokenCtrl.text.trim()),
          child: const Text('Tiếp tục'),
        ),
      ],
    );
  }
}

class _ServerUrlDialog extends StatefulWidget {
  const _ServerUrlDialog({
    required this.initialUrl,
    required this.api,
  });

  final String initialUrl;
  final DreamApiClient api;

  @override
  State<_ServerUrlDialog> createState() => _ServerUrlDialogState();
}

class _ServerUrlDialogState extends State<_ServerUrlDialog> {
  late final TextEditingController _ctrl;
  bool _checking = false;
  bool? _checkOk;
  String? _checkMessage;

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

  Future<void> _testConnection() async {
    setState(() {
      _checking = true;
      _checkOk = null;
      _checkMessage = null;
    });
    final res = await widget.api.checkServerHealth(_ctrl.text);
    if (!mounted) return;
    if (res.normalizedUrl.isNotEmpty) {
      _ctrl.text = res.normalizedUrl;
    }
    setState(() {
      _checking = false;
      _checkOk = res.ok;
      _checkMessage = res.message;
    });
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
              hintText: 'https://xxxx.trycloudflare.com',
              helperText: 'Dán link Cloudflare HTTPS để dùng không dây qua 4G/Wi-Fi',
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
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: const Key('test_server_url_btn'),
              onPressed: _checking ? null : _testConnection,
              icon: _checking
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.wifi_tethering_rounded, size: 17),
              label: const Text('Kiểm tra kết nối'),
            ),
          ),
          if (_checkMessage != null) ...[
            const SizedBox(height: 6),
            Text(
              _checkMessage!,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _checkOk == true ? Colors.green.shade700 : Colors.red.shade700,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          key: const Key('server_url_save_btn'),
          onPressed: () => Navigator.of(context).pop(
            DreamApiClient.normalizeServerUrl(_ctrl.text),
          ),
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}

class _SlidingAuthSwitch extends StatefulWidget {
  const _SlidingAuthSwitch({
    super.key,
    required this.isRegister,
    required this.onChanged,
  });

  final bool isRegister;
  final ValueChanged<bool> onChanged;

  @override
  State<_SlidingAuthSwitch> createState() => _SlidingAuthSwitchState();
}

class _SlidingAuthSwitchState extends State<_SlidingAuthSwitch>
    with SingleTickerProviderStateMixin {
  late final AnimationController _slideCtrl;
  bool _isDragging = false;

  @override
  void initState() {
    super.initState();
    _slideCtrl = AnimationController(
      vsync: this,
      value: widget.isRegister ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 340),
    );
  }

  @override
  void didUpdateWidget(covariant _SlidingAuthSwitch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isDragging && oldWidget.isRegister != widget.isRegister) {
      _animateToTarget(widget.isRegister);
    }
  }

  @override
  void dispose() {
    _slideCtrl.dispose();
    super.dispose();
  }

  void _animateToTarget(bool register) {
    _slideCtrl.animateTo(
      register ? 1.0 : 0.0,
      duration: const Duration(milliseconds: 340),
      curve: Curves.easeOutCubic,
    );
  }

  void _select(bool register) {
    _animateToTarget(register);
    widget.onChanged(register);
  }

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    const trackHeight = 48.0;
    const trackPadding = 4.0;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final trackWidth = constraints.maxWidth;
          final innerWidth = (trackWidth - trackPadding * 2).clamp(0.0, double.infinity);
          final thumbWidth = innerWidth / 2;

          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (_) {
              _slideCtrl.stop();
              setState(() => _isDragging = true);
            },
            onHorizontalDragUpdate: (details) {
              if (thumbWidth <= 0) return;
              final nextVal = (_slideCtrl.value + details.delta.dx / thumbWidth)
                  .clamp(0.0, 1.0);
              _slideCtrl.value = nextVal;
            },
            onHorizontalDragEnd: (details) {
              final velocity = details.primaryVelocity ?? 0;
              final nextRegister = velocity.abs() > 220
                  ? velocity > 0
                  : _slideCtrl.value >= 0.5;
              setState(() => _isDragging = false);
              _select(nextRegister);
            },
            onHorizontalDragCancel: () {
              setState(() => _isDragging = false);
              _animateToTarget(widget.isRegister);
            },
            child: Container(
              height: trackHeight,
              padding: const EdgeInsets.all(trackPadding),
              decoration: BoxDecoration(
                color: p.surfaceSoft,
                borderRadius: BorderRadius.circular(28),
                border: Border.all(color: p.border),
              ),
              child: AnimatedBuilder(
                animation: _slideCtrl,
                builder: (context, _) {
                  final t = _slideCtrl.value;
                  final leftOffset = t * thumbWidth;
                  final loginColor = Color.lerp(p.accentInk, p.muted, t) ?? p.muted;
                  final registerColor = Color.lerp(p.muted, p.accentInk, t) ?? p.muted;

                  return Stack(
                    children: [
                      // Smoothly gliding pill thumb
                      Positioned(
                        left: leftOffset,
                        top: 0,
                        bottom: 0,
                        width: thumbWidth,
                        child: AnimatedScale(
                          scale: _isDragging ? 0.97 : 1.0,
                          duration: const Duration(milliseconds: 140),
                          curve: Curves.easeOut,
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: !p.isDark
                                  ? DreamColors.violetAccentGradient
                                  : null,
                              color: p.isDark ? p.accent : null,
                              borderRadius: BorderRadius.circular(24),
                              boxShadow: [
                                BoxShadow(
                                  color: (p.isDark ? p.accent : DreamColors.violet)
                                      .withValues(alpha: p.isDark ? 0.34 : 0.30),
                                  blurRadius: 14,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      // Interactive tap zones + live color-interpolated labels
                      Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              key: const Key('auth_login_tab'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _select(false),
                              child: Center(
                                child: Text(
                                  'Đăng nhập',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: loginColor,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: GestureDetector(
                              key: const Key('auth_register_tab'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _select(true),
                              child: Center(
                                child: Text(
                                  'Đăng ký',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: registerColor,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ),
          );
        },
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
        fillColor: p.surfaceGlass,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: p.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: p.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: p.accent, width: 1.5),
        ),
      ),
    );
  }
}
