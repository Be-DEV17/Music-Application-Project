import 'dart:convert';
import 'package:http/http.dart' as http;

class SentOtpRecord {
  const SentOtpRecord({
    required this.email,
    required this.purpose,
    required this.code,
    required this.sentAt,
    required this.deliveredVia,
  });

  final String email;
  final String purpose;
  final String code;
  final DateTime sentAt;
  final String deliveredVia;
}

/// Sends 6-digit OTP codes via Resend API when configured, or logs to console in dev mode.
class EmailService {
  EmailService({
    String resendApiKey = '',
    String fromEmail = 'Dream Music <noreply@dreammusic.app>',
    http.Client? httpClient,
    this.isProduction = false,
  })  : _resendApiKey = resendApiKey.trim(),
        _fromEmail = fromEmail.trim().isEmpty
            ? 'Dream Music <noreply@dreammusic.app>'
            : fromEmail.trim(),
        _httpClient = httpClient ?? http.Client();

  final String _resendApiKey;
  final String _fromEmail;
  final http.Client _httpClient;
  final bool isProduction;

  final List<SentOtpRecord> recentSentOtps = <SentOtpRecord>[];

  bool get isLiveConfigured => _resendApiKey.isNotEmpty;

  Future<bool> sendOtpEmail({
    required String toEmail,
    required String code,
    required String purpose, // 'password_reset' | 'email_verify'
  }) async {
    final subject = purpose == 'email_verify'
        ? 'Dream Music — Mã xác thực email của bạn'
        : 'Dream Music — Mã đặt lại mật khẩu';
    final title = purpose == 'email_verify'
        ? 'Xác thực địa chỉ email'
        : 'Đặt lại mật khẩu tài khoản';
    final html = '''
      <div style="font-family:Arial,sans-serif;max-width:480px;margin:0 auto;padding:24px;background:#141024;color:#ffffff;border-radius:16px">
        <h2 style="margin:0 0 8px;color:#C4B5FD">Dream Music</h2>
        <p style="margin:0 0 16px;color:#E5E7EB">$title. Mã OTP của bạn có hiệu lực trong <strong>10 phút</strong>:</p>
        <div style="font-size:32px;font-weight:800;letter-spacing:8px;text-align:center;padding:16px;background:#241C42;border-radius:12px;color:#FFFFFF">$code</div>
        <p style="margin:16px 0 0;font-size:12px;color:#9CA3AF">Nếu bạn không yêu cầu thao tác này, hãy bỏ qua email này.</p>
      </div>
    ''';

    if (isLiveConfigured) {
      try {
        final res = await _httpClient
            .post(
              Uri.parse('https://api.resend.com/emails'),
              headers: {
                'Authorization': 'Bearer $_resendApiKey',
                'Content-Type': 'application/json',
              },
              body: jsonEncode({
                'from': _fromEmail,
                'to': [toEmail],
                'subject': subject,
                'html': html,
              }),
            )
            .timeout(const Duration(seconds: 8));
        if (res.statusCode >= 200 && res.statusCode < 300) {
          _record(toEmail, purpose, code, 'resend');
          return true;
        }
      } catch (_) {
        // Fall through to dev logging if non-production.
      }
      if (isProduction) return false;
    }

    _record(toEmail, purpose, code, 'console');
    if (!isProduction) {
      print('[Dream EmailService][DEV][$purpose] To: $toEmail | OTP: $code');
    }
    return true;
  }

  void _record(String email, String purpose, String code, String via) {
    recentSentOtps.add(
      SentOtpRecord(
        email: email.toLowerCase(),
        purpose: purpose,
        code: code,
        sentAt: DateTime.now().toUtc(),
        deliveredVia: via,
      ),
    );
    if (recentSentOtps.length > 50) {
      recentSentOtps.removeAt(0);
    }
  }
}
