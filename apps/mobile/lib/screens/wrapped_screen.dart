import 'package:material_ui/material_ui.dart';
import '../models/dream_models.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_artwork.dart';

class DreamWrappedScreen extends StatefulWidget {
  const DreamWrappedScreen({super.key, required this.controller});

  final DreamAppController controller;

  @override
  State<DreamWrappedScreen> createState() => _DreamWrappedScreenState();
}

class _DreamWrappedScreenState extends State<DreamWrappedScreen> {
  int _selectedDays = 30;
  bool _loading = true;
  DreamListeningInsights? _insights;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final res = await widget.controller.fetchListeningInsights(days: _selectedDays);
    if (!mounted) return;
    setState(() {
      _insights = res;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    final insights = _insights;

    return Scaffold(
      backgroundColor: p.background,
      appBar: AppBar(
        backgroundColor: p.background,
        elevation: 0,
        title: Text(
          'Dream Wrapped',
          style: TextStyle(fontWeight: FontWeight.w800, color: p.ink),
        ),
        iconTheme: IconThemeData(color: p.ink),
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          key: const Key('wrapped_screen_list'),
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 32),
          children: [
            // Period switcher
            Wrap(
              spacing: 8,
              children: [
                for (final item in const [(7, '7 ngày'), (30, '30 ngày'), (0, 'Tất cả')])
                  ChoiceChip(
                    key: Key('wrapped_period_${item.$1}'),
                    label: Text(item.$2),
                    selected: _selectedDays == item.$1,
                    showCheckmark: false,
                    selectedColor: p.chipSelectedBg,
                    backgroundColor: p.surfaceSoft,
                    labelStyle: TextStyle(
                      color: _selectedDays == item.$1 ? p.chipSelectedFg : p.ink,
                      fontWeight: FontWeight.w700,
                      fontSize: 12.5,
                    ),
                    onSelected: (_) {
                      if (_selectedDays != item.$1) {
                        _selectedDays = item.$1;
                        _load();
                      }
                    },
                  ),
              ],
            ),
            const SizedBox(height: 16),

            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 64),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (insights == null)
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: p.border),
                ),
                child: Text(
                  'Không thể tải thống kê lúc này. Hãy kéo xuống để thử lại.',
                  style: TextStyle(color: p.muted),
                ),
              )
            else ...[
              // Hero Wrapped summary card
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  gradient: DreamColors.violetHeroGradient,
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        _selectedDays == 0
                            ? 'TỔNG KẾT TOÀN THỜI GIAN'
                            : 'TỔNG KẾT $_selectedDays NGÀY QUA',
                        style: const TextStyle(
                          color: DreamColors.violetDeep,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      '${insights.totalMinutes} phút',
                      key: const Key('wrapped_total_minutes'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 38,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -1,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${insights.totalPlays} lượt nghe • ${insights.uniqueTracksCount} bài hát khác nhau',
                      style: const TextStyle(color: Colors.white70, fontSize: 13.5),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: _WrappedMiniPill(
                            icon: Icons.music_note_rounded,
                            label: 'Thể loại gu nhất',
                            value: insights.topGenre,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _WrappedMiniPill(
                            icon: Icons.schedule_rounded,
                            label: 'Giờ hay nghe nhất',
                            value: insights.peakHourLabel,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Top Artists
              Text(
                'Nghệ sĩ nghe nhiều nhất',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.ink),
              ),
              const SizedBox(height: 10),
              if (insights.topArtists.isEmpty)
                Text(
                  'Hãy nghe thêm vài bài hát để hệ thống tổng hợp Top nghệ sĩ của bạn.',
                  style: TextStyle(color: p.muted, fontSize: 13),
                )
              else
                ...insights.topArtists.asMap().entries.map((entry) {
                  final rank = entry.key + 1;
                  final artist = entry.value;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: p.border),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 30,
                          height: 30,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: rank == 1 ? p.accent : p.surfaceSoft,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '#$rank',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              fontSize: 12,
                              color: rank == 1 ? p.accentInk : p.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text(
                            artist.artistName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14.5,
                              color: p.ink,
                            ),
                          ),
                        ),
                        Text(
                          '${artist.playCount} lượt',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: p.muted,
                          ),
                        ),
                      ],
                    ),
                  );
                }),
              const SizedBox(height: 18),

              // Top Tracks
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Top bài hát của bạn',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: p.ink),
                    ),
                  ),
                  if (insights.topTracks.isNotEmpty)
                    TextButton.icon(
                      onPressed: () {
                        widget.controller.playTrack(
                          insights.topTracks.first,
                          newQueue: insights.topTracks,
                        );
                      },
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('Phát Top Mix'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (insights.topTracks.isEmpty)
                Text(
                  'Chưa có dữ liệu bài hát trong khoảng thời gian này.',
                  style: TextStyle(color: p.muted, fontSize: 13),
                )
              else
                ...insights.topTracks.asMap().entries.map((entry) {
                  final rank = entry.key + 1;
                  final track = entry.value;
                  return ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Stack(
                      alignment: Alignment.topLeft,
                      children: [
                        DreamArtwork(
                          seed: track.id,
                          imageUrl: track.coverUrl,
                          width: 48,
                          height: 48,
                          borderRadius: 12,
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: DreamColors.lime,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '#$rank',
                            style: const TextStyle(
                              color: DreamColors.ink,
                              fontSize: 10,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                        ),
                      ],
                    ),
                    title: Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w700, color: p.ink),
                    ),
                    subtitle: Text(
                      track.artistName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: p.muted),
                    ),
                    trailing: Icon(Icons.play_circle_filled_rounded, color: p.ink, size: 30),
                    onTap: () => widget.controller.playTrack(
                      track,
                      newQueue: insights.topTracks,
                    ),
                  );
                }),
            ],
          ],
        ),
      ),
    );
  }
}

class _WrappedMiniPill extends StatelessWidget {
  const _WrappedMiniPill({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 14, color: DreamColors.lime),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white60, fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w800,
              fontSize: 13.5,
            ),
          ),
        ],
      ),
    );
  }
}
