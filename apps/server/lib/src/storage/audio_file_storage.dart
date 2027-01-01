import 'dart:io';
import 'dart:typed_data';

class AudioFormatInfo {
  const AudioFormatInfo({
    required this.extension,
    required this.mimeType,
  });

  final String extension;
  final String mimeType;
}

class SavedAudioFile {
  const SavedAudioFile({
    required this.relativePath,
    required this.sizeBytes,
    required this.mimeType,
  });

  final String relativePath;
  final int sizeBytes;
  final String mimeType;
}

class AudioFileTooLargeException implements Exception {
  const AudioFileTooLargeException(this.maxBytes);
  final int maxBytes;
}

/// Abstraction for per-user physical audio file storage (Docker Volume / future S3).
abstract class AudioFileStorage {
  Future<SavedAudioFile> saveAudioBytes({
    required String userId,
    required String trackId,
    required String extension,
    required String mimeType,
    required List<int> bytes,
  });

  Future<SavedAudioFile> saveAudioStream({
    required String userId,
    required String trackId,
    required String extension,
    required String mimeType,
    required Stream<List<int>> stream,
    required int maxBytes,
  });

  Future<int?> getFileLength(String relativePath);

  Future<Uint8List> readRange(String relativePath, int start, int endInclusive);

  Stream<List<int>> openReadRange(String relativePath, int start, int endInclusive);

  Future<void> deleteFile(String relativePath);

  Future<SavedAudioFile> saveCoverBytes({
    required String userId,
    required String trackId,
    required String extension,
    required String mimeType,
    required List<int> bytes,
  });

  Future<({Uint8List bytes, String mimeType})?> readCoverFile(String trackId);

  Future<SavedAudioFile> saveWallpaperStream({
    required String userId,
    required String wallpaperId,
    required String extension,
    required String mimeType,
    required Stream<List<int>> stream,
    required int maxBytes,
  });

  Future<SavedAudioFile> saveMomoQrBytes({
    required String extension,
    required String mimeType,
    required List<int> bytes,
  });

  Future<({Uint8List bytes, String mimeType})?> readMomoQrFile();

  Future<void> deleteMomoQrFile();

  Future<SavedAudioFile> savePaymentProofBytes({
    required String orderId,
    required String extension,
    required String mimeType,
    required List<int> bytes,
  });

  Future<({Uint8List bytes, String mimeType})?> readPaymentProofFile(String orderId);

  Future<void> deletePaymentProofFile(String orderId);

  File? resolveLocalFile(String relativePath);
}

class LocalAudioFileStorage implements AudioFileStorage {
  LocalAudioFileStorage({required this.baseDir});

  final String baseDir;

  static const int maxFreeBytes = 50 * 1024 * 1024; // 50 MB
  static const int maxPlusBytes = 100 * 1024 * 1024; // 100 MB
  static const int maxCoverBytes = 5 * 1024 * 1024; // 5 MB
  static const int maxWallpaperImageBytes = 8 * 1024 * 1024; // 8 MB
  static const int maxWallpaperVideoBytes = 45 * 1024 * 1024; // 45 MB

  static const Map<String, ({String mimeType, String mediaType})>
      allowedWallpaperExtensions = {
    'jpg': (mimeType: 'image/jpeg', mediaType: 'image'),
    'jpeg': (mimeType: 'image/jpeg', mediaType: 'image'),
    'png': (mimeType: 'image/png', mediaType: 'image'),
    'webp': (mimeType: 'image/webp', mediaType: 'image'),
    'mp4': (mimeType: 'video/mp4', mediaType: 'video'),
    'webm': (mimeType: 'video/webm', mediaType: 'video'),
  };

