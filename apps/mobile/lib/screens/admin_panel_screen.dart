import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../models/dream_models.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_smooth_background.dart';

class AdminPanelScreen extends StatefulWidget {
  const AdminPanelScreen({super.key, required this.controller});

  final DreamAppController controller;

  @override
  State<AdminPanelScreen> createState() => _AdminPanelScreenState();
}

class _AdminPanelScreenState extends State<AdminPanelScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  String _statusFilter = 'awaiting_review';
  String _selectedMode = 'personal_qr';
  final _walletNameCtrl = TextEditingController();
  final _walletPhoneCtrl = TextEditingController();
  final _instructionsCtrl = TextEditingController();
  bool _configHydrated = false;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 3, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _refresh();
    });
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    _walletNameCtrl.dispose();
    _walletPhoneCtrl.dispose();
    _instructionsCtrl.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    await widget.controller.loadAdminPaymentOrders(
      status: _statusFilter == 'all' ? null : _statusFilter,
    );
    _hydrateConfigFields(force: !_configHydrated);
  }

  void _hydrateConfigFields({bool force = false}) {
    final cfg = widget.controller.momoConfig;
    if (cfg == null) return;
    if (!force && _configHydrated) return;
    _configHydrated = true;
    _selectedMode = cfg.mode;
    _walletNameCtrl.text = cfg.walletName;
    _walletPhoneCtrl.text = cfg.walletPhone;
    _instructionsCtrl.text = cfg.instructions;
    if (mounted) setState(() {});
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

  Future<void> _handleUploadQr() async {
    final picked = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return;
    final file = picked.files.first;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) return;
    if (bytes.length > 5 * 1024 * 1024) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Ảnh QR MoMo tối đa 5 MB.')),
      );
      return;
    }
    try {
      await widget.controller.adminUploadMomoQr(
        bytes: bytes,
        filename: file.name,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã tải ảnh mã QR MoMo mới lên máy chủ ✓')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không thể tải ảnh QR: $e')),
      );
    }
  }

  Future<void> _handleDeleteQr() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa ảnh QR MoMo hiện tại?'),
        content: const Text(
          'Ảnh QR MoMo tùy chỉnh sẽ bị xóa khỏi máy chủ và quay về mã QR mặc định.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const Key('admin_confirm_delete_momo_qr_btn'),
            style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Xóa ảnh QR'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.controller.adminDeleteMomoQr();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã xóa ảnh QR MoMo tùy chỉnh.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không thể xóa ảnh QR: $e')),
      );
    }
  }

  Future<void> _handleSaveConfig() async {
    try {
      await widget.controller.adminSaveMomoConfig(
        mode: _selectedMode,
        walletName: _walletNameCtrl.text.trim(),
        walletPhone: _walletPhoneCtrl.text.trim(),
        instructions: _instructionsCtrl.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã lưu cấu hình thanh toán MoMo ✓')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi lưu cấu hình: $e')),
      );
    }
  }

  Future<void> _handleApprove(DreamPaymentOrder order) async {
    try {
      await widget.controller.adminApproveOrder(
        order.id,
        note: 'Đã đối soát giao dịch MoMo thành công.',
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã duyệt đơn ${order.transferContent} & kích hoạt Dream.plus ✓'),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không thể duyệt đơn: $e')),
      );
    }
  }

  Future<void> _handleReject(DreamPaymentOrder order) async {
    final reason = await showDialog<String>(
      context: context,
      builder: (_) => const _RejectOrderDialog(),
    );
    if (reason == null) return;
    try {
      await widget.controller.adminRejectOrder(order.id, note: reason);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã từ chối đơn ${order.transferContent}.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi từ chối đơn: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final busy = widget.controller.isAdminBusy;
        return Scaffold(
          backgroundColor: p.background,
          appBar: AppBar(
            backgroundColor: p.background,
            elevation: 0,
            title: Text(
              'Admin Dashboard • Dream Music',
              style: TextStyle(
                color: p.ink,
                fontWeight: FontWeight.w800,
                fontSize: 18,
              ),
            ),
            actions: [
              IconButton(
                tooltip: 'Tải lại',
                onPressed: busy ? null : _refresh,
                icon: Icon(Icons.refresh_rounded, color: p.ink),
              ),
            ],
            bottom: TabBar(
              controller: _tabCtrl,
              labelColor: p.accent,
              unselectedLabelColor: p.muted,
              indicatorColor: p.accent,
              isScrollable: true,
              tabs: const [
                Tab(
                  key: Key('admin_tab_dashboard'),
                  text: 'Dashboard Thống kê',
                ),
                Tab(
                  key: Key('admin_tab_orders'),
                  text: 'Duyệt đơn MoMo',
                ),
                Tab(
                  key: Key('admin_tab_momo_qr'),
                  text: 'Cấu hình QR MoMo',
                ),
              ],
            ),
          ),
          body: DreamSmoothBackground(
            child: TabBarView(
              controller: _tabCtrl,
              children: [
                _buildDashboardTab(context, busy),
                _buildOrdersTab(context, busy),
                _buildMomoConfigTab(context, busy),
              ],
            ),
          ),
        );
      },
    );
  }

  String _formatStorageBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    if (bytes < 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
  }

  String _sourceLabel(String src) {
    return switch (src) {
      'upload' => 'Cộng đồng Upload',
      'audius' => 'Audius (Full)',
      'deezer' => 'Deezer Charts',
      'itunes' => 'Apple iTunes',
      'jamendo' => 'Jamendo CC',
      'spotify' => 'Spotify API',
      _ => src.toUpperCase(),
    };
  }

  Widget _buildDashboardTab(BuildContext context, bool busy) {
    final p = context.dream;
    final stats = widget.controller.adminDashboard;
    if (stats == null) {
      return Center(
        child: busy
            ? const CircularProgressIndicator()
            : TextButton.icon(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Tải dữ liệu thống kê'),
              ),
      );
    }

    final totalTracks = stats.totalTracks;
    final maxSourceCount = stats.tracksBySource.values.fold<int>(
      1,
      (prev, e) => e > prev ? e : prev,
    );
    final genreEntries = stats.tracksByGenre.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
      children: [
        // Hero KPI: Total Tracks on the App
        Container(
          key: const Key('admin_dashboard_total_tracks_card'),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            gradient: DreamColors.violetHeroGradient,
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: DreamColors.violet.withValues(alpha: 0.28),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.library_music_rounded, color: Colors.white, size: 22),
                  SizedBox(width: 8),
                  Text(
                    'TỔNG SỐ BẢN NHẠC TRÊN APP',
                    style: TextStyle(
                      color: Colors.white70,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                '$totalTracks bài hát',
                key: const Key('admin_dashboard_total_tracks_value'),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 32,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.8,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _heroBadge('Upload: ${stats.uploadedTracksCount}'),
                  _heroBadge('Công khai: ${stats.publicUploadedTracksCount}'),
                  _heroBadge('Riêng tư: ${stats.privateUploadedTracksCount}'),
                  _heroBadge('Kho ngoài: ${stats.externalTracksCount}'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Secondary KPI Grid
        LayoutBuilder(
          builder: (context, constraints) {
            final crossCount = constraints.maxWidth > 680 ? 4 : 2;
            return GridView.count(
              crossAxisCount: crossCount,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 10,
              crossAxisSpacing: 10,
              childAspectRatio: crossCount == 4 ? 1.55 : 1.45,
              children: [
                _kpiTile(
                  p,
                  icon: Icons.people_alt_rounded,
                  label: 'Người dùng',
                  value: '${stats.totalUsers}',
                  sub: 'Plus: ${stats.plusUsers} • Admin: ${stats.adminUsers}',
                ),
                _kpiTile(
                  p,
                  icon: Icons.groups_rounded,
                  label: 'Phòng nghe chung',
                  value: '${stats.activeRoomsCount}',
                  sub: 'WebSocket Live: ${stats.activeWsConnections}',
                ),
                _kpiTile(
                  p,
                  icon: Icons.payments_rounded,
                  label: 'Doanh thu MoMo',
                  value: _formatVnd(stats.totalRevenueVnd),
                  sub: 'Đã duyệt: ${stats.paidOrdersCount} • Chờ: ${stats.pendingPaymentOrdersCount}',
                ),
                _kpiTile(
                  p,
                  icon: Icons.storage_rounded,
                  label: 'Lưu trữ Media',
                  value: _formatStorageBytes(stats.totalAudioBytes + stats.totalWallpaperBytes),
                  sub: 'Nghe: ${stats.totalPlays} • Tải: ${stats.totalDownloads}',
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 14),
        // Breakdown by Music Source
        DreamGlassCard(
          borderRadius: 22,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Phân bổ bản nhạc theo nguồn',
                style: TextStyle(color: p.ink, fontSize: 16, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              if (stats.tracksBySource.isEmpty)
                Text('Chưa có dữ liệu nguồn nhạc.', style: TextStyle(color: p.muted))
              else
                ...stats.tracksBySource.entries.map((entry) {
                  final ratio = (entry.value / maxSourceCount).clamp(0.0, 1.0);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _sourceLabel(entry.key),
                              style: TextStyle(
                                color: p.ink,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              '${entry.value} bài',
                              style: TextStyle(
                                color: p.accent,
                                fontWeight: FontWeight.w800,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 5),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: ratio,
                            minHeight: 7,
                            backgroundColor: p.surfaceSoft,
                            valueColor: AlwaysStoppedAnimation<Color>(p.accent),
                          ),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
        if (genreEntries.isNotEmpty) ...[
          const SizedBox(height: 14),
          DreamGlassCard(
            borderRadius: 22,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Thống kê theo thể loại',
                  style: TextStyle(color: p.ink, fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: genreEntries
                      .map(
                        (e) => Chip(
                          label: Text('${e.key}: ${e.value} bài'),
                        ),
                      )
                      .toList(),
                ),
              ],
            ),
          ),
        ],
        if (stats.recentUploadedTracks.isNotEmpty) ...[
          const SizedBox(height: 14),
          DreamGlassCard(
            borderRadius: 22,
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Bản nhạc mới tải lên gần đây',
                  style: TextStyle(color: p.ink, fontSize: 16, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                ...stats.recentUploadedTracks.map(
                  (t) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: p.accentSoft,
                      child: Icon(Icons.music_note_rounded, color: p.accent),
                    ),
                    title: Text(
                      t.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: p.ink, fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${t.artistName} • ${t.visibility == 'public' ? 'Công khai' : 'Riêng tư'}',
                      style: TextStyle(color: p.muted, fontSize: 12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _heroBadge(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }

  Widget _kpiTile(
    DreamPalette p, {
    required IconData icon,
    required String label,
    required String value,
    required String sub,
  }) {
    return DreamGlassCard(
      borderRadius: 18,
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: p.accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: p.muted, fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: p.ink, fontSize: 20, fontWeight: FontWeight.w900),
          ),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(color: p.muted, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _buildOrdersTab(BuildContext context, bool busy) {
    final p = context.dream;
    final orders = widget.controller.adminPaymentOrders;
    const filters = [
      ('awaiting_review', 'Chờ duyệt'),
      ('all', 'Tất cả'),
      ('paid', 'Đã duyệt'),
      ('rejected', 'Từ chối'),
    ];

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: filters.map((item) {
            final selected = _statusFilter == item.$1;
            return ChoiceChip(
              key: Key('admin_order_filter_${item.$1}'),
              label: Text(item.$2),
              selected: selected,
              onSelected: (_) {
                setState(() => _statusFilter = item.$1);
                _refresh();
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 14),
        if (busy && orders.isEmpty)
          const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: CircularProgressIndicator(),
            ),
          )
        else if (orders.isEmpty)
          DreamGlassCard(
            borderRadius: 20,
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Icon(Icons.verified_outlined, size: 42, color: p.muted),
                const SizedBox(height: 10),
                Text(
                  'Chưa có đơn thanh toán nào trong mục này.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: p.muted, fontSize: 14),
                ),
              ],
            ),
          )
        else
          ...orders.map((order) => _buildOrderCard(context, order, busy)),
      ],
    );
  }

  Widget _buildOrderCard(
    BuildContext context,
    DreamPaymentOrder order,
    bool busy,
  ) {
    final p = context.dream;
    final statusColor = switch (order.status) {
      'paid' => Colors.green,
      'awaiting_review' => Colors.amber.shade700,
      'rejected' => Colors.redAccent,
      _ => p.muted,
    };
    final statusLabel = switch (order.status) {
      'paid' => 'ĐÃ DUYỆT',
      'awaiting_review' => 'CHỜ DUYỆT',
      'rejected' => 'TỪ CHỐI',
      'cancelled' => 'ĐÃ HỦY',
      'expired' => 'HẾT HẠN',
      _ => 'CHỜ CK',
    };

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DreamGlassCard(
        key: Key('admin_order_card_${order.id}'),
        borderRadius: 20,
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${order.planName} • ${_formatVnd(order.amountVnd)}',
                    style: TextStyle(
                      color: p.ink,
                      fontWeight: FontWeight.w800,
                      fontSize: 15.5,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Khách hàng: ${order.userDisplayName.isNotEmpty ? order.userDisplayName : order.userEmail} (${order.userEmail})',
              style: TextStyle(color: p.muted, fontSize: 12.5),
            ),
            const SizedBox(height: 4),
            Text(
              'Nội dung CK: ${order.transferContent}',
              style: TextStyle(color: p.ink, fontSize: 13, fontWeight: FontWeight.w700),
            ),
            if (order.proofReference.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Mã GD MoMo: ${order.proofReference}',
                style: TextStyle(color: p.accent, fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ],
            if (order.proofNote.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Ghi chú khách: ${order.proofNote}',
                style: TextStyle(color: p.muted, fontSize: 12.5),
              ),
            ],
            if (order.reviewNote.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                'Ghi chú duyệt: ${order.reviewNote}',
                style: TextStyle(color: p.muted, fontSize: 12),
              ),
            ],
            if (order.status == 'awaiting_review' || order.status == 'pending') ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      key: Key('admin_approve_order_${order.id}'),
                      onPressed: busy ? null : () => _handleApprove(order),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: DreamColors.violet,
                        foregroundColor: Colors.white,
                        shape: const StadiumBorder(),
                      ),
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text('Duyệt & Bật Plus'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    key: Key('admin_reject_order_${order.id}'),
                    onPressed: busy ? null : () => _handleReject(order),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.redAccent,
                      side: const BorderSide(color: Colors.redAccent),
                      shape: const StadiumBorder(),
                    ),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    label: const Text('Từ chối'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildMomoConfigTab(BuildContext context, bool busy) {
    final p = context.dream;
    final cfg = widget.controller.momoConfig ?? const DreamMomoConfig();
    final qrUrl = cfg.qrImageUrl.isNotEmpty
        ? widget.controller.api.resolveMediaUrl(cfg.qrImageUrl)
        : '';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 36),
      children: [
        DreamGlassCard(
          borderRadius: 22,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Ảnh mã QR MoMo nhận thanh toán',
                style: TextStyle(
                  color: p.ink,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Tải lên ảnh mã QR ví MoMo cá nhân của bạn (PNG/JPG/WEBP ≤ 5MB). Khách nâng cấp Dream.plus sẽ thấy đúng mã QR này.',
                style: TextStyle(color: p.muted, fontSize: 12.5),
              ),
              const SizedBox(height: 14),
              Center(
                child: qrUrl.isNotEmpty
                    ? ClipRRect(
                        key: const Key('admin_momo_qr_preview'),
                        borderRadius: BorderRadius.circular(18),
                        child: Image.network(
                          qrUrl,
                          width: 210,
                          height: 210,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) => _emptyQrPlaceholder(p),
                        ),
                      )
                    : _emptyQrPlaceholder(p),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      key: const Key('admin_upload_momo_qr_btn'),
                      onPressed: busy ? null : _handleUploadQr,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: DreamColors.violet,
                        foregroundColor: Colors.white,
                        shape: const StadiumBorder(),
                      ),
                      icon: const Icon(Icons.upload_rounded, size: 18),
                      label: Text(
                        cfg.hasCustomQrImage ? 'Đổi ảnh QR MoMo' : 'Tải ảnh QR MoMo',
                      ),
                    ),
                  ),
                  if (cfg.hasCustomQrImage) ...[
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      key: const Key('admin_delete_momo_qr_btn'),
                      onPressed: busy ? null : _handleDeleteQr,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.redAccent,
                        side: const BorderSide(color: Colors.redAccent),
                        shape: const StadiumBorder(),
                      ),
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                      label: const Text('Xóa ảnh QR'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        DreamGlassCard(
          borderRadius: 22,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Thông tin ví MoMo & Chế độ đối soát',
                style: TextStyle(
                  color: p.ink,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: const Text('QR MoMo cá nhân (Admin duyệt)'),
                    selected: _selectedMode == 'personal_qr',
                    onSelected: (_) => setState(() => _selectedMode = 'personal_qr'),
                  ),
                  ChoiceChip(
                    label: const Text('MoMo Business IPN (Tự động)'),
                    selected: _selectedMode == 'business_ipn',
                    onSelected: (_) => setState(() => _selectedMode = 'business_ipn'),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              TextField(
                key: const Key('admin_momo_wallet_name_input'),
                controller: _walletNameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Tên chủ ví MoMo',
                  hintText: 'Ví dụ: NGUYEN VAN A',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('admin_momo_wallet_phone_input'),
                controller: _walletPhoneCtrl,
                decoration: const InputDecoration(
                  labelText: 'Số điện thoại MoMo',
                  hintText: '09xx xxx xxx',
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('admin_momo_instructions_input'),
                controller: _instructionsCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText: 'Hướng dẫn chuyển khoản hiển thị cho khách',
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 46,
                child: ElevatedButton(
                  key: const Key('admin_save_momo_config_btn'),
                  onPressed: busy ? null : _handleSaveConfig,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: p.accent,
                    foregroundColor: p.accentInk,
                    shape: const StadiumBorder(),
                  ),
                  child: const Text(
                    'Lưu cấu hình MoMo',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _emptyQrPlaceholder(DreamPalette p) {
    return Container(
      width: 200,
      height: 200,
      decoration: BoxDecoration(
        color: p.surfaceSoft,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: p.border),
      ),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.qr_code_2_rounded, size: 54, color: p.muted),
          const SizedBox(height: 8),
          Text(
            'Chưa có ảnh QR MoMo tùy chỉnh.\nHệ thống sẽ tự vẽ mã QR dự phòng.',
            textAlign: TextAlign.center,
            style: TextStyle(color: p.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

class _RejectOrderDialog extends StatefulWidget {
  const _RejectOrderDialog();

  @override
  State<_RejectOrderDialog> createState() => _RejectOrderDialogState();
}

class _RejectOrderDialogState extends State<_RejectOrderDialog> {
  final TextEditingController _reasonCtrl = TextEditingController(
    text: 'Chưa nhận được giao dịch MoMo khớp mã đơn.',
  );

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Từ chối đơn thanh toán'),
      content: TextField(
        key: const Key('admin_reject_reason_input'),
        controller: _reasonCtrl,
        decoration: const InputDecoration(
          labelText: 'Lý do từ chối',
          hintText: 'Ví dụ: Sai số tiền hoặc chưa thấy giao dịch',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          key: const Key('admin_reject_confirm_btn'),
          style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
          onPressed: () => Navigator.of(context).pop(_reasonCtrl.text.trim()),
          child: const Text('Từ chối đơn'),
        ),
      ],
    );
  }
}
