import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../models/dream_models.dart';
import '../state/dream_app_controller.dart';
import '../theme/dream_theme.dart';
import '../widgets/dream_artwork.dart';
import '../widgets/dream_qr_matrix.dart';
import '../widgets/dream_smooth_background.dart';
import '../widgets/mini_player_bar.dart';
import '../widgets/profile_visibility_tracks_card.dart';
import 'upload_track_screen.dart';

class ListenTogetherScreen extends StatefulWidget {
  const ListenTogetherScreen({super.key, required this.controller});

  final DreamAppController controller;

  @override
  State<ListenTogetherScreen> createState() => _ListenTogetherScreenState();
}

class _ListenTogetherScreenState extends State<ListenTogetherScreen> {
  final _joinCodeCtrl = TextEditingController();
  final _chatCtrl = TextEditingController();
  int _roomSubTab = 0; // 0: Queue & Chat, 1: Members, 2: My Profile Tracks

  DreamAppController get controller => widget.controller;

  @override
  void initState() {
    super.initState();
    Future.microtask(controller.refreshRooms);
  }

  @override
  void dispose() {
    _joinCodeCtrl.dispose();
    _chatCtrl.dispose();
    super.dispose();
  }

  Future<void> _showCreateRoomDialog() async {
    final roomName = await showDialog<String>(
      context: context,
      builder: (_) => const _CreateRoomDialog(),
    );
    if (roomName == null) return;
    try {
      await controller.createAndJoinRoom(
        roomName.isEmpty ? 'Phòng nghe Dream' : roomName,
      );
      if (mounted) setState(() => _roomSubTab = 0);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  Future<void> _joinByCode() async {
    final code = _joinCodeCtrl.text.trim();
    if (code.isEmpty) return;
    try {
      await controller.joinRoom(code: code);
      _joinCodeCtrl.clear();
      if (mounted) setState(() => _roomSubTab = 0);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  Future<void> _joinById(String roomId) async {
    try {
      await controller.joinRoom(roomId: roomId);
      if (mounted) setState(() => _roomSubTab = 0);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  Future<void> _openMemberProfileSheet(DreamRoomMember member) async {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: FutureBuilder<DreamPublicProfile>(
          future: controller.fetchMemberProfile(member.userId),
          builder: (context, snapshot) {
            if (snapshot.connectionState == ConnectionState.waiting) {
              return const SizedBox(
                height: 240,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snapshot.hasError || !snapshot.hasData) {
              return SizedBox(
                height: 200,
                child: Center(
                  child: Text('Không tải được hồ sơ (${snapshot.error}).'),
                ),
              );
            }
            final profile = snapshot.data!;
            return Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      DreamArtwork(
                        seed: profile.userId,
                        imageUrl: profile.avatarUrl,
                        width: 52,
                        height: 52,
                        borderRadius: 26,
                        icon: Icons.person_rounded,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              profile.displayName,
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: DreamColors.ink,
                              ),
                            ),
                            Text(
                              '@${profile.handle} • ${profile.publicTrackCount} bài Public',
                              style: const TextStyle(fontSize: 12.5, color: DreamColors.muted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Text(
                    profile.isSelf
                        ? 'Bài nhạc trong Profile của bạn'
                        : 'Bài nhạc Public của ${profile.displayName}',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: DreamColors.ink,
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (profile.tracks.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Text(
                        'Chưa có bài nhạc công khai nào trong hồ sơ này.',
                        style: TextStyle(color: DreamColors.muted),
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 320),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: profile.tracks.length,
                        itemBuilder: (_, index) {
                          final track = profile.tracks[index];
                          final isPub = track.visibility == 'public';
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            leading: DreamArtwork(
                              seed: track.id,
                              imageUrl: track.coverUrl,
                              width: 44,
                              height: 44,
                              borderRadius: 10,
                            ),
                            title: Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w700),
                            ),
                            subtitle: Text(
                              '${track.artistName} • ${isPub ? "Public" : "Private"}',
                              style: const TextStyle(fontSize: 12, color: DreamColors.muted),
                            ),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (profile.isSelf)
                                  IconButton(
                                    tooltip: isPub ? 'Chuyển Private' : 'Chuyển Public',
                                    icon: Icon(
                                      isPub ? Icons.public_rounded : Icons.lock_outline_rounded,
                                      size: 20,
                                      color: DreamColors.ink,
                                    ),
                                    onPressed: () async {
                                      await controller.toggleTrackVisibility(track);
                                      if (ctx.mounted) Navigator.of(ctx).pop();
                                    },
                                  ),
                                if (isPub)
                                  FilledButton(
                                    onPressed: () async {
                                      await controller.playTrackInActiveRoom(track);
                                      if (ctx.mounted) Navigator.of(ctx).pop();
                                    },
                                    style: FilledButton.styleFrom(
                                      backgroundColor: DreamColors.violet,
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 12),
                                    ),
                                    child: const Text('Phát', style: TextStyle(fontWeight: FontWeight.w800)),
                                  ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _sendChat() async {
    final text = _chatCtrl.text.trim();
    if (text.isEmpty) return;
    _chatCtrl.clear();
    await controller.sendActiveRoomMessage(text);
  }

  Future<void> _copyToClipboard(String text, String toast) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 148),
        duration: const Duration(seconds: 2),
        content: Text(toast),
      ),
    );
  }

  Future<void> _showRoomSettingsDialog(DreamListeningRoom room) async {
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (_) => _RoomSettingsDialog(
        room: room,
        currentUserId: controller.user?.id ?? '',
      ),
    );
    if (result == null) return;
    try {
      if (result['action'] == 'delete') {
        await controller.deleteActiveRoom();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Đã đóng và xóa phòng nghe chung.')),
        );
        return;
      }
      await controller.updateActiveRoom(
        name: result['name'] as String?,
        allowMemberControl: result['allowMemberControl'] as bool?,
        newHostUserId: result['newHostUserId'] as String?,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Đã cập nhật cài đặt phòng ✓')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Không thể cập nhật phòng: $e')),
      );
    }
  }

  Future<void> _showShareRoomSheet(DreamListeningRoom room) async {
    final inviteMessage =
        'Tham gia phòng nghe "${room.name}" trên Dream Music với mã: ${room.code}';
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          key: const Key('share_room_sheet'),
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Chia sẻ mã phòng nghe',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: DreamColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Gửi mã bên dưới để bạn bè nhập vào mục "Tham gia" và nghe chung.',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12.5, color: DreamColors.muted),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: DreamColors.border),
                ),
                child: DreamQrMatrix(
                  payload: 'DREAMROOM:${room.code}',
                  size: 140,
                ),
              ),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: DreamColors.surfaceSoft,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    Text(
                      room.code,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 2.5,
                        color: DreamColors.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      inviteMessage,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 12, color: DreamColors.muted),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('copy_only_code_btn'),
                      onPressed: () {
                        _copyToClipboard(room.code, 'Đã sao chép mã: ${room.code}');
                        Navigator.of(ctx).pop();
                      },
                      icon: const Icon(Icons.copy_rounded, size: 17),
                      label: const Text('Sao chép mã'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton.icon(
                      key: const Key('copy_room_invite_btn'),
                      onPressed: () {
                        _copyToClipboard(
                          inviteMessage,
                          'Đã sao chép lời mời vào phòng ${room.code}!',
                        );
                        Navigator.of(ctx).pop();
                      },
                      style: FilledButton.styleFrom(
                        backgroundColor: DreamColors.violet,
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.share_rounded, size: 17),
                      label: const Text(
                        'Sao chép lời mời',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = context.dream;
    return Scaffold(
      backgroundColor: p.background,
      body: DreamSmoothBackground(
        child: AnimatedBuilder(
          animation: controller,
          builder: (context, _) {
            final room = controller.activeRoom;
            return Stack(
              children: [
                SafeArea(
                  bottom: false,
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(10, 6, 14, 0),
                        child: Row(
                          children: [
                            IconButton(
                              key: const Key('listen_together_back_btn'),
                              tooltip: 'Quay lại Cá nhân',
                              onPressed: () => Navigator.of(context).maybePop(),
                              icon: Icon(Icons.arrow_back_rounded, color: p.ink),
                            ),
                            Text(
                              'Cá nhân • Nghe chung',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: p.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: RefreshIndicator(
                          onRefresh: () async {
                            if (controller.activeRoom != null) {
                              await controller.syncActiveRoom();
                            } else {
                              await controller.refreshRooms();
                            }
                          },
                          child: SingleChildScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: const EdgeInsets.fromLTRB(18, 6, 18, 120),
                            child: room == null
                                ? _buildLobby(context)
                                : _buildActiveRoom(context, room),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: SafeArea(
                    top: false,
                    child: MiniPlayerBar(controller: controller),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildLobby(BuildContext context) {
    final p = context.dream;
    final rooms = controller.availableRooms;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Nghe cùng nhau',
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.9,
                      color: p.ink,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Tạo nhóm nghe nhạc & bật Public nhạc từ Profile của bạn.',
                    style: TextStyle(fontSize: 13, color: p.muted),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Làm mới danh sách phòng',
              onPressed: controller.refreshRooms,
              icon: Icon(Icons.refresh_rounded, color: p.ink),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF2E1065), Color(0xFF5B21B6)],
            ),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Phòng nghe nhóm',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Mỗi tài khoản giữ kho nhạc riêng. Chuyển bài sang Public trong Profile để nghe chung.',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.72),
                  fontSize: 12.5,
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      key: const Key('create_room_btn'),
                      onPressed: controller.isRoomBusy ? null : _showCreateRoomDialog,
                      icon: const Icon(Icons.groups_rounded, size: 18),
                      label: const Text(
                        'Tạo phòng mới',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: DreamColors.violetDeep,
                        shape: const StadiumBorder(),
                        elevation: 0,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const Key('join_room_code_input'),
                      controller: _joinCodeCtrl,
                      style: const TextStyle(color: Colors.white, fontSize: 13.5),
                      decoration: InputDecoration(
                        hintText: 'Nhập mã phòng (VD: DRM101)',
                        hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.5)),
                        filled: true,
                        fillColor: Colors.white.withValues(alpha: 0.12),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    key: const Key('join_room_code_btn'),
                    onPressed: controller.isRoomBusy ? null : _joinByCode,
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: DreamColors.ink,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('Tham gia', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Phòng đang hoạt động',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.ink),
        ),
        const SizedBox(height: 10),
        if (rooms.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: p.surfaceSoft,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              'Chưa có phòng nghe nào đang mở. Hãy tạo phòng mới ở trên!',
              style: TextStyle(color: p.muted, fontSize: 13),
            ),
          )
        else
          ...rooms.map(
            (r) => Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                key: Key('room_card_${r.id}'),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: p.surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: p.border),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: DreamColors.pastelLavender,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: const Icon(Icons.spatial_audio_rounded, color: DreamColors.ink),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            r.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15,
                              color: p.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Mã: ${r.code} • Host: ${r.hostDisplayName} • ${r.memberCount} thành viên',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: p.muted),
                          ),
                          if (r.currentTrack != null)
                            Text(
                              'Đang phát: ${r.currentTrack!.title}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: p.ink,
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      key: Key('join_room_btn_${r.id}'),
                      onPressed: () => _joinById(r.id),
                      style: FilledButton.styleFrom(
                        backgroundColor: DreamColors.violet,
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Vào', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 18),
        ProfileVisibilityTracksCard(
          controller: controller,
          keyPrefix: 'group_lobby',
          title: 'Public / Private nhạc trong Profile của tôi',
          onUploadTap: () {
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => UploadTrackScreen(controller: controller),
              ),
            );
          },
        ),
      ],
    );
  }

  List<Widget> _buildRoomPublicPoolSection(BuildContext context, DreamListeningRoom room) {
    final p = context.dream;
    final poolSource = room.availableTracks.isNotEmpty
        ? room.availableTracks
        : controller.myUploadedTracks.where((t) => t.visibility == 'public').toList();
    final queuedIds = room.queue.map((t) => t.id).toSet();
    final notQueuedYet = poolSource.where((t) => !queuedIds.contains(t.id)).toList();

    return [
      const SizedBox(height: 12),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              'Nhạc Public từ thành viên (${poolSource.length})',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: p.ink,
              ),
            ),
          ),
          if (notQueuedYet.isNotEmpty)
            TextButton(
              key: const Key('enqueue_all_public_btn'),
              onPressed: () async {
                for (final t in notQueuedYet) {
                  await controller.enqueueTrackInActiveRoom(t);
                }
              },
              child: const Text('+ Thêm hết vào hàng chờ'),
            ),
        ],
      ),
      if (poolSource.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Text(
            'Chưa có thành viên nào bật Public bài hát. Vào tab "Profile của tôi" để bật Public.',
            style: TextStyle(fontSize: 12, color: p.muted),
          ),
        )
      else
        ...poolSource.map((pTrack) {
          final inQueue = queuedIds.contains(pTrack.id);
          return ListTile(
            key: Key('room_public_pool_${pTrack.id}'),
            contentPadding: EdgeInsets.zero,
            leading: DreamArtwork(
              seed: pTrack.id,
              imageUrl: pTrack.coverUrl,
              width: 42,
              height: 42,
              borderRadius: 10,
            ),
            title: Text(
              pTrack.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: p.ink),
            ),
            subtitle: Text(
              '${pTrack.artistName} • ${inQueue ? "Đã có trong hàng chờ" : "Public"}',
              style: TextStyle(
                fontSize: 11.5,
                color: inQueue ? p.accent : p.muted,
              ),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!inQueue)
                  IconButton(
                    key: Key('pool_enqueue_${pTrack.id}'),
                    tooltip: 'Thêm vào hàng chờ nhóm',
                    icon: Icon(Icons.playlist_add_rounded, color: p.ink),
                    onPressed: () => controller.enqueueTrackInActiveRoom(pTrack),
                  ),
                IconButton(
                  key: Key('pool_play_${pTrack.id}'),
                  tooltip: 'Phát ngay trong nhóm',
                  icon: Icon(Icons.play_circle_filled_rounded, color: p.ink),
                  onPressed: () => controller.playTrackInActiveRoom(pTrack),
                ),
              ],
            ),
          );
        }),
    ];
  }

