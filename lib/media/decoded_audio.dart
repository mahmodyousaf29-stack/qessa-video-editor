import 'dart:typed_data';

/// Mono PCM ready for analysis.
class DecodedAudio {
  const DecodedAudio({required this.samples, required this.sampleRate});

  final Float32List samples;
  final int sampleRate;

  double get durationSec => sampleRate == 0 ? 0 : samples.length / sampleRate;
}

/// Raised when the audio track cannot be decoded on this platform, with a
/// message the user can act on.
class AudioDecodeException implements Exception {
  const AudioDecodeException(this.message);

  final String message;

  @override
  String toString() => message;
}
