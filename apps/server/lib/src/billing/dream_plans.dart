import '../models/music_models.dart';

/// Shared subscription plan definitions and VietQR payload builder.
class DreamSubscriptionCatalog {
  static const String bankName = 'MB Bank';
  static const String bankBin = '970422';
  static const String accountNumber = '088820269999';
  static const String accountName = 'DREAM MUSIC JSC';

  static const List<SubscriptionPlanItem> allPlans = [
    SubscriptionPlanItem(
      code: 'free',
      name: 'Dream Free',
      priceVnd: 0,
      interval: 'forever',
      badge: 'Mặc định',
      features: [
        'Nghe nhạc chuẩn 256kbps',
        'Bản phối mỗi ngày',
        'Nhận diện giai điệu',
      ],
    ),
    SubscriptionPlanItem(
      code: 'dream_plus_monthly',
      name: 'Dream.plus Tháng',
      priceVnd: 59000,
      interval: 'month',
      badge: 'Phổ biến',
      features: [
        'Không quảng cáo',
        'Nhạc Lossless FLAC',
        'Tải xuống ngoại tuyến không giới hạn',
      ],
    ),
    SubscriptionPlanItem(
      code: 'dream_plus_yearly',
      name: 'Dream.plus Năm',
      priceVnd: 590000,
      interval: 'year',
      badge: 'Tiết kiệm 17%',
      features: [
        'Tiết kiệm 2 tháng phí',
        'Không quảng cáo',
        'Nhạc Lossless FLAC & Spatial',
      ],
    ),
    SubscriptionPlanItem(
      code: 'dream_plus_student',
      name: 'Dream.plus Sinh viên',
      priceVnd: 29000,
      interval: 'month',
      badge: 'Ưu đãi 50%',
      features: [
        'Không quảng cáo',
        'Nhạc Lossless FLAC',
        'Xác thực email sinh viên',
      ],
    ),
  ];

  static SubscriptionPlanItem? findPurchasablePlan(String planCode) {
    for (final p in allPlans) {
      if (p.code == planCode && p.priceVnd > 0) return p;
    }
    return null;
  }

  static String planNameFor(String planCode) {
    for (final p in allPlans) {
      if (p.code == planCode) return p.name;
    }
    return 'Dream.plus';
  }

  static String buildTransferContent(String orderId) {
    final clean = orderId.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    return 'DREAMPLUS $clean';
  }

  static String buildVietQrPayload({
    required String orderId,
    required int amountVnd,
  }) {
    final content = buildTransferContent(orderId);
    final amountStr = amountVnd.toString();
    // EMVCo / VietQR compatible structured payload
    return '00020101021238540010A00000072701240006${bankBin}0112$accountNumber'
        '0208QRIBFTTA530370454${amountStr.length.toString().padLeft(2, '0')}$amountStr'
        '5802VN62${(content.length + 4).toString().padLeft(2, '0')}08${content.length.toString().padLeft(2, '0')}$content'
        '6304DREAM';
  }
}
