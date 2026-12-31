// Runs the real export path (ExportPlan -> ffmpeg) against a local video, so the
// desktop renderer can be checked without a Windows machine.
//
//   dart run tool/export_smoke.dart <input> [out.mp4]
//
// It cuts out the pauses that SilenceDetector finds in the same file when the
// app analyses it; here the ranges are passed in so the check stays offline.
import 'dart:io';

import 'package:editfast_free/services/export_plan.dart';

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    stderr.writeln('usage: dart run tool/export_smoke.dart <input> [out.mp4]');
    exit(64);
  }
  final input = args[0];
  final output = args.length > 1 ? args[1] : 'export-smoke.mp4';

  // 10s test file with pauses at 2-3s, 5-6s, 8-9s (what the analyser finds).
  final plan = ExportPlan.fromRanges(
    [
      (start: 0.0, end: 2.0),
      (start: 3.0, end: 5.0),
      (start: 6.0, end: 8.0),
      (start: 9.0, end: 10.0),
    ],
    sourceName: input,
    fps: 30,
    hasAudio: true,
  );

  stdout.writeln('plan: ${plan.segments.length} segments, '
      '${plan.totalDurationSec.toStringAsFixed(2)}s expected');
  stdout.writeln('command: ${plan.ffmpegCommandLine(inputPath: input, outputPath: output)}');

  final result = await Process.run(
    'ffmpeg',
    plan.ffmpegArgs(inputPath: input, outputPath: output),
  );
  if (result.exitCode != 0) {
    stderr.writeln('ffmpeg failed:\n${result.stderr}');
    exit(1);
  }
  final size = await File(output).length();
  stdout.writeln('wrote $output ($size bytes)');
}
