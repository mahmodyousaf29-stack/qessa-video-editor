import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../media/android_media.dart';
import '../media/decoded_audio.dart';
import 'export_plan.dart';
import 'ffmpeg_locator.dart';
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

  // Android has no ffmpeg: cut with MediaMuxer instead.
  if (Platform.isAndroid) {
    if (plan.hasEffects) {
      return const ExportResult(
        ok: false,
        message: 'التصدير على الموبايل بيعمل قص بس. الفلاتر والسرعة والعكس '
            'والانتقالات والكابشنز محتاجة إعادة ترميز الفيديو، ودي لسه مش متاحة '
            'على الموبايل في النسخة دي. صدّر من نسخة الكمبيوتر ومعاها ffmpeg '
            'علشان تطلع الفيديو بكل التعديلات.',
      );
    }
    try {
      final cut = await cutOnAndroid(
        path: inputPath,
        segments: plan.segments
            .map((s) => (startSec: s.sourceStartSec, endSec: s.sourceEndSec))
            .toList(),
        fileName: outputName,
      );
      onProgress?.call(1.0);
      return ExportResult(
        ok: true,
        message: 'تم حفظ الفيديو في ${cut.path}',
        outputPath: cut.path,
      );
    } on AudioDecodeException catch (e) {
      return ExportResult(ok: false, message: e.message);
    }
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
      resolveFfmpeg(),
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
