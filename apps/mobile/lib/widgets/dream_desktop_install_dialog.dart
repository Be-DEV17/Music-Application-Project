import 'package:material_ui/material_ui.dart';
import '../services/dream_desktop_install.dart';
import '../theme/dream_theme.dart';

/// Attempts native browser PWA installation first; if the browser didn't expose
/// `beforeinstallprompt` (for example on local self-signed HTTPS or already dismissed),
/// shows a concise Desktop installation sheet with 1-click launcher download.
Future<void> handleDesktopAppInstallTap(
  BuildContext context, {
  String? appUrl,
}) async {
  final outcome = await promptDesktopPwaInstall();
  if (!context.mounted) return;
  if (outcome == 'accepted') {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Đã cài Dream Music lên Desktop thành công!'),
      ),
    );
    return;
  }
  if (outcome == 'dismissed') return;

  final p = context.dream;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: p.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              gradient: DreamColors.violetAccentGradient,
              borderRadius: BorderRadius.circular(11),
            ),
            child: const Icon(
              Icons.desktop_windows_rounded,
              color: Colors.white,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Cài Dream Music trên Desktop',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: p.ink,
              ),
            ),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Chạy Dream Music như một ứng dụng Desktop độc lập (cửa sổ riêng, không thanh tab, nền động 60fps & đồng bộ tức thì):',
              style: TextStyle(fontSize: 13.5, color: p.muted, height: 1.4),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.surfaceSoft,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: p.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Cách 1 — Cài trực tiếp từ Edge / Chrome',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: p.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Nhấn biểu tượng Cài đặt trên góc phải thanh địa chỉ, hoặc mở Menu (⋮ / …) → Ứng dụng → Cài đặt trang này dưới dạng ứng dụng.',
                    style: TextStyle(fontSize: 12.5, color: p.muted, height: 1.35),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.surfaceSoft,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: p.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Cách 2 — Bộ mở nhanh Windows (.cmd)',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: p.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Tải tệp mở nhanh về máy tính, nhấp đúp để bật cửa sổ Dream Music Desktop riêng (hoạt động cả với https://localhost).',
                    style: TextStyle(fontSize: 12.5, color: p.muted, height: 1.35),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: Text('Đóng', style: TextStyle(color: p.muted)),
        ),
        FilledButton.icon(
          key: const Key('download_desktop_launcher_btn'),
          onPressed: () async {
            final ok = await downloadDesktopQuickLauncher(appUrl: appUrl);
            if (!ctx.mounted) return;
            Navigator.of(ctx).pop();
            if (ok && context.mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Đã tải Dream-Music-Desktop.cmd về máy tính!'),
                ),
              );
            }
          },
          style: FilledButton.styleFrom(
            backgroundColor: p.accent,
            foregroundColor: Colors.white,
            shape: const StadiumBorder(),
          ),
          icon: const Icon(Icons.download_rounded, size: 18),
          label: const Text(
            'Tải bộ mở nhanh (.cmd)',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    ),
  );
}
