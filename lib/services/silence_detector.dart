import 'dart:math' as math;
import 'dart:typed_data';

/// A stretch of the source audio that is (almost) silent.
class SilenceRange {
  const SilenceRange({required this.startSec, required this.endSec});

  final double startSec;
  final double endSec;

  double get durationSec => endSec - startSec;

  Map<String, dynamic> toJson() => {
        'startSec': double.parse(startSec.toStringAsFixed(3)),
        'endSec': double.parse(endSec.toStringAsFixed(3)),
      };

  @override
  String toString() =>
      '${startSec.toStringAsFixed(2)}s → ${endSec.toStringAsFixed(2)}s (${durationSec.toStringAsFixed(2)}s)';
}

/// Result of analysing one audio track.
class SilenceAnalysis {
  const SilenceAnalysis({
    required this.silences,
    required this.totalDurationSec,
    required this.thresholdDb,
    required this.windowSec,
  });

  final List<SilenceRange> silences;
  final double totalDurationSec;
  final double thresholdDb;
  final double windowSec;

  double get silenceDurationSec =>
      silences.fold(0.0, (sum, s) => sum + s.durationSec);

  double get speechDurationSec =>
      math.max(0.0, totalDurationSec - silenceDurationSec);

  /// Everything that is *not* silence, as [start, end) ranges, in order.
  List<SilenceRange> get keptRanges {
    final kept = <SilenceRange>[];
    double cursor = 0.0;
    for (final s in silences) {
      final start = s.startSec.clamp(0.0, totalDurationSec);
      if (start - cursor > 0.01) {
        kept.add(SilenceRange(startSec: cursor, endSec: start));
      }
      cursor = math.max(cursor, s.endSec.clamp(0.0, totalDurationSec));
    }
    if (totalDurationSec - cursor > 0.01) {
      kept.add(SilenceRange(startSec: cursor, endSec: totalDurationSec));
    }
    return kept;
  }

  Map<String, dynamic> toJson() => {
        'totalDurationSec': double.parse(totalDurationSec.toStringAsFixed(3)),
        'thresholdDb': thresholdDb,
        'windowSec': windowSec,
        'silenceDurationSec': double.parse(silenceDurationSec.toStringAsFixed(3)),
        'speechDurationSec': double.parse(speechDurationSec.toStringAsFixed(3)),
        'silences': silences.map((s) => s.toJson()).toList(),
      };
}

/// Real audio analysis: finds stretches where the signal energy stays under a
/// threshold for longer than [minSilenceSec].
///
/// Pure Dart on purpose - it takes raw mono PCM and has no Flutter dependency,
/// so the exact same code runs on web (PCM from the Web Audio API) and on
/// Windows (PCM decoded by ffmpeg), and can be unit tested with synthetic audio.
class SilenceDetector {
  const SilenceDetector._();

  static SilenceAnalysis analyze(
    Float32List samples,
    int sampleRate, {
    double thresholdDb = -40.0,
    double windowSec = 0.02,
    double minSilenceSec = 0.35,
    double mergeGapSec = 0.20,
    double padSec = 0.08,
  }) {
    if (samples.isEmpty || sampleRate <= 0) {
      return const SilenceAnalysis(
        silences: [],
        totalDurationSec: 0,
        thresholdDb: -40,
        windowSec: 0.02,
      );
    }

    final totalDurationSec = samples.length / sampleRate;
    final windowSamples = math.max(1, (windowSec * sampleRate).round());
    final windowCount = samples.length ~/ windowSamples;

    // 1. RMS per window, in dBFS.
    final silent = List<bool>.filled(windowCount, false);
    for (var w = 0; w < windowCount; w++) {
      var sumSquares = 0.0;
      final base = w * windowSamples;
      for (var i = 0; i < windowSamples; i++) {
        final v = samples[base + i];
        sumSquares += v * v;
      }
      final rms = math.sqrt(sumSquares / windowSamples);
      final db = rms <= 1e-9 ? -120.0 : 20 * (math.log(rms) / math.ln10);
      silent[w] = db < thresholdDb;
    }

    final frameSec = windowSamples / sampleRate;

    // 2. Group consecutive silent windows into runs.
    final runs = <List<double>>[]; // [startSec, endSec]
    var runStart = -1;
    for (var w = 0; w < windowCount; w++) {
      if (silent[w]) {
        runStart = runStart < 0 ? w : runStart;
      } else if (runStart >= 0) {
        runs.add([runStart * frameSec, w * frameSec]);
        runStart = -1;
      }
    }
    if (runStart >= 0) {
      runs.add([runStart * frameSec, windowCount * frameSec]);
    }

    // 3. Merge silences separated by a very short sound (breath, click).
    final merged = <List<double>>[];
    for (final run in runs) {
      if (merged.isNotEmpty && run[0] - merged.last[1] < mergeGapSec) {
        merged.last[1] = run[1];
      } else {
        merged.add([run[0], run[1]]);
      }
    }

    // 4. Keep only real pauses, and leave a little padding so words are safe.
    final silences = <SilenceRange>[];
    for (final run in merged) {
      var start = run[0] + padSec;
      var end = run[1] - padSec;
      if (start < 0) start = 0;
      if (end > totalDurationSec) end = totalDurationSec;
      if (end - start < minSilenceSec) continue;
      silences.add(SilenceRange(startSec: start, endSec: end));
    }

    return SilenceAnalysis(
      silences: silences,
      totalDurationSec: totalDurationSec,
      thresholdDb: thresholdDb,
      windowSec: frameSec,
    );
  }
}
