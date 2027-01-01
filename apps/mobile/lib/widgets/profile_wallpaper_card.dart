import 'dart:ui' show PointerDeviceKind;
import 'package:cached_network_image/cached_network_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent, PointerSignalEvent;
import 'package:material_ui/material_ui.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import 'dream_smooth_background.dart';

/// Personalization & Live/Static Background Studio inside ProfileScreen.
/// Full CRUD (per AGENTS.md):
/// - Create: Upload custom static photo (.jpg/.png/.webp) OR live video (.mp4/.webm)
/// - Read: Built-in 1080p Tipsy Goddess video + gallery strip + live preview
/// - Update: Toggle Static/Live motion, Fill/Fit framing, rename custom item, tune ATK glass
/// - Delete: Prominent Delete button with confirmation, corner delete, Clear All, and Reset
class ProfileWallpaperCard extends StatefulWidget {
  const ProfileWallpaperCard({
    super.key,
    required this.controller,
  });

  final DreamAppController controller;

  @override
  State<ProfileWallpaperCard> createState() => _ProfileWallpaperCardState();
}

class _ProfileWallpaperCardState extends State<ProfileWallpaperCard> {
  bool _picking = false;
  late final ScrollController _galleryCtrl;
  bool _canScrollLeft = false;
  bool _canScrollRight = false;