  static ({String extension, String mimeType, String mediaType})?
      detectWallpaperFormat({
    required String filename,
    String? headerMimeType,
  }) {
    final lower = filename.trim().toLowerCase();
    final dot = lower.lastIndexOf('.');
    if (dot != -1 && dot < lower.length - 1) {
      final ext = lower.substring(dot + 1);
      final match = allowedWallpaperExtensions[ext];
      if (match != null) {
        return (
          extension: ext == 'jpeg' ? 'jpg' : ext,
          mimeType: match.mimeType,
          mediaType: match.mediaType,
        );
      }
    }
    final normalizedMime =
        (headerMimeType ?? '').toLowerCase().split(';').first.trim();
    for (final entry in allowedWallpaperExtensions.entries) {
      if (entry.value.mimeType == normalizedMime) {
        return (
          extension: entry.key == 'jpeg' ? 'jpg' : entry.key,
          mimeType: entry.value.mimeType,
          mediaType: entry.value.mediaType,
        );
      }
    }
    return null;
  }

  static const Map<String, String> allowedCoverExtensions = {
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
  };

  static AudioFormatInfo? detectCoverFormat({
    required String filename,
    String? headerMimeType,
  }) {
    final lower = filename.trim().toLowerCase();
    final dot = lower.lastIndexOf('.');
    if (dot != -1 && dot < lower.length - 1) {
      final ext = lower.substring(dot + 1);
      final mime = allowedCoverExtensions[ext];
      if (mime != null) {
        return AudioFormatInfo(extension: ext == 'jpeg' ? 'jpg' : ext, mimeType: mime);
      }
    }
    final normalizedMime = (headerMimeType ?? '').toLowerCase().split(';').first.trim();
    for (final entry in allowedCoverExtensions.entries) {
      if (entry.value == normalizedMime) {
        return AudioFormatInfo(extension: entry.key == 'jpeg' ? 'jpg' : entry.key, mimeType: entry.value);
      }
    }
    return null;
  }

  static const Map<String, String> allowedExtensions = {
    'mp3': 'audio/mpeg',
    'wav': 'audio/wav',
    'm4a': 'audio/mp4',
    'aac': 'audio/aac',
    'flac': 'audio/flac',
    'ogg': 'audio/ogg',
  };

  static AudioFormatInfo? detectFormat({
    required String filename,
    String? headerMimeType,
  }) {
    final lower = filename.trim().toLowerCase();
    final dot = lower.lastIndexOf('.');
    if (dot != -1 && dot < lower.length - 1) {
      final ext = lower.substring(dot + 1);
      final mime = allowedExtensions[ext];
      if (mime != null) {
        return AudioFormatInfo(extension: ext, mimeType: mime);
      }
    }
    final normalizedMime = (headerMimeType ?? '').toLowerCase().split(';').first.trim();
    for (final entry in allowedExtensions.entries) {
      if (entry.value == normalizedMime) {
        return AudioFormatInfo(extension: entry.key, mimeType: entry.value);
      }
    }
    if (normalizedMime == 'audio/x-wav') {
      return const AudioFormatInfo(extension: 'wav', mimeType: 'audio/wav');
    }
    if (normalizedMime == 'audio/x-m4a') {
      return const AudioFormatInfo(extension: 'm4a', mimeType: 'audio/mp4');
    }
    return null;
  }

  String _sanitizeSegment(String input) {
    final cleaned = input.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
    return cleaned.isEmpty ? 'unknown' : cleaned;
  }

  File _resolveRelative(String relativePath) {
    final baseRoot = Directory(baseDir).absolute;
    final cleanRel = relativePath.replaceAll('\\', '/').replaceAll('..', '');
    final target = File('${baseRoot.path}${Platform.pathSeparator}$cleanRel').absolute;
    if (!target.path.startsWith(baseRoot.path)) {
      throw ArgumentError('Invalid storage path');
    }
    return target;
  }

  @override
  Future<SavedAudioFile> saveAudioBytes({
    required String userId,
    required String trackId,
    required String extension,
    required String mimeType,
    required List<int> bytes,
  }) async {
    final safeUser = _sanitizeSegment(userId);
    final safeTrack = _sanitizeSegment(trackId);
    final safeExt = _sanitizeSegment(extension);
    final rel = '$safeUser/$safeTrack.$safeExt';
    final file = _resolveRelative(rel);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    return SavedAudioFile(
      relativePath: rel,
      sizeBytes: bytes.length,
      mimeType: mimeType,
    );
  }

