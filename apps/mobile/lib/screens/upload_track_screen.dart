import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';

class UploadTrackScreen extends StatefulWidget {
  const UploadTrackScreen({super.key, required this.controller});

  final DreamAppController controller;

  @override
  State<UploadTrackScreen> createState() => _UploadTrackScreenState();
}

class _UploadTrackScreenState extends State<UploadTrackScreen> {
  final _titleCtrl = TextEditingController();
  final _artistCtrl = TextEditingController();
  final _albumCtrl = TextEditingController(text: 'Tải lên cá nhân');
  final _lyricsCtrl = TextEditingController();

  List<int>? _pickedBytes;
  String? _pickedFilename;
  Uint8List? _coverBytes;
  String? _coverFilename;
  String _genreSlug = 'indie-viet';
  String _visibility = 'public';
  String? _error;

  @override
  void initState() {
    super.initState();
    _artistCtrl.text = widget.controller.user?.displayName ?? '';
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _artistCtrl.dispose();
    _albumCtrl.dispose();
    _lyricsCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAudioFile() async {
    setState(() => _error = null);
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['mp3', 'wav', 'm4a', 'aac', 'flac', 'ogg'],
      withData: true,
    );
    if (res == null || res.files.isEmpty) return;
    final picked = res.files.first;
    final bytes = picked.bytes;
    if (bytes == null || bytes.isEmpty) {
      setState(() => _error = 'Không đọc được dữ liệu file âm thanh.');
      return;
    }
    setState(() {
      _pickedBytes = bytes;
      _pickedFilename = picked.name;
      if (_titleCtrl.text.trim().isEmpty) {
        _titleCtrl.text = picked.name.replaceAll(RegExp(r'\.[^.]+$'), '');
      }
    });
  }

