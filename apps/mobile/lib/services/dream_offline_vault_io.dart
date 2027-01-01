import 'dart:convert';
import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'dream_offline_vault.dart';

class IoDreamOfflineVault implements DreamOfflineVault {
  Directory? _rootDir;

  Future<Directory> _ensureDir() async {
    if (_rootDir != null) return _rootDir!;
    Directory base;
    try {
      base = await getApplicationDocumentsDirectory();
    } catch (_) {
      base = Directory.systemTemp;
    }
    final dir = Directory('${base.path}${Platform.pathSeparator}dream_offline_tracks');
    await dir.create(recursive: true);
    _rootDir = dir;
    return dir;
  }

  Future<File> _indexFile() async {
    final dir = await _ensureDir();
    return File('${dir.path}${Platform.pathSeparator}offline_index.json');
  }

  Future<Map<String, DreamOfflineEntry>> _loadIndex() async {
    final file = await _indexFile();
    if (!await file.exists()) return <String, DreamOfflineEntry>{};
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! List) return <String, DreamOfflineEntry>{};
      final map = <String, DreamOfflineEntry>{};
      for (final item in decoded.whereType<Map<String, dynamic>>()) {
        final entry = DreamOfflineEntry.fromJson(item);
        if (entry.trackId.isNotEmpty &&
            entry.localPath.isNotEmpty &&
            await File(entry.localPath).exists()) {
          map[entry.trackId] = entry;
        }
      }
      return map;
    } catch (_) {
      return <String, DreamOfflineEntry>{};
    }
  }

  Future<void> _saveIndex(Map<String, DreamOfflineEntry> map) async {
    final file = await _indexFile();
    final list = map.values.map((e) => e.toJson()).toList();
    await file.writeAsString(jsonEncode(list), flush: true);
  }

  @override
  Future<List<DreamOfflineEntry>> listEntries() async {
    final map = await _loadIndex();
    return map.values.toList().reversed.toList();
  }

  @override
  Future<String?> getPlayableLocalPath(String trackId) async {
    final map = await _loadIndex();
    final entry = map[trackId];
    if (entry == null || entry.localPath.isEmpty) return null;
    if (await File(entry.localPath).exists()) return entry.localPath;
    return null;
  }

  @override
  Future<DreamOfflineEntry> saveTrack({
    required String trackId,
    required String title,
    required String artistName,
    required String albumTitle,
    required int durationMs,
    required String extension,
    required List<int> bytes,
  }) async {
    final dir = await _ensureDir();
    final safeId = trackId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final safeExt = extension.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
    final ext = safeExt.isEmpty ? 'mp3' : safeExt.toLowerCase();
    final audioFile = File('${dir.path}${Platform.pathSeparator}$safeId.$ext');
    await audioFile.writeAsBytes(bytes, flush: true);

    final entry = DreamOfflineEntry(
      trackId: trackId,
      title: title,
      artistName: artistName,
      albumTitle: albumTitle,
      durationMs: durationMs,
      localPath: audioFile.path,
      fileSizeBytes: bytes.length,
      downloadedAt: DateTime.now().toUtc().toIso8601String(),
    );
    final map = await _loadIndex();
    map[trackId] = entry;
    await _saveIndex(map);
    return entry;
  }

  @override
  Future<void> deleteTrack(String trackId) async {
    final map = await _loadIndex();
    final existing = map.remove(trackId);
    if (existing != null && existing.localPath.isNotEmpty) {
      final f = File(existing.localPath);
      if (await f.exists()) {
        try {
          await f.delete();
        } catch (_) {}
      }
    }
    await _saveIndex(map);
  }

  @override
  Future<void> clearAll() async {
    final dir = await _ensureDir();
    if (await dir.exists()) {
      await for (final entity in dir.list()) {
        try {
          await entity.delete(recursive: true);
        } catch (_) {}
      }
    }
  }
}

DreamOfflineVault createPlatformOfflineVault() => IoDreamOfflineVault();