  @override
  Future<SavedAudioFile> saveAudioStream({
    required String userId,
    required String trackId,
    required String extension,
    required String mimeType,
    required Stream<List<int>> stream,
    required int maxBytes,
  }) async {
    final safeUser = _sanitizeSegment(userId);
    final safeTrack = _sanitizeSegment(trackId);
    final safeExt = _sanitizeSegment(extension);
    final rel = '$safeUser/$safeTrack.$safeExt';
    final finalFile = _resolveRelative(rel);
    await finalFile.parent.create(recursive: true);
    final tmpFile = File('${finalFile.path}.tmp');
    final sink = tmpFile.openWrite();
    var totalBytes = 0;
    var sinkClosed = false;
    try {
      await for (final chunk in stream) {
        totalBytes += chunk.length;
        if (totalBytes > maxBytes) {
          throw AudioFileTooLargeException(maxBytes);
        }
        sink.add(chunk);
      }
      await sink.flush();
      await sink.close();
      sinkClosed = true;
      if (await finalFile.exists()) {
        await finalFile.delete();
      }
      await tmpFile.rename(finalFile.path);
      return SavedAudioFile(
        relativePath: rel,
        sizeBytes: totalBytes,
        mimeType: mimeType,
      );
    } catch (_) {
      if (!sinkClosed) {
        try {
          await sink.close();
        } catch (_) {}
      }
      if (await tmpFile.exists()) {
        try {
          await tmpFile.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  @override
  Future<int?> getFileLength(String relativePath) async {
    if (relativePath.trim().isEmpty) return null;
    final file = _resolveRelative(relativePath);
    if (!await file.exists()) return null;
    return file.length();
  }

  @override
  Future<Uint8List> readRange(String relativePath, int start, int endInclusive) async {
    final file = _resolveRelative(relativePath);
    final raf = await file.open(mode: FileMode.read);
    try {
      await raf.setPosition(start);
      final count = (endInclusive - start + 1).clamp(0, 1 << 30);
      return await raf.read(count);
    } finally {
      await raf.close();
    }
  }

  @override
  Stream<List<int>> openReadRange(String relativePath, int start, int endInclusive) {
    final file = _resolveRelative(relativePath);
    return file.openRead(start, endInclusive + 1);
  }

  @override
  Future<void> deleteFile(String relativePath) async {
    if (relativePath.trim().isEmpty) return;
    final file = _resolveRelative(relativePath);
    if (await file.exists()) {
      await file.delete();
    }
  }

  @override
  Future<SavedAudioFile> saveCoverBytes({
    required String userId,
    required String trackId,
    required String extension,
    required String mimeType,
    required List<int> bytes,
  }) async {
    final safeTrack = _sanitizeSegment(trackId);
    final safeExt = _sanitizeSegment(extension);
    final rel = '_covers/$safeTrack.$safeExt';
    final file = _resolveRelative(rel);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    return SavedAudioFile(
      relativePath: rel,
      sizeBytes: bytes.length,
      mimeType: mimeType,
    );
  }

  @override
  Future<({Uint8List bytes, String mimeType})?> readCoverFile(String trackId) async {
    final safeTrack = _sanitizeSegment(trackId);
    for (final ext in const ['jpg', 'png', 'webp']) {
      final file = _resolveRelative('_covers/$safeTrack.$ext');
      if (await file.exists()) {
        return (
          bytes: await file.readAsBytes(),
          mimeType: allowedCoverExtensions[ext] ?? 'image/jpeg',
        );
      }
    }
    return null;
  }

  @override
  Future<SavedAudioFile> saveWallpaperStream({
    required String userId,
    required String wallpaperId,
    required String extension,
    required String mimeType,
    required Stream<List<int>> stream,
    required int maxBytes,
  }) async {
    final safeUser = _sanitizeSegment(userId);
    final safeId = _sanitizeSegment(wallpaperId);
    final safeExt = _sanitizeSegment(extension);
    final rel = '_wallpapers/$safeUser/$safeId.$safeExt';
    final file = _resolveRelative(rel);
    await file.parent.create(recursive: true);
    final tmpFile = File('${file.path}.part');
    final sink = tmpFile.openWrite();
    var totalBytes = 0;
    try {
      await for (final chunk in stream) {
        totalBytes += chunk.length;
        if (totalBytes > maxBytes) {
          await sink.close();
          if (await tmpFile.exists()) await tmpFile.delete();
          throw AudioFileTooLargeException(maxBytes);
        }
        sink.add(chunk);
      }
      await sink.flush();
      await sink.close();
      if (await file.exists()) await file.delete();
      await tmpFile.rename(file.path);
      return SavedAudioFile(
        relativePath: rel,
        sizeBytes: totalBytes,
        mimeType: mimeType,
      );
    } catch (e) {
      try {
        await sink.close();
      } catch (_) {}
      if (await tmpFile.exists()) {
        try {
          await tmpFile.delete();
        } catch (_) {}
      }
      rethrow;
    }
  }

  @override
  Future<SavedAudioFile> saveMomoQrBytes({
    required String extension,
    required String mimeType,
    required List<int> bytes,
  }) async {
    await deleteMomoQrFile();
    final safeExt = _sanitizeSegment(extension);
    final rel = '_billing/momo_qr.$safeExt';
    final file = _resolveRelative(rel);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    return SavedAudioFile(
      relativePath: rel,
      sizeBytes: bytes.length,
      mimeType: mimeType,
    );
  }

  @override
  Future<({Uint8List bytes, String mimeType})?> readMomoQrFile() async {
    for (final ext in const ['png', 'jpg', 'webp']) {
      final file = _resolveRelative('_billing/momo_qr.$ext');
      if (await file.exists()) {
        return (
          bytes: await file.readAsBytes(),
          mimeType: allowedCoverExtensions[ext] ?? 'image/png',
        );
      }
    }
    return null;
  }

  @override
  Future<void> deleteMomoQrFile() async {
    for (final ext in const ['png', 'jpg', 'webp']) {
      final file = _resolveRelative('_billing/momo_qr.$ext');
      if (await file.exists()) {
        await file.delete();
      }
    }
  }

  @override
  Future<SavedAudioFile> savePaymentProofBytes({
    required String orderId,
    required String extension,
    required String mimeType,
    required List<int> bytes,
  }) async {
    await deletePaymentProofFile(orderId);
    final safeOrder = _sanitizeSegment(orderId);
    final safeExt = _sanitizeSegment(extension);
    final rel = '_billing/proof_$safeOrder.$safeExt';
    final file = _resolveRelative(rel);
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    return SavedAudioFile(
      relativePath: rel,
      sizeBytes: bytes.length,
      mimeType: mimeType,
    );
  }

  @override
  Future<({Uint8List bytes, String mimeType})?> readPaymentProofFile(String orderId) async {
    final safeOrder = _sanitizeSegment(orderId);
    for (final ext in const ['jpg', 'png', 'webp']) {
      final file = _resolveRelative('_billing/proof_$safeOrder.$ext');
      if (await file.exists()) {
        return (
          bytes: await file.readAsBytes(),
          mimeType: allowedCoverExtensions[ext] ?? 'image/jpeg',
        );
      }
    }
    return null;
  }

  @override
  Future<void> deletePaymentProofFile(String orderId) async {
    final safeOrder = _sanitizeSegment(orderId);
    for (final ext in const ['jpg', 'png', 'webp']) {
      final file = _resolveRelative('_billing/proof_$safeOrder.$ext');
      if (await file.exists()) {
        await file.delete();
      }
    }
  }

  @override
  File? resolveLocalFile(String relativePath) => _resolveRelative(relativePath);
}
