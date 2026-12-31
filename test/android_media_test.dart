import 'dart:typed_data';

import 'package:editfast_free/media/android_media.dart';
import 'package:editfast_free/services/silence_detector.dart';
import 'package:flutter_test/flutter_test.dart';

/// Builds the same s16le bytes Android hands back: 16-bit mono PCM.
Uint8List pcm16(List<double> values) {
  final data = ByteData(values.length * 2);
  for (var i = 0; i < values.length; i++) {
    final v = (values[i].clamp(-1.0, 1.0) * 32767).round();
    data.setInt16(i * 2, v, Endian.little);
  }
  return data.buffer.asUint8List();
}

void main() {
  test('16-bit PCM from Android becomes the float samples the analyser reads', () {
    final bytes = pcm16([0.0, 0.5, -0.5, 1.0, -1.0]);
    final samples = pcm16ToFloat32(bytes);
    expect(samples.length, 5);
    expect(samples[0], closeTo(0.0, 0.0001));
    expect(samples[1], closeTo(0.5, 0.001));
    expect(samples[2], closeTo(-0.5, 0.001));
    expect(samples[3], closeTo(1.0, 0.001));
    expect(samples[4], closeTo(-1.0, 0.001));
  });

  test('an odd trailing byte is ignored instead of throwing', () {
    final bytes = Uint8List.fromList([0, 0, 0, 64, 7]);
    final samples = pcm16ToFloat32(bytes);
    expect(samples.length, 2);
    expect(samples[1], closeTo(0.5, 0.001));
  });

  test('silence found in Android PCM matches the shared detector', () {
    // 1s tone, 1s silence, 1s tone at 16 kHz, the way a phone voice note looks.
    const rate = 16000;
    final values = <double>[];
    for (var i = 0; i < rate; i++) {
      values.add(0.3 * ((i % 80) - 40) / 40);
    }
    for (var i = 0; i < rate; i++) {
      values.add(0.0);
    }
    for (var i = 0; i < rate; i++) {
      values.add(0.3 * ((i % 80) - 40) / 40);
    }

    final samples = pcm16ToFloat32(pcm16(values));
    final analysis = SilenceDetector.analyze(samples, rate);
    expect(analysis.silences.length, 1);
    expect(analysis.silences.first.startSec, closeTo(1.0, 0.1));
    expect(analysis.silences.first.endSec, closeTo(2.0, 0.1));
  });
}
