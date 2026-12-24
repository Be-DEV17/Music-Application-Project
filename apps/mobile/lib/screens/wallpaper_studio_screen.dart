import 'package:material_ui/material_ui.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_smooth_background.dart';
import '../widgets/profile_wallpaper_card.dart';

/// Dedicated Personalization & Live/Static Wallpaper Studio launched from
/// Profile -> "Trải nghiệm của bạn" -> "Thay đổi hình nền".
/// Renders directly over `DreamSmoothBackground` so every change previews live.
class WallpaperStudioScreen extends StatelessWidget {
  const WallpaperStudioScreen({super.key, required this.controller});

  final DreamAppController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final p = context.dream;
        final isDesktop = MediaQuery.sizeOf(context).width >= 980;
        return Scaffold(
          backgroundColor: p.background,
          body: DreamSmoothBackground(
            child: SafeArea(
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 16, 4),
                    child: Row(
                      children: [
                        IconButton(
                          key: const Key('wallpaper_studio_back_btn'),
                          onPressed: () => Navigator.of(context).pop(),
                          icon: Icon(
                            Icons.arrow_back_ios_new_rounded,
                            color: p.ink,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Thay đổi hình nền',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                  color: p.ink,
                                ),
                              ),
                              Text(
                                'Xem trước trực tiếp • Lưu riêng theo tài khoản',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 12, color: p.muted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(
                        isDesktop ? 28 : 16,
                        10,
                        isDesktop ? 28 : 16,
                        36,
                      ),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: isDesktop ? 740 : double.infinity,
                          ),
                          child: ProfileWallpaperCard(controller: controller),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
