import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../models/dream_models.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';

/// Auto-scrolling synchronized karaoke lyrics list with tap-to-seek,
/// ±0.5s sync offset calibration, LRCLIB auto-refetch, and full CRUD.
class SyncedLyricsView extends StatefulWidget {
  const SyncedLyricsView({
    super.key,
    required this.controller,
    this.compact = false,
    this.onEditLyrics,
    this.onDeleteLyrics,
  });

  final DreamAppController controller;
  final bool compact;
  final VoidCallback? onEditLyrics;
  final VoidCallback? onDeleteLyrics;

  static int activeIndexFor(List<DreamLyricLine> lines, int effectivePosMs) {
    if (lines.isEmpty) return -1;
    for (var i = lines.length - 1; i >= 0; i--) {
      if (effectivePosMs >= lines[i].timeMs) return i;
    }
    return 0;
  }

  @override
  State<SyncedLyricsView> createState() => _SyncedLyricsViewState();
}

class _SyncedLyricsViewState extends State<SyncedLyricsView> {
  final ScrollController _scrollCtrl = ScrollController();
  final Map<int, GlobalKey> _lineKeys = {};
  int _lastScrolledIdx = -1;
  String? _lastTrackId;
  DateTime _manualScrollUntil = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  GlobalKey _keyForIndex(int idx) => _lineKeys.putIfAbsent(idx, GlobalKey.new);

