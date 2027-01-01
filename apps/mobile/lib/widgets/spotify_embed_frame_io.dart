import 'package:material_ui/material_ui.dart';

Widget buildSpotifyEmbedFrame({
  required String trackId,
  required String embedUrl,
  double height = 152,
}) {
  return Container(
    height: height,
    alignment: Alignment.center,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: const Color(0xFF141824),
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: Colors.white12),
    ),
    child: const Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.music_note_rounded, color: Color(0xFF1DB954), size: 32),
        SizedBox(height: 8),
        Text(
          'Nhấn "Mở trên Spotify" để nghe đầy đủ bài hát này.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
      ],
    ),
  );
}
