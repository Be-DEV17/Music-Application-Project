import 'dart:math' as math;
import 'dart:typed_data';

/// Synthesizes deterministic, valid 16-bit PCM WAV audio streams per track ID
/// so HTTP streaming (`206 Partial Content`) works out of the box without binary assets.
class WavAudioGenerator {
  static const int sampleRate = 22050;
  static const int numChannels = 1;
  static const int bitsPerSample = 16;

  static Uint8List generateTrackWav(String trackId, {int seconds = 12}) {
    final numSamples = sampleRate * seconds;
    final dataSize = numSamples * numChannels * (bitsPerSample ~/ 8);
    final buffer = ByteData(44 + dataSize);

    // RIFF header
    _writeAscii(buffer, 0, 'RIFF');
    buffer.setUint32(4, 36 + dataSize, Endian.little);
    _writeAscii(buffer, 8, 'WAVE');

    // fmt chunk
    _writeAscii(buffer, 12, 'fmt ');
    buffer.setUint32(16, 16, Endian.little);
    buffer.setUint16(20, 1, Endian.little); // PCM
    buffer.setUint16(22, numChannels, Endian.little);
    buffer.setUint32(24, sampleRate, Endian.little);
    buffer.setUint32(
      28,
      sampleRate * numChannels * (bitsPerSample ~/ 8),
      Endian.little,
    );
    buffer.setUint16(32, numChannels * (bitsPerSample ~/ 8), Endian.little);
    buffer.setUint16(34, bitsPerSample, Endian.little);

    // data chunk
    _writeAscii(buffer, 36, 'data');
    buffer.setUint32(40, dataSize, Endian.little);

    // Deterministic chord progression based on trackId hash
    final seed = trackId.codeUnits.fold<int>(0, (acc, c) => acc + c);
    final rootFreq = 220.0 + (seed % 7) * 22.0; // A3..F#4 range
    final chordRatios = [1.0, 1.25, 1.5, 1.875]; // Major 7th ambient chord

    for (var i = 0; i < numSamples; i++) {
      final t = i / sampleRate;
      final phraseShift = ((t ~/ 3.0) % 2 == 0) ? 1.0 : 1.12246; // gentle whole-step
      final envelope = 0.25 + 0.15 * math.sin(2 * math.pi * 0.5 * t);

      var sampleValue = 0.0;
      for (final ratio in chordRatios) {
        sampleValue += math.sin(2 * math.pi * rootFreq * phraseShift * ratio * t);
      }
      sampleValue = (sampleValue / chordRatios.length) * envelope;

      // Soft fade-in and fade-out
      if (t < 0.2) sampleValue *= t / 0.2;
      if (t > seconds - 0.3) sampleValue *= math.max(0.0, (seconds - t) / 0.3);

      final intSample = (sampleValue * 28000).round().clamp(-32768, 32767);
      buffer.setInt16(44 + i * 2, intSample, Endian.little);
    }

    return buffer.buffer.asUint8List();
  }

  static void _writeAscii(ByteData buffer, int offset, String value) {
    for (var i = 0; i < value.length; i++) {
      buffer.setUint8(offset + i, value.codeUnitAt(i));
    }
  }
}