  DreamAppController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    _galleryCtrl = ScrollController()..addListener(_updateGalleryArrows);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateGalleryArrows());
  }

  @override
  void didUpdateWidget(covariant ProfileWallpaperCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateGalleryArrows());
  }

  @override
  void dispose() {
    _galleryCtrl.removeListener(_updateGalleryArrows);
    _galleryCtrl.dispose();
    super.dispose();
  }

  void _updateGalleryArrows() {
    if (!mounted || !_galleryCtrl.hasClients) return;
    final pos = _galleryCtrl.position;
    final left = pos.pixels > 4;
    final right = pos.pixels < (pos.maxScrollExtent - 4);
    if (left != _canScrollLeft || right != _canScrollRight) {
      setState(() {
        _canScrollLeft = left;
        _canScrollRight = right;
      });
    }
  }

  void _scrollGalleryBy(double delta) {
    if (!_galleryCtrl.hasClients) return;
    final pos = _galleryCtrl.position;
    final target = (pos.pixels + delta).clamp(0.0, pos.maxScrollExtent);
    _galleryCtrl.animateTo(
      target,
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
  }

  void _handleGalleryPointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent && _galleryCtrl.hasClients) {
      final delta = event.scrollDelta.dx.abs() > 0
          ? event.scrollDelta.dx
          : event.scrollDelta.dy;
      if (delta == 0) return;
      final pos = _galleryCtrl.position;
      if (pos.maxScrollExtent <= 0) return;
      final target = (pos.pixels + delta).clamp(0.0, pos.maxScrollExtent);
      if ((target - pos.pixels).abs() > 0.5) {
        _galleryCtrl.jumpTo(target);
      }
    }
  }

  Future<void> _pickAndUploadWallpaper() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp', 'mp4', 'webm'],
        withData: true,
        allowMultiple: false,
      );
      if (result == null || result.files.isEmpty) return;
      final picked = result.files.first;
      final bytes = picked.bytes;
      if (bytes == null || bytes.isEmpty) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không đọc được dữ liệu file. Vui lòng thử file khác.'),
          ),
        );
        return;
      }
      final lower = picked.name.toLowerCase();
      final isVideo = lower.endsWith('.mp4') || lower.endsWith('.webm');
      final err = isVideo
          ? await controller.addCustomVideoWallpaper(
              name: picked.name,
              bytes: bytes,
            )
          : await controller.addCustomWallpaper(
              name: picked.name,
              bytes: bytes,
            );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            err ??
                (isVideo
                    ? 'Đã bật video nền động "${picked.name}" (Fill tràn khung)!'
                    : 'Đã áp dụng ảnh nền "${picked.name}" cho toàn bộ ứng dụng!'),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Lỗi chọn hình nền: $e')),
      );
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _showRenameDialog(DreamCustomWallpaper wp) async {
    final textCtrl = TextEditingController(text: wp.name);
    final nextName = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(wp.isVideo ? 'Đổi tên video nền' : 'Đổi tên ảnh nền'),
        content: TextField(
          key: const Key('rename_wallpaper_input'),
          controller: textCtrl,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'Nhập tên mới...',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const Key('rename_wallpaper_confirm_btn'),
            onPressed: () => Navigator.of(ctx).pop(textCtrl.text.trim()),
            child: const Text('Lưu tên'),
          ),
        ],
      ),
    );
    textCtrl.dispose();
    if (nextName != null && nextName.isNotEmpty) {
      await controller.renameCustomWallpaper(wp.id, nextName);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã đổi tên hình nền thành "$nextName".')),
      );
    }
  }

  Future<void> _confirmDeleteWallpaper(DreamCustomWallpaper wp) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(wp.isVideo ? 'Xóa video nền?' : 'Xóa ảnh nền?'),
        content: Text(
          'Bạn có chắc muốn xóa "${wp.name}" khỏi danh sách hình nền không?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const Key('confirm_delete_wallpaper_btn'),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Xóa'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.removeCustomWallpaper(wp.id);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã xóa hình nền "${wp.name}".')),
      );
    }
  }

  Future<void> _confirmClearAllWallpapers() async {
    final count = controller.customWallpapers.length;
    if (count == 0) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xóa tất cả nền đã tải?'),
        content: Text(
          'Toàn bộ $count ảnh/video bạn đã tải lên sẽ bị xóa và ứng dụng trở về nền mặc định.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Hủy'),
          ),
          FilledButton(
            key: const Key('confirm_clear_all_wallpapers_btn'),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.redAccent,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Xóa tất cả'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.clearAllCustomWallpapers();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã xóa toàn bộ hình nền đã tải lên.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    final wpActive = controller.isWallpaperActive;
    final activeCustom = controller.activeCustomWallpaper;
    final customCount = controller.customWallpapers.length;
    final isVideoSelected = controller.isCurrentWallpaperVideo;

    return DreamGlassCard(
      key: const Key('profile_wallpaper_section'),
      borderRadius: 24,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: p.accentSoft,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isVideoSelected
                      ? Icons.movie_filter_rounded
                      : Icons.wallpaper_rounded,
                  color: wpActive ? p.accent : p.accentSoftInk,
                  size: 20,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Thay đổi hình nền',
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: p.ink,
                      ),
                    ),
                    Text(
                      isVideoSelected
                          ? (controller.wallpaperMotionEnabled
                              ? 'Đang bật Nền động (Video Fill)'
                              : 'Đang bật Ảnh tĩnh (từ Video)')
                          : (customCount > 0
                              ? '$customCount nền đã tải • Hỗ trợ Ảnh & Video MP4'
                              : 'Hỗ trợ Ảnh tĩnh & Video nền động 1080p'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: p.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                key: const Key('upload_wallpaper_btn'),
                onPressed: _picking ? null : _pickAndUploadWallpaper,
                style: FilledButton.styleFrom(
                  backgroundColor: p.accent,
                  foregroundColor: p.accentInk,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 13,
                    vertical: 8,
                  ),
                  shape: const StadiumBorder(),
                ),
                icon: _picking
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: p.accentInk,
                        ),
                      )
                    : const Icon(Icons.add_photo_alternate_rounded, size: 17),
                label: const Text(
                  'Tải ảnh / Video',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Builder(
            builder: (ctx) {
              final isDesktop = MediaQuery.sizeOf(ctx).width >= 980;
              final listWidget = ListView(
                key: const Key('wallpaper_gallery_list'),
                controller: _galleryCtrl,
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                children: [
                _UploadTile(
                  onTap: _picking ? null : _pickAndUploadWallpaper,
                ),
                const SizedBox(width: 10),
                // Featured Built-in 1080p Video Background: Tipsy Goddess
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: _WallpaperThumb(
                    key: const Key('wallpaper_preset_tipsy_goddess'),
                    title: 'Tipsy Goddess',
                    subtitle: controller.wallpaperMotionEnabled
                        ? 'Video 1080p 60fps'
                        : 'Ảnh tĩnh HD',
                    badgeText: controller.wallpaperMotionEnabled ? 'ĐỘNG' : 'TĨNH',
                    selected: controller.isVideoPresetActive,
                    onTap: () => controller.selectWallpaper(
                      DreamAppController.presetTipsyGoddessId,
                    ),
                    background: Image.asset(
                      'assets/backgrounds/tipsy_goddess_static.jpg',
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                    ),
                  ),
                ),
                // User uploaded photos & videos
                ...controller.customWallpapers.map(
                  (wp) => Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: _WallpaperThumb(
                      key: Key('wallpaper_item_${wp.id}'),
                      deleteKey: Key('delete_wallpaper_${wp.id}'),
                      title: wp.name,
                      subtitle: wp.isVideo ? 'Video của bạn' : 'Ảnh của bạn',
                      badgeText: wp.isVideo ? 'VIDEO' : 'ẢNH',
                      selected: controller.wallpaperId == wp.id,
                      onTap: () => controller.selectWallpaper(wp.id),
                      onDelete: () => _confirmDeleteWallpaper(wp),
                      background: wp.isVideo
                          ? const DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    Color(0xFF5B21B6),
                                    Color(0xFF9333EA),
                                    Color(0xFF1E113A),
                                  ],
                                ),
                              ),
                              child: Center(
                                child: Icon(
                                  Icons.play_circle_outline_rounded,
                                  color: Colors.white70,
                                  size: 30,
                                ),
                              ),
                            )
                          : (wp.hasLocalBytes
                              ? Image.memory(
                                  wp.bytes,
                                  fit: BoxFit.cover,
                                  gaplessPlayback: true,
                                )
                              : CachedNetworkImage(
                                  imageUrl: wp.mediaUrl,
                                  fit: BoxFit.cover,
                                  placeholder: (_, _) => const ColoredBox(
                                    color: Color(0xFF1A162A),
                                  ),
                                  errorWidget: (_, _, _) => const ColoredBox(
                                    color: Color(0xFF1A162A),
                                    child: Center(
                                      child: Icon(
                                        Icons.image_outlined,
                                        color: Colors.white54,
                                      ),
                                    ),
                                  ),
                                )),
                    ),
                  ),
                ),
                // Obsidian Midnight preset
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: _WallpaperThumb(
                    key: const Key('wallpaper_preset_obsidian'),
                    title: 'Obsidian',
                    subtitle: 'ATK Glass',
                    selected: controller.wallpaperId == 'obsidian',
                    onTap: () => controller.selectWallpaper('obsidian'),
                    background: const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            Color(0xFF283044),
                            Color(0xFF131620),
                            Color(0xFF0A0C12),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                // Default Violet Silk preset
                _WallpaperThumb(
                  key: const Key('wallpaper_preset_none'),
                  title: 'Violet Silk',
                  subtitle: 'Mặc định',
                  selected: controller.wallpaperId == 'none',
                  onTap: () => controller.selectWallpaper('none'),
                  background: const DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          Color(0xFFFAF8FF),
                          Color(0xFFDDD6FE),
                          Color(0xFF7C3AED),
                        ],
                      ),
                    ),
                  ),
                ),
                ],
              );

              // On Mobile (< 980px): pure hand-swipe ListView with NO horizontal scrollbar bar & NO arrow buttons.
              if (!isDesktop) {
                return SizedBox(
                  height: 98,
                  child: ScrollConfiguration(
                    behavior: const _WallpaperGalleryScrollBehavior(),
                    child: listWidget,
                  ),
                );
              }

              // On Desktop (>= 980px): keep interactive horizontal scrollbar, mouse-drag, wheel scroll, and < > arrows.
              return SizedBox(
                height: 108,
                child: Listener(
                  onPointerSignal: _handleGalleryPointerSignal,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.grab,
                    child: Stack(
                      children: [
                        ScrollConfiguration(
                          behavior: const _WallpaperGalleryScrollBehavior(),
                          child: Scrollbar(
                            controller: _galleryCtrl,
                            thumbVisibility: _canScrollLeft || _canScrollRight,
                            interactive: true,
                            thickness: 4,
                            radius: const Radius.circular(99),
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: listWidget,
                            ),
                          ),
                        ),
                        if (_canScrollLeft)
                          Positioned(
                            left: 4,
                            top: 30,
                            child: _GalleryArrowButton(
                              key: const Key('wallpaper_scroll_left_btn'),
                              icon: Icons.chevron_left_rounded,
                              tooltip: 'Kéo sang trái',
                              onTap: () => _scrollGalleryBy(-240),
                            ),
                          ),
                        if (_canScrollRight)
                          Positioned(
                            right: 4,
                            top: 30,
                            child: _GalleryArrowButton(
                              key: const Key('wallpaper_scroll_right_btn'),
                              icon: Icons.chevron_right_rounded,
                              tooltip: 'Kéo sang phải',
                              onTap: () => _scrollGalleryBy(240),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),

          // Explicit CRUD action row for custom uploaded items (Update + Delete)
          if (activeCustom != null || customCount > 0) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (activeCustom != null) ...[
                  OutlinedButton.icon(
                    key: const Key('rename_wallpaper_btn'),
                    onPressed: () => _showRenameDialog(activeCustom),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: p.ink,
                      side: BorderSide(color: p.border),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      shape: const StadiumBorder(),
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text(
                      'Đổi tên nền',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    key: const Key('delete_active_wallpaper_btn'),
                    onPressed: () => _confirmDeleteWallpaper(activeCustom),
                    style: FilledButton.styleFrom(
                      backgroundColor: p.dangerBg,
                      foregroundColor: Colors.redAccent,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      shape: const StadiumBorder(),
                    ),
                    icon: const Icon(Icons.delete_outline_rounded, size: 16),
                    label: const Text(
                      'Xóa ảnh nền này',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
                if (customCount >= 2)
                  TextButton.icon(
                    key: const Key('clear_all_wallpapers_btn'),
                    onPressed: _confirmClearAllWallpapers,
                    style: TextButton.styleFrom(
                      foregroundColor: Colors.redAccent,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                    icon: const Icon(Icons.delete_sweep_outlined, size: 17),
                    label: Text(
                      'Xóa tất cả ($customCount)',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
              ],
            ),
          ],

          if (wpActive) ...[
            const SizedBox(height: 14),
            Divider(height: 1, color: p.border),
            const SizedBox(height: 12),

            // Motion toggle (Nền động / Ảnh tĩnh) + Fill Background toggle (Fill / Fit)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Chế độ hiển thị & Fill nền',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: p.ink,
                  ),
                ),
                TextButton(
                  key: const Key('reset_wallpaper_btn'),
                  onPressed: controller.resetWallpaperToDefault,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    'Về mặc định',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: p.muted,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (isVideoSelected) ...[
                  ChoiceChip(
                    key: const Key('wallpaper_mode_live_chip'),
                    avatar: Icon(
                      Icons.motion_photos_on_rounded,
                      size: 16,
                      color: controller.wallpaperMotionEnabled
                          ? p.accentInk
                          : p.ink,
                    ),
                    label: const Text('Nền động (60fps)'),
                    selected: controller.wallpaperMotionEnabled,
                    showCheckmark: false,
                    selectedColor: p.accent,
                    backgroundColor: p.surfaceSoft,
                    side: BorderSide(
                      color: controller.wallpaperMotionEnabled
                          ? Colors.transparent
                          : p.border,
                    ),
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: controller.wallpaperMotionEnabled
                          ? p.accentInk
                          : p.ink,
                    ),
                    onSelected: (_) =>
                        controller.setWallpaperMotionEnabled(true),
                  ),
                  ChoiceChip(
                    key: const Key('wallpaper_mode_static_chip'),
                    avatar: Icon(
                      Icons.image_outlined,
                      size: 16,
                      color: !controller.wallpaperMotionEnabled
                          ? p.accentInk
                          : p.ink,
                    ),
                    label: const Text('Ảnh tĩnh'),
                    selected: !controller.wallpaperMotionEnabled,
                    showCheckmark: false,
                    selectedColor: p.accent,
                    backgroundColor: p.surfaceSoft,
                    side: BorderSide(
                      color: !controller.wallpaperMotionEnabled
                          ? Colors.transparent
                          : p.border,
                    ),
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: !controller.wallpaperMotionEnabled
                          ? p.accentInk
                          : p.ink,
                    ),
                    onSelected: (_) =>
                        controller.setWallpaperMotionEnabled(false),
                  ),
                ],
                ChoiceChip(
                  key: const Key('wallpaper_fit_cover_chip'),
                  avatar: Icon(
                    Icons.aspect_ratio_rounded,
                    size: 16,
                    color: controller.wallpaperFit == 'cover' ? p.accentInk : p.ink,
                  ),
                  label: const Text('Fill tràn khung'),
                  selected: controller.wallpaperFit == 'cover',
                  showCheckmark: false,
                  selectedColor: p.accent,
                  backgroundColor: p.surfaceSoft,
                  side: BorderSide(
                    color: controller.wallpaperFit == 'cover'
                        ? Colors.transparent
                        : p.border,
                  ),
                  labelStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: controller.wallpaperFit == 'cover' ? p.accentInk : p.ink,
                  ),
                  onSelected: (_) => controller.setWallpaperFit('cover'),
                ),
                ChoiceChip(
                  key: const Key('wallpaper_fit_contain_chip'),
                  avatar: Icon(
                    Icons.fit_screen_rounded,
                    size: 16,
                    color: controller.wallpaperFit == 'contain' ? p.accentInk : p.ink,
                  ),
                  label: const Text('Vừa khung (Fit)'),
                  selected: controller.wallpaperFit == 'contain',
                  showCheckmark: false,
                  selectedColor: p.accent,
                  backgroundColor: p.surfaceSoft,
                  side: BorderSide(
                    color: controller.wallpaperFit == 'contain'
                        ? Colors.transparent
                        : p.border,
                  ),
                  labelStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: controller.wallpaperFit == 'contain' ? p.accentInk : p.ink,
                  ),
                  onSelected: (_) => controller.setWallpaperFit('contain'),
                ),
                ChoiceChip(
                  key: const Key('wallpaper_fit_fill_chip'),
                  avatar: Icon(
                    Icons.open_in_full_rounded,
                    size: 16,
                    color: controller.wallpaperFit == 'fill' ? p.accentInk : p.ink,
                  ),
                  label: const Text('Ép khít (Fill)'),
                  selected: controller.wallpaperFit == 'fill',
                  showCheckmark: false,
                  selectedColor: p.accent,
                  backgroundColor: p.surfaceSoft,
                  side: BorderSide(
                    color: controller.wallpaperFit == 'fill'
                        ? Colors.transparent
                        : p.border,
                  ),
                  labelStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: controller.wallpaperFit == 'fill' ? p.accentInk : p.ink,
                  ),
                  onSelected: (_) => controller.setWallpaperFit('fill'),
                ),
              ],
            ),

            const SizedBox(height: 12),
            Text(
              'Tông màu kính',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: p.ink,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                for (final tone in const [
                  ('obsidian', 'ATK Obsidian (Trắng Bạc)'),
                  ('warm', 'Hoàng Hôn Ấm'),
                  ('violet', 'Violet Glass'),
                ])
                  ChoiceChip(
                    key: Key('wallpaper_tone_${tone.$1}'),
                    label: Text(tone.$2),
                    selected: controller.wallpaperTone == tone.$1,
                    showCheckmark: false,
                    selectedColor: p.accent,
                    backgroundColor: p.surfaceSoft,
                    side: BorderSide(
                      color: controller.wallpaperTone == tone.$1
                          ? Colors.transparent
                          : p.border,
                    ),
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: controller.wallpaperTone == tone.$1
                          ? p.accentInk
                          : p.ink,
                    ),
                    onSelected: (_) => controller.setWallpaperTone(tone.$1),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            _TuneSlider(
              label: 'Độ tối lớp phủ',
              valueLabel: '${(controller.wallpaperDim * 100).round()}%',
              value: controller.wallpaperDim,
              min: 0.0,
              max: 0.75,
              onChanged: controller.setWallpaperDim,
            ),
            _TuneSlider(
              label: 'Độ mờ ảnh nền (Blur)',
              valueLabel: '${controller.wallpaperBlur.round()}px',
              value: controller.wallpaperBlur,
              min: 0.0,
              max: 16.0,
              onChanged: controller.setWallpaperBlur,
            ),
            _TuneSlider(
              label: 'Độ đậm thẻ kính',
              valueLabel: '${(controller.wallpaperGlass * 100).round()}%',
              value: controller.wallpaperGlass,
              min: 0.10,
              max: 0.85,
              onChanged: controller.setWallpaperGlass,
            ),
          ],
        ],
      ),
    );
  }
}

