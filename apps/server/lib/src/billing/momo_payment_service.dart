import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import '../auth/jwt_service.dart';

/// Dual-mode MoMo payment helper:
/// - `personal_qr`: Displays owner's personal MoMo QR image + `DREAM <CODE>` transfer syntax,
///   with customer proof submission and Admin approval.
/// - `business_ipn`: Verifies official MoMo Business Gateway v2 IPN HMAC-SHA256 webhooks.
class MomoPaymentService {
  MomoPaymentService({
    String mode = 'personal_qr',
    String walletName = 'DREAM MUSIC',
    String walletPhone = '0900000000',
    String instructions =
        'Mở ứng dụng MoMo -> Quét mã QR -> Nhập đúng số tiền và nội dung chuyển khoản bên dưới -> Bấm "Tôi đã chuyển khoản".',
    String defaultQrImagePath = '',
    String partnerCode = '',
    String accessKey = '',
    String secretKey = '',
  })  : defaultMode = mode.trim() == 'business_ipn' ? 'business_ipn' : 'personal_qr',
        defaultWalletName = walletName.trim().isEmpty ? 'DREAM MUSIC' : walletName.trim(),
        defaultWalletPhone = walletPhone.trim().isEmpty ? '0900000000' : walletPhone.trim(),
        defaultInstructions = instructions.trim().isEmpty
            ? 'Quét mã QR MoMo và nhập đúng nội dung chuyển khoản.'
            : instructions.trim(),
        defaultQrImagePath = defaultQrImagePath.trim(),
        partnerCode = partnerCode.trim(),
        accessKey = accessKey.trim(),
        secretKey = secretKey.trim();

  final String defaultMode;
  final String defaultWalletName;
  final String defaultWalletPhone;
  final String defaultInstructions;
  final String defaultQrImagePath;
  final String partnerCode;
  final String accessKey;
  final String secretKey;

  bool get isBusinessIpnConfigured =>
      partnerCode.isNotEmpty && accessKey.isNotEmpty && secretKey.isNotEmpty;

  /// Reads the optional static default MoMo QR image file configured via `MOMO_QR_IMAGE_PATH`.
  Future<({Uint8List bytes, String mimeType})?> readDefaultQrImage() async {
    if (defaultQrImagePath.isEmpty) return null;
    final file = File(defaultQrImagePath);
    if (!await file.exists()) return null;
    final lower = defaultQrImagePath.toLowerCase();
    final mime = lower.endsWith('.png')
        ? 'image/png'
        : lower.endsWith('.webp')
            ? 'image/webp'
            : 'image/jpeg';
    return (bytes: await file.readAsBytes(), mimeType: mime);
  }

  /// Computes official MoMo Gateway v2 IPN HMAC-SHA256 signature.
  String computeIpnSignature(Map<String, dynamic> payload) {
    final effectiveAccessKey =
        (payload['accessKey'] as String? ?? '').trim().isNotEmpty
            ? (payload['accessKey'] as String).trim()
            : accessKey;
    final raw =
        'accessKey=$effectiveAccessKey'
        '&amount=${payload['amount'] ?? ''}'
        '&extraData=${payload['extraData'] ?? ''}'
        '&message=${payload['message'] ?? ''}'
        '&orderId=${payload['orderId'] ?? ''}'
        '&orderInfo=${payload['orderInfo'] ?? ''}'
        '&orderType=${payload['orderType'] ?? ''}'
        '&partnerCode=${payload['partnerCode'] ?? ''}'
        '&payType=${payload['payType'] ?? ''}'
        '&requestId=${payload['requestId'] ?? ''}'
        '&responseTime=${payload['responseTime'] ?? ''}'
        '&resultCode=${payload['resultCode'] ?? ''}'
        '&transId=${payload['transId'] ?? ''}';
    final hmac = Hmac(sha256, utf8.encode(secretKey));
    return hmac.convert(utf8.encode(raw)).toString();
  }

  /// Verifies MoMo Business IPN signature in constant time.
  bool verifyIpnSignature(Map<String, dynamic> payload) {
    if (!isBusinessIpnConfigured) return false;
    final incomingPartner = (payload['partnerCode'] as String? ?? '').trim();
    if (incomingPartner != partnerCode) return false;
    final incomingSig = (payload['signature'] as String? ?? '').trim().toLowerCase();
    if (incomingSig.isEmpty) return false;
    final expectedSig = computeIpnSignature(payload).toLowerCase();
    return JwtService.constantTimeEquals(incomingSig, expectedSig);
  }

  /// Builds a MoMo deep-link / QR fallback payload when no custom QR image is uploaded yet.
  static String buildFallbackMomoQrPayload({
    required String walletPhone,
    required int amountVnd,
    required String transferContent,
  }) {
    final cleanPhone = walletPhone.replaceAll(RegExp(r'[^0-9]'), '');
    return '2|99|$cleanPhone|DREAM MUSIC||0|0|$amountVnd|$transferContent|transfer_myqr';
  }
}