  Widget _buildActiveRoom(BuildContext context, DreamListeningRoom room) {
    final p = context.dream;
    final track = room.currentTrack;
    const subTabs = [
      (0, 'Hàng chờ & Chat'),
      (1, 'Thành viên'),
      (2, 'Profile của tôi'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    room.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: p.ink,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: p.accent,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Mã: ${room.code}',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: p.accentInk,
                          ),
                        ),
                      ),
                      Container(
                        key: const Key('room_ws_status_badge'),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: controller.isRoomSocketConnected
                              ? Colors.green.withValues(alpha: 0.18)
                              : p.surfaceSoft,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          controller.isRoomSocketConnected ? '● Live WS' : 'HTTP Sync',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: controller.isRoomSocketConnected ? Colors.green : p.muted,
                          ),
                        ),
                      ),
                      if (room.allowMemberControl)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: p.accentSoft,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            'Cộng tác',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: p.accent,
                            ),
                          ),
                        ),
                      Text(
                        '${room.members.length} thành viên • Host: ${room.hostDisplayName}',
                        style: TextStyle(fontSize: 12, color: p.muted),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (controller.user?.id == room.hostUserId)
              IconButton(
                key: const Key('room_settings_btn'),
                tooltip: 'Cài đặt / Xóa phòng (Chủ phòng)',
                onPressed: controller.isRoomBusy
                    ? null
                    : () => _showRoomSettingsDialog(room),
                icon: Icon(Icons.settings_rounded, color: p.ink),
              ),
            IconButton(
              key: const Key('sync_room_btn'),
              tooltip: 'Đồng bộ phát nhạc theo phòng',
              onPressed: () => controller.syncActiveRoom(forceSync: true),
              icon: Icon(Icons.sync_rounded, color: p.ink),
            ),
            TextButton(
              key: const Key('leave_room_btn'),
              onPressed: controller.leaveActiveRoom,
              child: const Text(
                'Rời phòng',
                style: TextStyle(color: Colors.redAccent, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          key: const Key('room_invite_code_card'),
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: DreamColors.pastelLime,
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'MÃ PHÒNG MỜI BẠN BÈ',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.5,
                        color: DreamColors.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    SelectableText(
                      room.code,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 1.8,
                        color: DreamColors.ink,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: const Key('copy_room_code_btn'),
                tooltip: 'Sao chép mã phòng',
                onPressed: () =>
                    _copyToClipboard(room.code, 'Đã sao chép mã phòng ${room.code}'),
                icon: const Icon(Icons.copy_rounded, size: 20, color: DreamColors.ink),
              ),
              FilledButton.icon(
                key: const Key('share_room_code_btn'),
                onPressed: () => _showShareRoomSheet(room),
                style: FilledButton.styleFrom(
                  backgroundColor: DreamColors.ink,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                icon: const Icon(Icons.share_rounded, size: 16),
                label: const Text('Chia sẻ', style: TextStyle(fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: DreamColors.darkCard,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  DreamArtwork(
                    seed: track?.id ?? room.id,
                    imageUrl: track?.coverUrl ?? '',
                    width: 60,
                    height: 60,
                    borderRadius: 14,
                    icon: Icons.music_note_rounded,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track?.title ?? 'Chưa có bài nhạc nào đang phát',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          track != null
                              ? '${track.artistName} • ${room.isPlaying ? "Đang phát cùng nhóm" : "Đang tạm dừng"}'
                              : 'Mở tab Profile của tôi để bật Public & phát nhạc',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                    IconButton(
                      key: const Key('room_play_pause_btn'),
                      onPressed: track == null ? null : controller.toggleActiveRoomPlayPause,
                      icon: Icon(
                        room.isPlaying
                            ? Icons.pause_circle_filled_rounded
                            : Icons.play_circle_fill_rounded,
                        color: track == null
                            ? Colors.white30
                            : DreamColors.violetLight,
                        size: 40,
                      ),
                    ),
                  IconButton(
                    key: const Key('room_next_btn'),
                    onPressed: room.queue.isEmpty ? null : controller.nextTrackInActiveRoom,
                    icon: const Icon(Icons.skip_next_rounded, color: Colors.white, size: 28),
                  ),
                ],
              ),
              if (track != null && !controller.isSyncingWithRoom) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerLeft,
                  child: ActionChip(
                    key: const Key('resync_room_chip'),
                    avatar: const Icon(Icons.sync_rounded, size: 15, color: DreamColors.violetDeep),
                    backgroundColor: Colors.white,
                    label: const Text(
                      'Bạn đang nghe nhạc khác • Bấm để đồng bộ lại với nhóm',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                        color: DreamColors.violetDeep,
                      ),
                    ),
                    onPressed: () => controller.syncActiveRoom(forceSync: true),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: subTabs.map((tab) {
              final selected = _roomSubTab == tab.$1;
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  key: Key('room_subtab_${tab.$1}'),
                  label: Text(tab.$2),
                  selected: selected,
                  showCheckmark: false,
                  selectedColor: p.chipSelectedBg,
                  backgroundColor: p.surfaceSoft,
                  labelStyle: TextStyle(
                    color: selected ? p.chipSelectedFg : p.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                  onSelected: (_) => setState(() => _roomSubTab = tab.$1),
                ),
              );
            }).toList(),
          ),
        ),
        const SizedBox(height: 14),
        if (_roomSubTab == 0) ...[
          Text(
            'Hàng chờ công khai của nhóm',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.ink),
          ),
          const SizedBox(height: 8),
          if (room.queue.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Hàng chờ trống. Vào tab "Profile của tôi" hoặc bấm vào thành viên để chọn bài Public.',
                style: TextStyle(fontSize: 12.5, color: p.muted),
              ),
            )
          else
            ...room.queue.map(
              (qTrack) => ListTile(
                key: Key('room_queue_track_${qTrack.id}'),
                contentPadding: EdgeInsets.zero,
                leading: DreamArtwork(
                  seed: qTrack.id,
                  imageUrl: qTrack.coverUrl,
                  width: 44,
                  height: 44,
                  borderRadius: 10,
                ),
                title: Text(
                  qTrack.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w700, color: p.ink),
                ),
                subtitle: Text(
                  '${qTrack.artistName} • Public',
                  style: TextStyle(fontSize: 12, color: p.muted),
                ),
                trailing: IconButton(
                  icon: Icon(Icons.play_arrow_rounded, color: p.ink),
                  onPressed: () => controller.playTrackInActiveRoom(qTrack),
                ),
              ),
            ),
          ..._buildRoomPublicPoolSection(context, room),
          const SizedBox(height: 16),
          Text(
            'Trò chuyện nhóm',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.ink),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.surfaceSoft,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (room.messages.isEmpty)
                  Text(
                    'Chưa có tin nhắn nào. Hãy gửi lời chào đến cả nhóm!',
                    style: TextStyle(fontSize: 12.5, color: p.muted),
                  )
                else
                  ...room.messages.map(
                    (msg) => Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text.rich(
                        TextSpan(
                          style: TextStyle(fontSize: 13, color: p.ink),
                          children: [
                            TextSpan(
                              text: '${msg.displayName}: ',
                              style: const TextStyle(fontWeight: FontWeight.w800),
                            ),
                            TextSpan(text: msg.message),
                          ],
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        key: const Key('room_chat_input'),
                        controller: _chatCtrl,
                        style: TextStyle(color: p.ink),
                        decoration: InputDecoration(
                          hintText: 'Nhắn tin trong nhóm...',
                          hintStyle: TextStyle(color: p.muted),
                          filled: true,
                          fillColor: p.surface,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      key: const Key('room_chat_send_btn'),
                      onPressed: _sendChat,
                      icon: Icon(Icons.send_rounded, color: p.ink),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ] else if (_roomSubTab == 1) ...[
          Text(
            'Thành viên trong nhóm',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: p.ink),
          ),
          const SizedBox(height: 8),
          ...room.members.map(
            (m) => ListTile(
              key: Key('room_member_${m.userId}'),
              contentPadding: EdgeInsets.zero,
              leading: DreamArtwork(
                seed: m.userId,
                imageUrl: m.avatarUrl,
                width: 44,
                height: 44,
                borderRadius: 22,
                icon: Icons.person_rounded,
              ),
              title: Text(
                '${m.displayName}${m.isHost ? " (Host)" : ""}',
                style: TextStyle(fontWeight: FontWeight.w700, color: p.ink),
              ),
              subtitle: Text(
                '@${m.handle} • ${m.publicTrackCount} bài Public',
                style: TextStyle(fontSize: 12, color: p.muted),
              ),
              trailing: Text(
                'Xem Profile →',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: p.ink),
              ),
              onTap: () => _openMemberProfileSheet(m),
            ),
          ),
        ] else ...[
          ProfileVisibilityTracksCard(
            controller: controller,
            keyPrefix: 'room_profile',
            title: 'Public / Private bài nhạc trong Profile',
            showRoomPlayAction: true,
            onUploadTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => UploadTrackScreen(controller: controller),
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}

class _CreateRoomDialog extends StatefulWidget {
  const _CreateRoomDialog();

  @override
  State<_CreateRoomDialog> createState() => _CreateRoomDialogState();
}

class _CreateRoomDialogState extends State<_CreateRoomDialog> {
  final _nameCtrl = TextEditingController();

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Tạo phòng nghe cùng nhau'),
      content: TextField(
        key: const Key('create_room_name_input'),
        controller: _nameCtrl,
        autofocus: true,
        decoration: const InputDecoration(hintText: 'Ví dụ: Chill cuối tuần'),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Hủy'),
        ),
        FilledButton(
          key: const Key('create_room_confirm_btn'),
          onPressed: () => Navigator.of(context).pop(_nameCtrl.text.trim()),
          child: const Text('Tạo phòng'),
        ),
      ],
    );
  }
}

class _RoomSettingsDialog extends StatefulWidget {
  const _RoomSettingsDialog({
    required this.room,
    required this.currentUserId,
  });

  final DreamListeningRoom room;
  final String currentUserId;

  @override
  State<_RoomSettingsDialog> createState() => _RoomSettingsDialogState();
}

class _RoomSettingsDialogState extends State<_RoomSettingsDialog> {
  late final TextEditingController _nameCtrl;
  late bool _allowMemberControl;
  String? _newHostUserId;
  bool _confirmingDelete = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.room.name);
    _allowMemberControl = widget.room.allowMemberControl;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final otherMembers = widget.room.members
        .where((m) => m.userId != widget.currentUserId)
        .toList();

    return AlertDialog(
      title: const Text('Cài đặt phòng (Chủ phòng)'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const Key('room_rename_input'),
              controller: _nameCtrl,
              decoration: const InputDecoration(
                labelText: 'Tên phòng nghe chung',
              ),
            ),
            const SizedBox(height: 12),
            SwitchListTile(
              key: const Key('room_allow_member_control_switch'),
              contentPadding: EdgeInsets.zero,
              title: const Text('Mọi người cùng điều khiển phát'),
              subtitle: const Text(
                'Cho phép thành viên bấm Play/Pause/Tua như Spotify Jam',
                style: TextStyle(fontSize: 12),
              ),
              value: _allowMemberControl,
              onChanged: (v) => setState(() => _allowMemberControl = v),
            ),
            if (otherMembers.isNotEmpty) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                initialValue: _newHostUserId,
                decoration: const InputDecoration(
                  labelText: 'Chuyển quyền Chủ phòng (tùy chọn)',
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Giữ nguyên chủ phòng hiện tại'),
                  ),
                  ...otherMembers.map(
                    (m) => DropdownMenuItem<String?>(
                      value: m.userId,
                      child: Text('${m.displayName} (@${m.handle})'),
                    ),
                  ),
                ],
                onChanged: (val) => setState(() => _newHostUserId = val),
              ),
            ],
            const SizedBox(height: 16),
            if (!_confirmingDelete)
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  key: const Key('room_delete_btn'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.redAccent,
                    side: const BorderSide(color: Colors.redAccent),
                  ),
                  onPressed: () => setState(() => _confirmingDelete = true),
                  icon: const Icon(Icons.delete_forever_rounded, size: 18),
                  label: const Text('Xóa / Đóng phòng vĩnh viễn'),
                ),
              )
            else
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.redAccent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Xác nhận đóng phòng? Toàn bộ thành viên sẽ bị ngắt kết nối.',
                      style: TextStyle(
                        color: Colors.redAccent,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton(
                          onPressed: () => setState(() => _confirmingDelete = false),
                          child: const Text('Không'),
                        ),
                        FilledButton(
                          key: const Key('room_confirm_delete_btn'),
                          style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
                          onPressed: () => Navigator.of(context).pop({'action': 'delete'}),
                          child: const Text('Xác nhận xóa'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Đóng'),
        ),
        FilledButton(
          key: const Key('room_settings_save_btn'),
          onPressed: () => Navigator.of(context).pop({
            'action': 'update',
            'name': _nameCtrl.text.trim(),
            'allowMemberControl': _allowMemberControl,
            'newHostUserId': _newHostUserId,
          }),
          child: const Text('Lưu thay đổi'),
        ),
      ],
    );
  }
}