  Future<void> _pickCoverImage() async {
    setState(() => _error = null);
    final res = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
      withData: true,
    );
    if (res == null || res.files.isEmpty) return;
    final picked = res.files.first;
    final bytes = picked.bytes;
    if (bytes == null || bytes.isEmpty) return;
    if (bytes.length > 5 * 1024 * 1024) {
      setState(() => _error = 'Ảnh bìa không được vượt quá 5 MB.');
      return;
    }
    setState(() {
      _coverBytes = bytes;
      _coverFilename = picked.name;
    });
  }

  Future<void> _submitUpload() async {
    if (_pickedBytes == null || _pickedFilename == null) {
      setState(() => _error = 'Vui lòng chọn file nhạc (.mp3, .wav, .m4a, .flac, .ogg).');
      return;
    }
    setState(() => _error = null);
    try {
      final track = await widget.controller.uploadTrackFile(
        bytes: _pickedBytes!,
        filename: _pickedFilename!,
        title: _titleCtrl.text.trim().isEmpty ? _pickedFilename! : _titleCtrl.text.trim(),
        artistName: _artistCtrl.text.trim().isEmpty
            ? (widget.controller.user?.displayName ?? 'Nghệ sĩ')
            : _artistCtrl.text.trim(),
        albumTitle: _albumCtrl.text.trim().isEmpty ? 'Tải lên cá nhân' : _albumCtrl.text.trim(),
        genreSlug: _genreSlug,
        visibility: _visibility,
        coverBytes: _coverBytes,
        coverFilename: _coverFilename,
        lyricsText: _lyricsCtrl.text.trim().isEmpty ? null : _lyricsCtrl.text.trim(),
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Đã tải lên "${track.title}" thành công!')),
      );
      Navigator.of(context).pop(track);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  String _formatSize(int bytes) {
    final mb = bytes / (1024 * 1024);
    if (mb >= 1) return '${mb.toStringAsFixed(2)} MB';
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }

  @override
  Widget build(BuildContext context) {
    const maxLabel = '100 MB';
    final p = context.dream;

    return Scaffold(
      backgroundColor: p.background,
      appBar: AppBar(
        backgroundColor: p.background,
        elevation: 0,
        leading: BackButton(color: p.ink),
        title: Text(
          'Tải nhạc lên',
          style: TextStyle(color: p.ink, fontWeight: FontWeight.w800),
        ),
      ),
      body: AnimatedBuilder(
        animation: widget.controller,
        builder: (context, _) {
          return SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 36),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  key: const Key('pick_audio_file_btn'),
                  onTap: widget.controller.isUploading ? null : _pickAudioFile,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: DreamColors.violetHeroGradient,
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                    ),
                    child: Column(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.2),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.upload_file_rounded, color: Colors.white, size: 28),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _pickedFilename ?? 'Chọn file nhạc từ thiết bị',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _pickedBytes != null
                              ? 'Dung lượng: ${_formatSize(_pickedBytes!.length)}'
                              : 'Hỗ trợ MP3, WAV, M4A, AAC, FLAC, OGG • Tối đa $maxLabel',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: 12.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                // Optional Cover Art picker
                InkWell(
                  key: const Key('pick_cover_image_btn'),
                  borderRadius: BorderRadius.circular(16),
                  onTap: widget.controller.isUploading ? null : _pickCoverImage,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: p.surface,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: p.border),
                    ),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            width: 54,
                            height: 54,
                            color: p.surfaceSoft,
                            child: _coverBytes != null
                                ? Image.memory(_coverBytes!, fit: BoxFit.cover)
                                : Icon(Icons.image_outlined, color: p.muted),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _coverFilename ?? 'Chọn ảnh bìa bài hát (tùy chọn)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: p.ink,
                                  fontSize: 13.5,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'JPG, PNG, WEBP tối đa 5 MB • Hiển thị trên Speed Dial',
                                style: TextStyle(fontSize: 11.5, color: p.muted),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.add_photo_alternate_outlined, color: p.ink),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                TextField(
                  key: const Key('upload_title_input'),
                  controller: _titleCtrl,
                  style: TextStyle(color: p.ink),
                  decoration: InputDecoration(
                    labelText: 'Tên bài hát',
                    labelStyle: TextStyle(color: p.muted),
                    filled: true,
                    fillColor: p.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('upload_artist_input'),
                  controller: _artistCtrl,
                  style: TextStyle(color: p.ink),
                  decoration: InputDecoration(
                    labelText: 'Nghệ sĩ',
                    labelStyle: TextStyle(color: p.muted),
                    filled: true,
                    fillColor: p.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _albumCtrl,
                  style: TextStyle(color: p.ink),
                  decoration: InputDecoration(
                    labelText: 'Album',
                    labelStyle: TextStyle(color: p.muted),
                    filled: true,
                    fillColor: p.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  key: const Key('upload_lyrics_input'),
                  controller: _lyricsCtrl,
                  maxLines: 4,
                  style: TextStyle(color: p.ink, fontSize: 13),
                  decoration: InputDecoration(
                    labelText: 'Lời bài hát (tùy chọn • hỗ trợ .lrc [00:12] hoặc từng dòng)',
                    alignLabelWithHint: true,
                    labelStyle: TextStyle(color: p.muted, fontSize: 12.5),
                    filled: true,
                    fillColor: p.surface,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Thể loại',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: p.ink),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: const [
                    ('indie-viet', 'Indie Việt'),
                    ('rnb-soul', 'R&B / Soul'),
                    ('v-pop', 'V-Pop'),
                    ('chill-lofi', 'Chill / Lo-fi'),
                  ].map((g) {
                    return ChoiceChip(
                      label: Text(g.$2),
                      selected: _genreSlug == g.$1,
                      showCheckmark: false,
                      selectedColor: p.chipSelectedBg,
                      backgroundColor: p.surfaceSoft,
                      labelStyle: TextStyle(
                        color: _genreSlug == g.$1 ? p.chipSelectedFg : p.ink,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected: (_) => setState(() => _genreSlug = g.$1),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 18),
                Text(
                  'Quyền hiển thị (mặc định Công khai)',
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: p.ink),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _VisibilityCard(
                      key: const Key('visibility_public_btn'),
                      title: 'Công khai (Public)',
                      subtitle: 'Mọi user đều nghe được',
                      icon: Icons.public_rounded,
                      selected: _visibility == 'public',
                      onTap: () => setState(() => _visibility = 'public'),
                    ),
                    const SizedBox(width: 10),
                    _VisibilityCard(
                      key: const Key('visibility_private_btn'),
                      title: 'Riêng tư (Private)',
                      subtitle: 'Chỉ mình bạn nghe',
                      icon: Icons.lock_outline_rounded,
                      selected: _visibility == 'private',
                      onTap: () => setState(() => _visibility = 'private'),
                    ),
                  ],
                ),
                if (_error != null) ...[
                  const SizedBox(height: 14),
                  Text(_error!, style: const TextStyle(color: Colors.redAccent)),
                ],
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton(
                    key: const Key('submit_upload_track_btn'),
                    onPressed: widget.controller.isUploading ? null : _submitUpload,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: DreamColors.violet,
                      foregroundColor: Colors.white,
                      shape: const StadiumBorder(),
                      elevation: 0,
                    ),
                    child: widget.controller.isUploading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text(
                            'Tải lên & Lưu bài hát',
                            style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800),
                          ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _VisibilityCard extends StatelessWidget {
  const _VisibilityCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected ? p.heroCard : p.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? DreamColors.lime : p.border,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: selected ? DreamColors.lime : p.ink, size: 20),
              const SizedBox(height: 8),
              Text(
                title,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: selected ? Colors.white : p.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11,
                  color: selected ? Colors.white70 : p.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