  void _maybeAutoScroll(int activeIdx, int totalLines, String? trackId) {
    if (trackId != _lastTrackId) {
      _lastTrackId = trackId;
      _lastScrolledIdx = -1;
      _lineKeys.clear();
    }
    if (activeIdx < 0 || activeIdx == _lastScrolledIdx) return;
    if (DateTime.now().isBefore(_manualScrollUntil)) return;
    _lastScrolledIdx = activeIdx;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtrl.hasClients) return;
      final ctx = _lineKeys[activeIdx]?.currentContext;
      if (ctx != null) {
        Scrollable.ensureVisible(
          ctx,
          alignment: widget.compact ? 0.28 : 0.34,
          duration: const Duration(milliseconds: 340),
          curve: Curves.easeOutCubic,
        );
        return;
      }
      final maxExtent = _scrollCtrl.position.maxScrollExtent;
      if (maxExtent <= 0 || totalLines <= 1) return;
      final ratio = (activeIdx / (totalLines - 1)).clamp(0.0, 1.0);
      _scrollCtrl.animateTo(
        (maxExtent * ratio).clamp(0.0, maxExtent),
        duration: const Duration(milliseconds: 340),
        curve: Curves.easeOutCubic,
      );
    });
  }

  String _sourceLabel(String source) => switch (source) {
        'lrclib_synced' => 'Đồng bộ LRCLIB',
        'lrclib_plain' => 'Lời LRCLIB',
        'custom' => 'Lời cá nhân',
        'cached' => 'Đồng bộ',
        _ => '',
      };

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final lines = c.currentLyrics;
    final track = c.currentTrack;

    if (c.isLyricsLoading && lines.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: DreamColors.orchid,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Đang tìm lời bài hát đồng bộ...',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.78),
                fontSize: widget.compact ? 12 : 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    if (lines.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.music_note_rounded,
                color: Colors.white30,
                size: widget.compact ? 28 : 40,
              ),
              const SizedBox(height: 8),
              Text(
                'Bài hát này chưa có lời đồng bộ.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: widget.compact ? 12 : 14.5,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  if (c.isConnected)
                    OutlinedButton.icon(
                      key: Key(widget.compact ? 'compact_refetch_lyrics_btn' : 'lyric_refetch_btn'),
                      onPressed: c.refetchCurrentTrackLyrics,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: const BorderSide(color: Colors.white30),
                        padding: EdgeInsets.symmetric(
                          horizontal: widget.compact ? 10 : 14,
                          vertical: widget.compact ? 4 : 8,
                        ),
                        shape: const StadiumBorder(),
                      ),
                      icon: const Icon(Icons.auto_awesome_rounded, size: 15),
                      label: Text(
                        'Tự tìm lời',
                        style: TextStyle(
                          fontSize: widget.compact ? 11.5 : 12.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  if (widget.onEditLyrics != null)
                    FilledButton.icon(
                      onPressed: widget.onEditLyrics,
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: DreamColors.violetDeep,
                        padding: EdgeInsets.symmetric(
                          horizontal: widget.compact ? 10 : 14,
                          vertical: widget.compact ? 4 : 8,
                        ),
                        shape: const StadiumBorder(),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: Text(
                        widget.compact ? 'Thêm lời' : 'Thêm / Nạp .lrc',
                        style: TextStyle(
                          fontSize: widget.compact ? 11.5 : 12.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      );
    }

    final badge = _sourceLabel(c.currentLyricsSource);
    final offsetSec = (c.lyricOffsetMs / 1000).toStringAsFixed(1);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!widget.compact) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (badge.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: Colors.white24),
                  ),
                  child: Text(
                    badge,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              // Sync Offset calibration (-0.5s / 0.0s / +0.5s)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: Colors.white24),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    InkWell(
                      key: const Key('lyric_offset_minus_btn'),
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => c.adjustLyricOffset(-500),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        child: Text(
                          '-0.5s',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    InkWell(
                      key: const Key('lyric_offset_reset_btn'),
                      borderRadius: BorderRadius.circular(999),
                      onTap: c.resetLyricOffset,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                        child: Text(
                          c.lyricOffsetMs == 0 ? 'Khớp nhịp' : '${c.lyricOffsetMs > 0 ? "+" : ""}${offsetSec}s',
                          style: TextStyle(
                            color: c.lyricOffsetMs == 0 ? Colors.white60 : DreamColors.orchid,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                    InkWell(
                      key: const Key('lyric_offset_plus_btn'),
                      borderRadius: BorderRadius.circular(999),
                      onTap: () => c.adjustLyricOffset(500),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        child: Text(
                          '+0.5s',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (c.isConnected)
                InkWell(
                  key: const Key('lyric_refetch_btn'),
                  borderRadius: BorderRadius.circular(999),
                  onTap: c.refetchCurrentTrackLyrics,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.refresh_rounded, size: 13, color: Colors.white70),
                        SizedBox(width: 4),
                        Text(
                          'Tìm lại',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              if (widget.onDeleteLyrics != null)
                InkWell(
                  key: const Key('delete_lyrics_btn'),
                  borderRadius: BorderRadius.circular(999),
                  onTap: widget.onDeleteLyrics,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.redAccent.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.delete_outline_rounded, size: 13, color: Colors.redAccent),
                        SizedBox(width: 3),
                        Text(
                          'Xóa lời',
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        Expanded(
          child: NotificationListener<UserScrollNotification>(
            onNotification: (_) {
              _manualScrollUntil = DateTime.now().add(const Duration(seconds: 3));
              return false;
            },
            child: ValueListenableBuilder<int>(
              valueListenable: c.positionMsNotifier,
              builder: (context, posMs, _) {
                final effectivePos = posMs + c.lyricOffsetMs;
                final activeIdx = SyncedLyricsView.activeIndexFor(lines, effectivePos);
                _maybeAutoScroll(activeIdx, lines.length, track?.id);

                return ListView.separated(
                  controller: _scrollCtrl,
                  padding: EdgeInsets.only(bottom: widget.compact ? 24 : 80),
                  itemCount: lines.length,
                  separatorBuilder: (_, _) => SizedBox(height: widget.compact ? 8 : 14),
                  itemBuilder: (_, idx) {
                    final line = lines[idx];
                    final isActive = idx == activeIdx;
                    final isPast = idx < activeIdx;
                    return InkWell(
                      key: Key('${widget.compact ? "compact_" : ""}lyric_line_$idx'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => c.seekTo((line.timeMs - c.lyricOffsetMs).clamp(0, 36000000)),
                      child: Container(
                        key: _keyForIndex(idx),
                        padding: EdgeInsets.symmetric(
                          horizontal: widget.compact ? 4 : 6,
                          vertical: widget.compact ? 2 : 4,
                        ),
                        child: AnimatedDefaultTextStyle(
                          duration: const Duration(milliseconds: 220),
                          curve: Curves.easeOut,
                          style: TextStyle(
                            fontFamily: 'Lexend',
                            fontSize: widget.compact
                                ? (isActive ? 14 : 12)
                                : (isActive ? 22 : 16),
                            height: 1.38,
                            fontWeight: isActive ? FontWeight.w800 : FontWeight.w500,
                            color: isActive
                                ? Colors.white
                                : Colors.white.withValues(alpha: isPast ? 0.38 : 0.64),
                          ),
                          child: Text(line.line),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// Safe StatefulWidget dialog supporting manual LRC editing AND importing `.lrc` / `.txt` files.
class EditLyricsDialog extends StatefulWidget {
  const EditLyricsDialog({
    super.key,
    required this.initialText,
  });

  final String initialText;

  @override
  State<EditLyricsDialog> createState() => _EditLyricsDialogState();
}

class _EditLyricsDialogState extends State<EditLyricsDialog> {
  late final TextEditingController _textCtrl;
  String? _importedFilename;

  @override
  void initState() {
    super.initState();
    _textCtrl = TextEditingController(text: widget.initialText);
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _importLrcFile() async {
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['lrc', 'txt'],
      withData: true,
    );
    if (res == null || res.files.isEmpty) return;
    final picked = res.files.first;
    final bytes = picked.bytes;
    if (bytes == null || bytes.isEmpty) return;
    final decoded = utf8.decode(bytes, allowMalformed: true).trim();
    if (decoded.isNotEmpty && mounted) {
      setState(() {
        _textCtrl.text = decoded;
        _importedFilename = picked.name;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Lời bài hát (.lrc)'),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  OutlinedButton.icon(
                    key: const Key('import_lrc_file_btn'),
                    onPressed: _importLrcFile,
                    icon: const Icon(Icons.file_open_outlined, size: 17),
                    label: Text(_importedFilename ?? 'Nạp file .lrc / .txt'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('edit_lyrics_dialog_input'),
                controller: _textCtrl,
                maxLines: 9,
                decoration: const InputDecoration(
                  hintText: 'Dán lời .lrc ([00:12.40] Dòng 1) hoặc từng dòng thường...',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          key: const Key('save_lyrics_dialog_btn'),
          onPressed: () => Navigator.of(context).pop(_textCtrl.text.trim()),
          child: const Text('Lưu lời'),
        ),
      ],
    );
  }
}
