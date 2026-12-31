import 'export_plan.dart';
import 'export_result.dart';

export 'export_result.dart';

/// A Flutter web app cannot encode video: the browser sandbox gives it no file
/// system, no ffmpeg and no muxer. Rather than run a fake progress bar, the web
/// build returns the real edit list (exact cut points + the ffmpeg command that
/// renders it) so the edit is not lost and can be finished with ffmpeg.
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
  onProgress?.call(1.0);
  return ExportResult(
    ok: false,
    message: 'نسخة الويب مش بتقدر تعمل ملف فيديو (المتصفح مبيسمحش بترميز فيديو). '
        'بننزّل لك قائمة القصات + أمر ffmpeg جاهز، أو استخدم نسخة الويندوز ومعاها ffmpeg '
        'علشان يطلع MP4 فعلي.',
    edlText: plan.toEdlJson(),
    canDownloadEdl: true,
  );
}
