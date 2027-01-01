import 'dart:async';
import 'package:file_picker/file_picker.dart';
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
  String _selectedMethod = 'momo_qr';
  Timer? _countdownTimer;
  int _remainingSeconds = 15 * 60;
  final _proofRefCtrl = TextEditingController();
  final _proofNoteCtrl = TextEditingController();
  List<int>? _proofImageBytes;
  String? _proofImageName;

  @override
  void initState() {
    super.initState();
    widget.controller.loadSubscriptionPlans();
    widget.controller.loadMomoConfig();
    widget.controller.loadPublicConfig();
    widget.controller.loadMyPaymentOrders();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _proofRefCtrl.dispose();
    _proofNoteCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickProofImage() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return;
    final f = picked.files.first;
    if (f.bytes == null || f.bytes!.isEmpty) return;
    if (f.bytes!.length > 5 * 1024 * 1024) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ảnh biên lai tối đa 5 MB.')),
      );
      return;
    }
    setState(() {
      _proofImageBytes = f.bytes;
      _proofImageName = f.name;
    });
  }

  Future<void> _submitProof() async {
    final ref = _proofRefCtrl.text.trim();
    if (ref.isEmpty && (_proofImageBytes == null || _proofImageBytes!.isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Vui lòng nhập mã giao dịch MoMo hoặc chọn ảnh biên lai.'),
        ),
      );
      return;
    }
    try {
      await widget.controller.submitQrOrderProof(
        reference: ref,
        note: _proofNoteCtrl.text.trim(),
        proofBytes: _proofImageBytes,
        proofFilename: _proofImageName,
      );
      _countdownTimer?.cancel();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã gửi xác nhận chuyển khoản MoMo! Chờ Admin duyệt để bật Dream.plus.'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không thể gửi xác nhận: $e')),
      );
    }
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
        final p = context.dream;

        return Scaffold(
          backgroundColor: p.background,
          appBar: AppBar(
            backgroundColor: p.background,
            elevation: 0,
            leading: IconButton(
              icon: Icon(Icons.arrow_back_ios_new_rounded, color: p.ink, size: 20),
              onPressed: () {
                widget.controller.clearActiveQrOrder();
                Navigator.of(context).pop();
              },
            ),
            title: Text(
              'Dream.plus',
              style: TextStyle(
                color: p.ink,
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
    final p = context.dream;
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
        Text(
          'Chọn gói thành viên',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: p.ink,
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
                color: isSelected ? p.heroCard : p.surface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: isSelected ? DreamColors.lime : p.border,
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
                            color: isSelected ? Colors.white : p.ink,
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
                      color: isSelected ? DreamColors.lime : p.ink,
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
                                color: isSelected ? Colors.white70 : p.muted,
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
        Text(
          'Phương thức thanh toán',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.ink),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            _MethodChip(
              label: 'Ví MoMo QR',
              selected: _selectedMethod == 'momo_qr',
              onTap: () => setState(() => _selectedMethod = 'momo_qr'),
            ),
            const SizedBox(width: 10),
            _MethodChip(
              label: 'VietQR Ngân hàng',
              selected: _selectedMethod == 'vietqr',
              onTap: () => setState(() => _selectedMethod = 'vietqr'),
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
              backgroundColor: DreamColors.violet,
              foregroundColor: Colors.white,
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
                color: DreamColors.violet,
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.check_rounded, size: 38, color: Colors.white),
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
                  backgroundColor: Colors.white,
                  foregroundColor: DreamColors.violetDeep,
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

    final momoCfg = widget.controller.momoConfig;
    final isMomo = order.paymentMethod == 'momo_qr' || order.paymentMethod == 'momo';
    final momoQrImageUrl = (isMomo && (momoCfg?.hasQrImage ?? false) && (momoCfg?.qrImageUrl.isNotEmpty ?? false))
        ? widget.controller.api.resolveMediaUrl(momoCfg!.qrImageUrl)
        : '';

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
                      color: isMomo ? const Color(0xFFA50064) : DreamColors.violet,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      isMomo ? 'MOMO QR' : 'VIETQR 24/7',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      order.isAwaitingReview
                          ? 'Đang chờ Admin xác minh'
                          : order.isRejected
                              ? 'Đơn bị từ chối'
                              : 'Hết hạn sau ${_formatCountdown(_remainingSeconds)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: DreamColors.orchid,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                isMomo ? 'Quét mã QR ví MoMo để thanh toán' : 'Quét mã QR để thanh toán',
                textAlign: TextAlign.center,
                style: const TextStyle(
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
              if (momoQrImageUrl.isNotEmpty)
                Container(
                  key: const Key('momo_custom_qr_image'),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Image.network(
                      momoQrImageUrl,
                      width: 210,
                      height: 210,
                      fit: BoxFit.contain,
                      errorBuilder: (_, _, _) => DreamQrMatrix(
                        key: const Key('vietqr_code_widget'),
                        payload: order.qrPayload,
                        size: 210,
                      ),
                    ),
                  ),
                )
              else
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
                child: Text(
                  order.isAwaitingReview
                      ? 'Trạng thái: Đã gửi xác nhận — Chờ Admin duyệt ✓'
                      : order.isRejected
                          ? 'Bị từ chối: ${order.reviewNote}'
                          : 'Trạng thái: Đang chờ chuyển khoản...',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
              if (isMomo && (momoCfg?.instructions.isNotEmpty ?? false)) ...[
                const SizedBox(height: 10),
                Text(
                  momoCfg!.instructions,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.68),
                    fontSize: 11.5,
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: context.dream.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: context.dream.border),
          ),
          child: Column(
            children: [
              _InfoRow(label: isMomo ? 'Ví nhận' : 'Ngân hàng', value: order.bankName),
              _InfoRow(
                label: isMomo ? 'SĐT MoMo' : 'Số tài khoản',
                value: order.accountNumber,
                copyable: true,
              ),
              _InfoRow(label: isMomo ? 'Tên chủ ví' : 'Chủ tài khoản', value: order.accountName),
              _InfoRow(label: 'Số tiền', value: _formatVnd(order.amountVnd)),
              _InfoRow(
                label: 'Nội dung CK',
                value: order.transferContent,
                copyable: true,
              ),
            ],
          ),
        ),
        if (!order.isAwaitingReview && !order.isRejected) ...[
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: context.dream.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: context.dream.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Sau khi chuyển khoản MoMo',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: context.dream.ink,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  key: const Key('momo_proof_ref_input'),
                  controller: _proofRefCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Mã giao dịch MoMo (hoặc 4 số cuối SĐT chuyển)',
                    hintText: 'Ví dụ: 52891023412',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        key: const Key('pick_momo_proof_image_btn'),
                        onPressed: widget.controller.isBillingBusy ? null : _pickProofImage,
                        icon: const Icon(Icons.receipt_long_rounded, size: 17),
                        label: Text(
                          _proofImageName ?? 'Đính kèm ảnh biên lai (tùy chọn)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton.icon(
                    key: const Key('submit_momo_proof_btn'),
                    onPressed: widget.controller.isBillingBusy ? null : _submitProof,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFA50064),
                      foregroundColor: Colors.white,
                      shape: const StadiumBorder(),
                      elevation: 0,
                    ),
                    icon: const Icon(Icons.send_rounded, size: 18),
                    label: const Text(
                      'Tôi đã chuyển khoản — Gửi duyệt',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (widget.controller.publicConfig.mockPaymentEnabled) ...[
          const SizedBox(height: 14),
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
                backgroundColor: DreamColors.violet,
                foregroundColor: Colors.white,
                shape: const StadiumBorder(),
                elevation: 0,
              ),
              child: const Text(
                'Xác nhận đã thanh toán (Sandbox)',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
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
    final p = context.dream;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? p.chipSelectedBg : p.surfaceSoft,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? p.chipSelectedFg : p.ink,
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
    final p = context.dream;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 13, color: p.muted)),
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
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: p.ink,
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
                    child: Icon(Icons.copy_rounded, size: 15, color: p.muted),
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
