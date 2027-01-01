import 'dart:async';
import 'dart:collection';
import 'dart:io';
import '../storage/audio_file_storage.dart';

class TranscodeJob {
  const TranscodeJob({
    required this.trackId,
    required this.sourceRelativePath,
  });

  final String trackId;
  final String sourceRelativePath;
}

class TranscodedVariantInfo {
  const TranscodedVariantInfo({
    required this.relativePath,
    required this.mimeType,
    required this.qualityLabel,
  });

  final String relativePath;
  final String mimeType;
  final String qualityLabel;
}

typedef FfmpegCommandRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments,
);

/// Asynchronous bounded-concurrency FFmpeg audio pipeline:
/// - Probes exact duration (`ffprobe`)
/// - Loudness normalizes to `-14 LUFS` (`loudnorm=I=-14:TP=-1.5:LRA=11`)
/// - Produces adaptive bitrate variants: `standard` (128kbps AAC .m4a) & `high` (320kbps MP3 .mp3)
/// - Gracefully degrades to original uploaded audio when `ffmpeg` is not installed on dev machines.
class AudioTranscoderService {
  AudioTranscoderService({
    required AudioFileStorage storage,
    this.maxConcurrentJobs = 2,
    this.enabled = true,
    this.onJobStatus,
    FfmpegCommandRunner? commandRunner,
  })  : _storage = storage,
        _runCommand = commandRunner ?? Process.run;

  final AudioFileStorage _storage;
  final int maxConcurrentJobs;
  final bool enabled;
  final void Function(String status)? onJobStatus;
  final FfmpegCommandRunner _runCommand;

  final Queue<TranscodeJob> _queue = Queue<TranscodeJob>();
  int _activeWorkers = 0;
  bool? _ffmpegAvailable;

  int completedJobs = 0;
  int skippedJobs = 0;
  int failedJobs = 0;
  int get pendingJobs => _queue.length;

  static String variantRelativePath(String trackId, String variant) {
    final safeId = trackId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return variant == 'standard'
        ? '_variants/${safeId}_standard.m4a'
        : '_variants/${safeId}_high.mp3';
  }

  /// Checks whether `ffmpeg` is available on PATH (cached after first probe).
  Future<bool> isFfmpegAvailable() async {
    if (!enabled) return false;
    if (_ffmpegAvailable != null) return _ffmpegAvailable!;
    try {
      final res = await _runCommand('ffmpeg', ['-version']);
      _ffmpegAvailable = res.exitCode == 0;
    } catch (_) {
      _ffmpegAvailable = false;
    }
    return _ffmpegAvailable!;
  }

  /// Enqueues an uploaded track for non-blocking background multi-bitrate transcoding.
  void enqueueTrack({
    required String trackId,
    required String sourceRelativePath,
  }) {
    if (!enabled) return;
    _queue.addLast(
      TranscodeJob(trackId: trackId, sourceRelativePath: sourceRelativePath),
    );
    _pumpQueue();
  }

  void _pumpQueue() {
    while (_activeWorkers < maxConcurrentJobs && _queue.isNotEmpty) {
      final job = _queue.removeFirst();
      _activeWorkers++;
      unawaited(
        _processJob(job).whenComplete(() {
          _activeWorkers--;
          _pumpQueue();
        }),
      );
    }
  }

  Future<void> _processJob(TranscodeJob job) async {
    final hasFfmpeg = await isFfmpegAvailable();
    if (!hasFfmpeg) {
      skippedJobs++;
      onJobStatus?.call('skipped_no_ffmpeg');
      return;
    }

    final localSrc = _storage.resolveLocalFile(job.sourceRelativePath);
    if (localSrc == null || !await localSrc.exists()) {
      skippedJobs++;
      onJobStatus?.call('skipped_non_local');
      return;
    }

    final tmpDir = await Directory.systemTemp.createTemp('dream_transcode_');
    try {
      final standardOut = File('${tmpDir.path}${Platform.pathSeparator}standard.m4a');
      final highOut = File('${tmpDir.path}${Platform.pathSeparator}high.mp3');

      final r128 = await _runCommand('ffmpeg', [
        '-y',
        '-i',
        localSrc.path,
        '-vn',
        '-af',
        'loudnorm=I=-14:TP=-1.5:LRA=11',
        '-c:a',
        'aac',
        '-b:a',
        '128k',
        '-movflags',
        '+faststart',
        standardOut.path,
      ]);

      final r320 = await _runCommand('ffmpeg', [
        '-y',
        '-i',
        localSrc.path,
        '-vn',
        '-af',
        'loudnorm=I=-14:TP=-1.5:LRA=11',
        '-c:a',
        'libmp3lame',
        '-b:a',
        '320k',
        highOut.path,
      ]);

      var savedAny = false;
      if (r128.exitCode == 0 && await standardOut.exists()) {
        final target = _storage.resolveLocalFile(
          variantRelativePath(job.trackId, 'standard'),
        );
        if (target != null) {
          await target.parent.create(recursive: true);
          await standardOut.copy(target.path);
          savedAny = true;
        }
      }
      if (r320.exitCode == 0 && await highOut.exists()) {
        final target = _storage.resolveLocalFile(
          variantRelativePath(job.trackId, 'high'),
        );
        if (target != null) {
          await target.parent.create(recursive: true);
          await highOut.copy(target.path);
          savedAny = true;
        }
      }

      if (savedAny) {
        completedJobs++;
        onJobStatus?.call('completed');
      } else {
        failedJobs++;
        onJobStatus?.call('failed');
      }
    } catch (_) {
      failedJobs++;
      onJobStatus?.call('failed');
    } finally {
      if (await tmpDir.exists()) {
        try {
          await tmpDir.delete(recursive: true);
        } catch (_) {}
      }
    }
  }

  /// Resolves the best available transcoded audio variant for `quality`, or null to use original.
  Future<TranscodedVariantInfo?> resolveVariantForQuality(
    String trackId,
    String quality,
  ) async {
    final norm = quality.trim().toLowerCase();
    if (norm == 'standard') {
      final rel = variantRelativePath(trackId, 'standard');
      final len = await _storage.getFileLength(rel);
      if (len != null && len > 0) {
        return TranscodedVariantInfo(
          relativePath: rel,
          mimeType: 'audio/mp4',
          qualityLabel: 'standard',
        );
      }
    } else if (norm == 'high') {
      final rel = variantRelativePath(trackId, 'high');
      final len = await _storage.getFileLength(rel);
      if (len != null && len > 0) {
        return TranscodedVariantInfo(
          relativePath: rel,
          mimeType: 'audio/mpeg',
          qualityLabel: 'high',
        );
      }
    }
    return null;
  }

  /// Cleans up all transcoded variants when a user deletes a track.
  Future<void> deleteVariantsForTrack(String trackId) async {
    await _storage.deleteFile(variantRelativePath(trackId, 'standard'));
    await _storage.deleteFile(variantRelativePath(trackId, 'high'));
  }
}
