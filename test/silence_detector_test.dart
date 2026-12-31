import 'dart:math' as math;
import 'dart:typed_data';

import 'package:editfast_free/services/silence_detector.dart';
import 'package:flutter_test/flutter_test.dart';

/// Builds mono PCM: [tone] seconds of a 440 Hz tone, then [silence] seconds of
/// digital silence, repeated - the same shape as speech with pauses.
Float32List buildSignal({
  required List<({double tone, double silence})> parts,
  int sampleRate = 16000,
}) {
  final samples = <double>[];
  for (final part in parts) {
    final toneCount = (part.tone * sampleRate).round();
    for (var i = 0; i < toneCount; i++) {
      samples.add(0.3 * math.sin(2 * math.pi * 440 * i / sampleRate));
    }
    final silenceCount = (part.silence * sampleRate).round();
    for (var i = 0; i < silenceCount; i++) {
      samples.add(0.0);
    }
  }
  return Float32List.fromList(samples);
}

void main() {
  test('finds the real silences in a signal with two pauses', () {
    final samples = buildSignal(parts: [
      (tone: 2.0, silence: 1.0),
      (tone: 2.0, silence: 1.5),
      (tone: 1.0, silence: 0.0),
    ]);

    final analysis = SilenceDetector.analyze(samples, 16000);

    expect(analysis.silences.length, 2);
    expect(analysis.silences[0].startSec, closeTo(2.0, 0.15));
    expect(analysis.silences[0].endSec, closeTo(3.0, 0.15));
    expect(analysis.silences[1].startSec, closeTo(5.0, 0.15));
    expect(analysis.silences[1].endSec, closeTo(6.5, 0.15));
    expect(analysis.totalDurationSec, closeTo(7.5, 0.01));
    expect(analysis.silenceDurationSec, greaterThan(1.5));
  });

  test('a continuous tone has no silences', () {
    final samples = buildSignal(parts: [(tone: 3.0, silence: 0.0)]);
    final analysis = SilenceDetector.analyze(samples, 16000);
    expect(analysis.silences, isEmpty);
    expect(analysis.speechDurationSec, closeTo(3.0, 0.01));
  });

  test('short gaps between words are not cut', () {
    // 0.1s gaps are shorter than the 0.35s minimum pause.
    final samples = buildSignal(parts: [
      (tone: 1.0, silence: 0.1),
      (tone: 1.0, silence: 0.1),
      (tone: 1.0, silence: 0.0),
    ]);
    final analysis = SilenceDetector.analyze(samples, 16000);
    expect(analysis.silences, isEmpty);
  });

  test('kept ranges are the complement of the silences', () {
    const analysis = SilenceAnalysis(
      silences: [
        SilenceRange(startSec: 2, endSec: 3),
        SilenceRange(startSec: 6, endSec: 7),
      ],
      totalDurationSec: 10,
      thresholdDb: -40,
      windowSec: 0.02,
    );

    final kept = analysis.keptRanges;
    expect(kept.length, 3);
    expect(kept[0].startSec, 0);
    expect(kept[0].endSec, 2);
    expect(kept[1].startSec, 3);
    expect(kept[1].endSec, 6);
    expect(kept[2].startSec, 7);
    expect(kept[2].endSec, 10);
    expect(analysis.silenceDurationSec, 2);
    expect(analysis.speechDurationSec, 8);
  });
}
