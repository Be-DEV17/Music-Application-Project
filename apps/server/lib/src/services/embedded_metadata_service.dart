import 'dart:io';
import 'dart:typed_data';
import 'package:audio_metadata_reader/audio_metadata_reader.dart';
import '../storage/audio_file_storage.dart';

class EmbeddedAudioMetadata {
  const EmbeddedAudioMetadata({
    this.title,
    this.artist,
    this.album,
    this.durationMs,
    this.lyricsText,
    this.coverBytes,
    this.coverExtension,
    this.coverMimeType,
  });

  final String? title;
  final String? artist;
  final String? album;
  final int? durationMs;
  final String? lyricsText;
  final Uint8List? coverBytes;
  final String? coverExtension;
  final String? coverMimeType;
}

/// Safely reads embedded ID3v2 / Vorbis / MP4 tags, cover art (APIC), and lyrics
/// from an uploaded audio file without failing on untagged or minimal files.
class EmbeddedMetadataService {
  const EmbeddedMetadataService();

  EmbeddedAudioMetadata? extractFromFile(File file) {
    if (!file.existsSync()) return null;
    try {
      final meta = readMetadata(file, getImage: true);
      final title = meta.title?.trim();
      final artist = meta.artist?.trim();
      final album = meta.album?.trim();
      final durationMs = meta.duration?.inMilliseconds;
      final lyricsText = meta.lyrics?.trim();

      Uint8List? coverBytes;
      String? coverExt;
      String? coverMime;
      if (meta.pictures.isNotEmpty) {
        final pic = meta.pictures.first;
        if (pic.bytes.isNotEmpty &&
            pic.bytes.length <= LocalAudioFileStorage.maxCoverBytes) {
          final detected = LocalAudioFileStorage.detectCoverFormat(
            filename: 'embedded',
            headerMimeType: pic.mimetype,
          );
          if (detected != null) {
            coverBytes = pic.bytes;
            coverExt = detected.extension;
            coverMime = detected.mimeType;
          }
        }
      }

      if ((title == null || title.isEmpty) &&
          (artist == null || artist.isEmpty) &&
          (album == null || album.isEmpty) &&
          (durationMs == null || durationMs <= 0) &&
          (lyricsText == null || lyricsText.isEmpty) &&
          coverBytes == null) {
        return null;
      }

      return EmbeddedAudioMetadata(
        title: (title != null && title.isNotEmpty) ? title : null,
        artist: (artist != null && artist.isNotEmpty) ? artist : null,
        album: (album != null && album.isNotEmpty) ? album : null,
        durationMs: (durationMs != null && durationMs > 0) ? durationMs : null,
        lyricsText: (lyricsText != null && lyricsText.isNotEmpty) ? lyricsText : null,
        coverBytes: coverBytes,
        coverExtension: coverExt,
        coverMimeType: coverMime,
      );
    } catch (_) {
      return null;
    }
  }
}
