import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'export_plan.dart';
import 'export_result.dart';

export 'export_result.dart';

/// Desktop export: hand the plan to ffmpeg and write a real MP4 next to the
/// source file. Progress comes from ffmpeg's own `-progress` output, not a timer.
Future<ExportResult> runExport({
  required ExportPlan plan,
  required String inputPath,
  required String outputName,
  void Function(double progress)? onProgress,
}) async {
  if (plan.isEmpty) {
    return const ExportResult(
      ok: false,
      message: 'التايم لاين فاضي — مفيش حاجة تتصدر.',
    );
  }

  final source = File(inputPath);
  if (!await source.exists()) {
    return ExportResult(
      ok: false,
      message: 'ملف الفيديو الأصلي مش موجود على الجهاز: $inputPath',
    );
  }

  final dir = source.parent.path;
  var outputPath = '$dir${Platform.pathSeparator}$outputName';
  var counter = 1;
  while (await File(outputPath).exists()) {
    final dot = outputName.lastIndexOf('.');
    final stem = dot > 0 ? outputName.substring(0, dot) : outputName;
    final ext = dot > 0 ? outputName.substring(dot) : '';
    outputPath = '$dir${Platform.pathSeparator}${stem}_$counter$ext';
    counter++;
  }

  final Process process;
  try {
    process = await Process.start(
      'ffmpeg',
      plan.ffmpegArgs(inputPath: inputPath, outputPath: outputPath),
    );
  } on ProcessException {
    return const ExportResult(
      ok: false,
      message: 'التصدير على الكمبيوتر محتاج ffmpeg متثبت وموجود على PATH '
          '(ffmpeg.org). من غيره التطبيق مش هيقدر يعمل ملف فيديو.',
    );
  }

  final errors = StringBuffer();
  process.stderr
      .transform(const SystemEncoding().decoder)
      .listen((chunk) => errors.write(chunk));

  final progressDone = Completer<void>();
  process.stdout
      .transform(const SystemEncoding().decoder)
      .transform(const LineSplitter())
      .listen((line) {
    if (onProgress == null) return;
    if (line.startsWith('out_time_us=') || line.startsWith('out_time_ms=')) {
      final value = line.split('=').last.trim();
      final micros = int.tryParse(value);
      if (micros != null && plan.totalDurationSec > 0) {
        final sec = micros / 1000000.0;
        onProgress((sec / plan.totalDurationSec).clamp(0.0, 0.99));
      }
    }
    if (line.startsWith('progress=end')) {
      if (!progressDone.isCompleted) progressDone.complete();
    }
  }, onDone: () {
    if (!progressDone.isCompleted) progressDone.complete();
  });

  final exitCode = await process.exitCode;
  if (!progressDone.isCompleted) progressDone.complete();
  await progressDone.future;

  if (exitCode != 0) {
    final text = errors.toString().trim();
    final short = text.length > 400 ? text.substring(0, 400) : text;
    return ExportResult(
      ok: false,
      message: 'ffmpeg وقف بمشكلة:\n$short',
    );
  }

  onProgress?.call(1.0);
  return ExportResult(
    ok: true,
    message: 'تم تصدير الفيديو وحفظه على جهازك.',
    outputPath: outputPath,
  );
}
