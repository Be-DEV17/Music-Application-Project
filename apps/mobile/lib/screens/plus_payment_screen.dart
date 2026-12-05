import 'dart:async';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/dream_models.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_qr_matrix.dart';

class PlusPaymentScreen extends StatefulWidget {
  const PlusPaymentScreen({super.key, required this.controller});

  final DreamAppController controller;

  @override
  State<PlusPaymentScreen> createState() => _PlusPaymentScreenState();
}

class _PlusPaymentScreenState extends State<PlusPaymentScreen> {
  String _selectedPlanCode = 'dream_plus_monthly';
  String _selectedMethod = 'vietqr';
  Timer? _countdownTimer;
  int _remainingSeconds = 15 * 60;

  @override
  void initState() {
    super.initState();
    widget.controller.loadSubscriptionPlans();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _startCountdown(String expiresAtIso) {
    _countdownTimer?.cancel();
    final expiry = DateTime.tryParse(expiresAtIso);
    if (expiry != null) {
      final diff = expiry.difference(DateTime.now().toUtc()).inSeconds;
      _remainingSeconds = diff.clamp(0, 15 * 60);
    } else {
      _remainingSeconds = 15 * 60;
    }
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_remainingSeconds <= 0) {
        _countdownTimer?.cancel();
        return;
      }
      setState(() => _remainingSeconds--);
    });
  }

  String _formatVnd(int amount) {
    final s = amount.toString();
    final buf = StringBuffer();
    for (var i = 0; i < s.length; i++) {
      final revIdx = s.length - i;
      buf.write(s[i]);
      if (revIdx > 1 && revIdx % 3 == 1) buf.write('.');
    }
    return '$buf đ';
  }

  String _formatCountdown(int sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _handleCreateOrder() async {
    await widget.controller.createQrOrder(
      _selectedPlanCode,
      paymentMethod: _selectedMethod,
    );
    final order = widget.controller.activeQrOrder;
    if (order != null) {
      _startCountdown(order.expiresAt);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final order = widget.controller.activeQrOrder;
        final user = widget.controller.user;

        return Scaffold(
          backgroundColor: DreamColors.background,
          appBar: AppBar(
            backgroundColor: DreamColors.background,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded, color: DreamColors.ink, size: 20),
              onPressed: () {
                widget.controller.clearActiveQrOrder();
                Navigator.of(context).pop();
              },
            ),
            title: const Text(
              'Dream.plus',
              style: TextStyle(
                color: DreamColors.ink,
                fontWeight: FontWeight.w800,
                fontSize: 19,
              ),
            ),
          ),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
              child: order != null
                  ? _buildQrCheckoutView(context, order)
                  : _buildPlanSelectorView(context, user),
            ),
          ),
        );
      },
    );
  }

  Widget _buildPlanSelectorView(BuildContext context, DreamUser? user) {
    final plans = widget.controller.subscriptionPlans
        .where((p) => p.priceVnd > 0)
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: DreamColors.darkCard,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: DreamColors.lime,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'NGHE TRỌN CẢM XÚC',
                  style: TextStyle(
                    color: DreamColors.ink,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Nâng cấp Dream.plus',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                user?.isPlus == true
                    ? 'Tài khoản của bạn đang sử dụng gói Plus.'
                    : 'Không quảng cáo • Lossless FLAC • Tải ngoại tuyến không giới hạn.',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.78),
                  fontSize: 13,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        const Text(
          'Chọn gói thành viên',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: DreamColors.ink,
          ),
        ),
        const SizedBox(height: 12),
        ...plans.map((plan) {
          final isSelected = plan.code == _selectedPlanCode;
          return GestureDetector(
            key: Key('plan_card_${plan.code}'),
            onTap: () => setState(() => _selectedPlanCode = plan.code),
            child: Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isSelected ? DreamColors.ink : DreamColors.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected ? DreamColors.lime : DreamColors.border,
                  width: isSelected ? 2 : 1,
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          plan.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 16.5,
                            fontWeight: FontWeight.w800,
                            color: isSelected ? Colors.white : DreamColors.ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (plan.badge.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: isSelected ? DreamColors.lime : DreamColors.pastelLavender,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            plan.badge,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: DreamColors.ink,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${_formatVnd(plan.priceVnd)} / ${plan.interval == "year" ? "năm" : "tháng"}',
                    style: TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: isSelected ? DreamColors.lime : DreamColors.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...plan.features.map(
                    (f) => Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Row(
                        children: [
                          Icon(
                            Icons.check_circle_rounded,
                            size: 15,
                            color: isSelected ? DreamColors.lime : const Color(0xFF5F8D18),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              f,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: isSelected ? Colors.white70 : DreamColors.muted,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
        const SizedBox(height: 10),
        const Text(
          'Phương thức thanh toán',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: DreamColors.ink),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _MethodChip(
              label: 'VietQR Ngân hàng',
              selected: _selectedMethod == 'vietqr',
              onTap: () => setState(() => _selectedMethod = 'vietqr'),
            ),
            const SizedBox(width: 10),
            _MethodChip(
              label: 'Ví MoMo QR',
              selected: _selectedMethod == 'momo_qr',
              onTap: () => setState(() => _selectedMethod = 'momo_qr'),
            ),
          ],
        ),
        const SizedBox(height: 22),
        SizedBox(
          width: double.infinity,
          height: 52,
          child: ElevatedButton(
            key: const Key('generate_qr_order_btn'),
            onPressed: widget.controller.isBillingBusy ? null : _handleCreateOrder,
            style: ElevatedButton.styleFrom(
              backgroundColor: DreamColors.lime,
              foregroundColor: DreamColors.ink,
              shape: const StadiumBorder(),
              elevation: 0,
            ),
            child: widget.controller.isBillingBusy
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text(
                    'Tạo mã QR thanh toán →',
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _buildQrCheckoutView(BuildContext context, DreamPaymentOrder order) {
    if (order.isPaid) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: DreamColors.darkCard,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Column(
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: const BoxDecoration(
                color: DreamColors.lime,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check_rounded, size: 38, color: DreamColors.ink),
            ),
            const SizedBox(height: 16),
            const Text(
              'Thanh toán thành công!',
              style: TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Gói ${order.planName} đã được kích hoạt. Âm thanh Lossless sẵn sàng.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: 13.5),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                key: const Key('qr_done_back_btn'),
                onPressed: () {
                  widget.controller.clearActiveQrOrder();
                  Navigator.of(context).pop();
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: DreamColors.lime,
                  foregroundColor: DreamColors.ink,
                  shape: const StadiumBorder(),
                  elevation: 0,
                ),
                child: const Text(
                  'Quay lại nghe nhạc Lossless',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: DreamColors.darkCard,
            borderRadius: BorderRadius.circular(26),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: DreamColors.lime,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      order.paymentMethod == 'momo_qr' ? 'MOMO QR' : 'VIETQR 24/7',
                      style: const TextStyle(
                        color: DreamColors.ink,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Hết hạn sau ${_formatCountdown(_remainingSeconds)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: DreamColors.lime,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const Text(
                'Quét mã QR để thanh toán',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '${order.planName} • ${_formatVnd(order.amountVnd)}',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.78), fontSize: 13.5),
              ),
              const SizedBox(height: 18),
              DreamQrMatrix(
                key: const Key('vietqr_code_widget'),
                payload: order.qrPayload,
                size: 210,
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Text(
                  'Trạng thái: Đang chờ chuyển khoản...',
                  style: TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: DreamColors.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: DreamColors.border),
          ),
          child: Column(
            children: [
              _InfoRow(label: 'Ngân hàng', value: order.bankName),
              _InfoRow(
                label: 'Số tài khoản',
                value: order.accountNumber,
                copyable: true,
              ),
              _InfoRow(label: 'Chủ tài khoản', value: order.accountName),
              _InfoRow(label: 'Số tiền', value: _formatVnd(order.amountVnd)),
              _InfoRow(
                label: 'Nội dung CK',
                value: order.transferContent,
                copyable: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            key: const Key('confirm_qr_payment_btn'),
            onPressed: widget.controller.isBillingBusy
                ? null
                : () async {
                    _countdownTimer?.cancel();
                    await widget.controller.confirmQrOrder();
                  },
            style: ElevatedButton.styleFrom(
              backgroundColor: DreamColors.lime,
              foregroundColor: DreamColors.ink,
              shape: const StadiumBorder(),
              elevation: 0,
            ),
            child: const Text(
              'Xác nhận đã thanh toán (Sandbox)',
              style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: widget.controller.refreshQrOrderStatus,
                style: OutlinedButton.styleFrom(shape: const StadiumBorder()),
                child: const Text('Kiểm tra trạng thái'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextButton(
                onPressed: () {
                  _countdownTimer?.cancel();
                  widget.controller.cancelQrOrder();
                },
                child: const Text('Hủy giao dịch', style: TextStyle(color: DreamColors.muted)),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _MethodChip extends StatelessWidget {
  const _MethodChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? DreamColors.ink : DreamColors.surfaceSoft,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : DreamColors.ink,
              fontWeight: FontWeight.w700,
              fontSize: 13,
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.label,
    required this.value,
    this.copyable = false,
  });

  final String label;
  final String value;
  final bool copyable;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontSize: 13, color: DreamColors.muted)),
          const SizedBox(width: 10),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Flexible(
                  child: Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: DreamColors.ink,
                    ),
                  ),
                ),
                if (copyable) ...[
                  const SizedBox(width: 6),
                  GestureDetector(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: value));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Đã sao chép: $value')),
                      );
                    },
                    child: const Icon(Icons.copy_rounded, size: 15, color: DreamColors.muted),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
