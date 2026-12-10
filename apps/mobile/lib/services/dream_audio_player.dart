import 'dart:async';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

/// Abstraction around audio playback so real devices play sound via `just_audio`
/// while widget tests can inject a headless no-op player.
abstract class DreamAudioPlayer {
  Stream<Duration> get positionStream;
  Stream<Duration?> get durationStream;
  Stream<bool> get playingStream;
  Stream<void> get completedStream;

  Future<void> setUrlAndPlay(
    String url, {
    String? trackId,
    String? title,
    String? artist,
    String? album,
    String? artUri,
  });
  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> stop();
  Future<void> dispose();
}

class RealDreamAudioPlayer implements DreamAudioPlayer {
  RealDreamAudioPlayer()
      : _player = AudioPlayer(
          audioLoadConfiguration: const AudioLoadConfiguration(
            androidLoadControl: AndroidLoadControl(
              minBufferDuration: Duration(seconds: 30),
              maxBufferDuration: Duration(seconds: 60),
              bufferForPlaybackDuration: Duration(seconds: 5),
              bufferForPlaybackAfterRebufferDuration: Duration(seconds: 8),
              prioritizeTimeOverSizeThresholds: true,
            ),
          ),
        );

  final AudioPlayer _player;
  bool _sessionConfigured = false;
  int _loadGeneration = 0;

  Future<void> _ensureAudioSession() async {
    if (_sessionConfigured) return;
    _sessionConfigured = true;
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
    } catch (_) {}
  }

  @override
  Stream<Duration> get positionStream => _player.positionStream;

  @override
  Stream<Duration?> get durationStream => _player.durationStream;

  @override
  Stream<bool> get playingStream => _player.playingStream;

  @override
  Stream<void> get completedStream => _player.processingStateStream
      .where((state) => state == ProcessingState.completed)
      .map((_) {});

  @override
  Future<void> setUrlAndPlay(
    String url, {
    String? trackId,
    String? title,
    String? artist,
    String? album,
    String? artUri,
  }) async {
    final gen = ++_loadGeneration;
    await _ensureAudioSession();
    if (gen != _loadGeneration) return;
    await _player.stop();
    if (gen != _loadGeneration) return;
    final parsedArt = (artUri != null && artUri.startsWith('http'))
        ? Uri.tryParse(artUri)
        : null;
    final mediaItem = MediaItem(
      id: (trackId != null && trackId.isNotEmpty) ? trackId : url,
      title: (title != null && title.isNotEmpty) ? title : 'Dream Music',
      artist: (artist != null && artist.isNotEmpty) ? artist : 'Nghệ sĩ',
      album: (album != null && album.isNotEmpty) ? album : 'Dream Music',
      artUri: parsedArt,
    );
    await _player.setAudioSource(AudioSource.uri(Uri.parse(url), tag: mediaItem));
    if (gen != _loadGeneration) return;
    await _player.setVolume(1.0);
    if (gen != _loadGeneration) return;
    await _player.play();
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> stop() => _player.stop();

  @override
  Future<void> dispose() => _player.dispose();
}

class NoopDreamAudioPlayer implements DreamAudioPlayer {
  final StreamController<void> _completedController =
      StreamController<void>.broadcast();

  @visibleForTesting
  void emitCompleted() {
    if (!_completedController.isClosed) {
      _completedController.add(null);
    }
  }

  @override
  Stream<Duration> get positionStream => const Stream.empty();

  @override
  Stream<Duration?> get durationStream => const Stream.empty();

  @override
  Stream<bool> get playingStream => const Stream.empty();

  @override
  Stream<void> get completedStream => _completedController.stream;

  @override
  Future<void> setUrlAndPlay(
    String url, {
    String? trackId,
    String? title,
    String? artist,
    String? album,
    String? artUri,
  }) async {}

  @override
  Future<void> play() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {
    await _completedController.close();
  }
}