class _UploadTile extends StatelessWidget {
  const _UploadTile({required this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    return InkWell(
      key: const Key('upload_wallpaper_tile'),
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        width: 112,
        decoration: BoxDecoration(
          color: p.surfaceSoft.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: p.accent.withValues(alpha: 0.45),
            width: 1.4,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.add_photo_alternate_outlined, color: p.accent, size: 24),
            const SizedBox(height: 5),
            Text(
              'Tải ảnh / Video',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: p.ink,
              ),
            ),
            Text(
              'JPG / MP4',
              style: TextStyle(fontSize: 10, color: p.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _WallpaperThumb extends StatelessWidget {
  const _WallpaperThumb({
    super.key,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
    required this.background,
    this.badgeText,
    this.onDelete,
    this.deleteKey,
  });

  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;
  final Widget background;
  final String? badgeText;
  final VoidCallback? onDelete;
  final Key? deleteKey;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 132,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: selected ? p.accent : p.border,
            width: selected ? 2.2 : 1,
          ),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(14.5),
          child: Stack(
            fit: StackFit.expand,
            children: [
              background,
              const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0x28000000),
                      Color(0x38000000),
                      Color(0xCC000000),
                    ],
                  ),
                ),
              ),
              if (badgeText != null && onDelete == null)
                Positioned(
                  top: 6,
                  left: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Text(
                      badgeText!,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ),
              if (selected)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    width: 22,
                    height: 22,
                    decoration: BoxDecoration(
                      color: p.accent,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.check_rounded,
                      size: 14,
                      color: p.accentInk,
                    ),
                  ),
                ),
              if (onDelete != null)
                Positioned(
                  top: 5,
                  left: 5,
                  child: Tooltip(
                    message: 'Xóa hình nền này',
                    child: GestureDetector(
                      key: deleteKey,
                      onTap: onDelete,
                      child: Container(
                        width: 24,
                        height: 24,
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.65),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close_rounded,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
              Positioned(
                left: 8,
                right: 8,
                bottom: 7,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TuneSlider extends StatelessWidget {
  const _TuneSlider({
    required this.label,
    required this.valueLabel,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final String valueLabel;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: p.ink,
              ),
            ),
            Text(
              valueLabel,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: p.muted,
              ),
            ),
          ],
        ),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            activeTrackColor: p.accent,
            inactiveTrackColor: p.border,
            thumbColor: p.accent,
            trackHeight: 3,
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
          ),
          child: Slider(
            value: value.clamp(min, max),
            min: min,
            max: max,
            onChanged: onChanged,
          ),
        ),
      ],
    );
  }
}

class _WallpaperGalleryScrollBehavior extends MaterialScrollBehavior {
  const _WallpaperGalleryScrollBehavior();

  @override
  Set<PointerDeviceKind> get dragDevices => const {
        PointerDeviceKind.touch,
        PointerDeviceKind.mouse,
        PointerDeviceKind.trackpad,
        PointerDeviceKind.stylus,
        PointerDeviceKind.invertedStylus,
      };
}

class _GalleryArrowButton extends StatelessWidget {
  const _GalleryArrowButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: p.surface.withValues(alpha: 0.92),
        elevation: 3,
        shape: CircleBorder(
          side: BorderSide(color: p.border),
        ),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: SizedBox(
            width: 30,
            height: 30,
            child: Icon(
              icon,
              size: 20,
              color: p.ink,
            ),
          ),
        ),
      ),
    );
  }
}
