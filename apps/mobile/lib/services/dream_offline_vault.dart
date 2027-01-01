import 'dream_offline_vault_web.dart'
    if (dart.library.io) 'dream_offline_vault_io.dart' as impl;

class DreamOfflineEntry {
  const DreamOfflineEntry({
    required this.trackId,
    required this.title,
    required this.artistName,
    required this.albumTitle,
    required this.durationMs,
    required this.localPath,
    required this.fileSizeBytes,
    required this.downloadedAt,
  });

  final String trackId;
  final String title;
  final String artistName;
  final String albumTitle;
  final int durationMs;
  final String localPath;
  final int fileSizeBytes;
  final String downloadedAt;

  Map<String, dynamic> toJson() => {
        'trackId': trackId,
        'title': title,
        'artistName': artistName,
        'albumTitle': albumTitle,
        'durationMs': durationMs,
        'localPath': localPath,
        'fileSizeBytes': fileSizeBytes,
        'downloadedAt': downloadedAt,
      };

  factory DreamOfflineEntry.fromJson(Map<String, dynamic> json) {
    return DreamOfflineEntry(
      trackId: json['trackId'] as String? ?? '',
      title: json['title'] as String? ?? '',
      artistName: json['artistName'] as String? ?? '',
      albumTitle: json['albumTitle'] as String? ?? '',
      durationMs: (json['durationMs'] as num? ?? 0).toInt(),
      localPath: json['localPath'] as String? ?? '',
      fileSizeBytes: (json['fileSizeBytes'] as num? ?? 0).toInt(),
      downloadedAt: json['downloadedAt'] as String? ?? '',
    );
  }
}

/// Persistent Offline Audio Vault supporting full CRUD (Create, Read, Update, Delete)
/// with Free-tier quota enforcement (15 offline tracks for Free, unlimited for Dream.plus).
abstract class DreamOfflineVault {
  static const int freeMaxOfflineTracks = 15;

  Future<List<DreamOfflineEntry>> listEntries();
  Future<String?> getPlayableLocalPath(String trackId);
  Future<DreamOfflineEntry> saveTrack({
    required String trackId,
    required String title,
    required String artistName,
    required String albumTitle,
    required int durationMs,
    required String extension,
    required List<int> bytes,
  });
  Future<void> deleteTrack(String trackId);
  Future<void> clearAll();

  static DreamOfflineVault createDefault() => impl.createPlatformOfflineVault();
}

/// In-memory vault useful for headless widget/unit tests and Web fallback.
class MemoryDreamOfflineVault implements DreamOfflineVault {
  final Map<String, DreamOfflineEntry> _entries = <String, DreamOfflineEntry>{};

  @override
  Future<List<DreamOfflineEntry>> listEntries() async =>
      _entries.values.toList().reversed.toList();

  @override
  Future<String?> getPlayableLocalPath(String trackId) async {
    final p = _entries[trackId]?.localPath ?? '';
    return p.isEmpty ? null : p;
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
    final entry = DreamOfflineEntry(
      trackId: trackId,
      title: title,
      artistName: artistName,
      albumTitle: albumTitle,
      durationMs: durationMs,
      localPath: '',
      fileSizeBytes: bytes.length,
      downloadedAt: DateTime.now().toUtc().toIso8601String(),
    );
    _entries[trackId] = entry;
    return entry;
  }

  @override
  Future<void> deleteTrack(String trackId) async {
    _entries.remove(trackId);
  }

  @override
  Future<void> clearAll() async {
    _entries.clear();
  }
}
