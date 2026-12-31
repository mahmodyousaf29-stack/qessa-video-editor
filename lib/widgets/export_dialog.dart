import 'package:material_ui/material_ui.dart';

import '../models/editor_models.dart';
import '../services/export_result.dart';
import '../services/file_saver.dart';
import '../state/editor_controller.dart';
import '../theme/app_theme.dart';

/// Export is honest here: desktop hands the edit to ffmpeg and writes a real
/// file; the browser build says it cannot encode and offers the edit list.
class ExportDialog extends StatefulWidget {
  const ExportDialog({super.key, required this.controller});

  final EditorController controller;

  @override
  State<ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<ExportDialog> {
  int _fps = 30;
  ExportResult? _result;

  Future<void> _startExport() async {
    setState(() => _result = null);
    final result = await widget.controller.exportVideo(fps: _fps);
    if (!mounted) return;
    setState(() => _result = result);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final controller = widget.controller;
        final plan = controller.buildExportPlan(fps: _fps);
        final isExporting = controller.isExporting;
        final progress = controller.exportProgress;
        final result = _result;

        return AlertDialog(
          backgroundColor: AppTheme.surface,
          title: const Row(
            children: [
              Icon(Icons.download_done_rounded, color: AppTheme.accentCyan),
              SizedBox(width: 8),
              Text('تصدير الفيديو', style: TextStyle(fontSize: 16)),
            ],
          ),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.accentCyan.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(10),
                    border:
                        Border.all(color: AppTheme.accentCyan.withValues(alpha: 0.35)),
                  ),
                  child: const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, color: AppTheme.accentCyan, size: 18),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'التصدير بيتم بـ ffmpeg على جهازك: قص ودمج حقيقي لملف MP4. '
                          'نسخة الويب مبتقدرش تعمل ترميز فيديو، وبتنزّل قائمة القصات بدل ما توهمك بتقدم وهمي.',
                          style: TextStyle(fontSize: 11.5, color: AppTheme.accentCyan),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                _InfoRow(label: 'المصدر', value: controller.media?.name ?? 'مفيش فيديو مستورد'),
                _InfoRow(
                  label: 'المقاطع بعد القص',
                  value: '${plan.segments.length} مقطع',
                ),
                _InfoRow(
                  label: 'مدة الناتج',
                  value: '${plan.totalDurationSec.toStringAsFixed(1)} ثانية',
                ),
                _InfoRow(
                  label: 'الصوت',
                  value: plan.hasAudio ? 'متضمن' : 'الفيديو من غير صوت',
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<ExportQuality>(
                  initialValue: controller.activeProject?.exportQuality ??
                      ExportQuality.p1080,
                  decoration: const InputDecoration(labelText: 'جودة التصدير'),
                  items: ExportQuality.values
                      .map((q) => DropdownMenuItem(value: q, child: Text(q.label)))
                      .toList(),
                  onChanged: isExporting
                      ? null
                      : (v) {
                          if (v != null) controller.setExportQuality(v);
                        },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<int>(
                  initialValue: _fps,
                  decoration: const InputDecoration(labelText: 'معدل الإطارات'),
                  items: const [
                    DropdownMenuItem(value: 30, child: Text('30 FPS')),
                    DropdownMenuItem(value: 60, child: Text('60 FPS')),
                  ],
                  onChanged: isExporting ? null : (v) => setState(() => _fps = v!),
                ),
                _InfoRow(
                  label: 'الكابشنز المحروقة',
                  value: '${plan.captions.length} سطر',
                ),
                if (isExporting || result != null) ...[
                  const SizedBox(height: 16),
                  LinearProgressIndicator(
                    value: isExporting ? progress : 1.0,
                    borderRadius: BorderRadius.circular(8),
                    minHeight: 8,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    isExporting
                        ? 'جاري القص والتصدير... ${(progress * 100).round()}%'
                        : (result?.ok == true
                            ? 'تم التصدير: ${result!.outputPath}'
                            : result!.message),
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.4,
                      color: result?.ok == true
                          ? AppTheme.accentGreen
                          : AppTheme.textSecondary,
                    ),
                  ),
                  if (result?.canDownloadEdl == true) ...[
                    const SizedBox(height: 10),
                    FilledButton.icon(
                      onPressed: () => downloadText(
                        'qessa-edl.json',
                        result!.edlText ?? '',
                      ),
                      icon: const Icon(Icons.file_download_outlined, size: 16),
                      label: const Text('نزّل قائمة القصات + أمر ffmpeg'),
                    ),
                  ],
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isExporting ? null : () => Navigator.of(context).pop(),
              child: const Text('إغلاق'),
            ),
            if (result?.ok != true)
              FilledButton.icon(
                onPressed: isExporting || plan.isEmpty ? null : _startExport,
                icon: const Icon(Icons.rocket_launch_rounded, size: 16),
                label: Text(isExporting ? 'جاري التصدير' : 'بدء التصدير'),
              ),
          ],
        );
      },
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Text(
            '$label: ',
            style: const TextStyle(fontSize: 12, color: AppTheme.textMuted),
          ),
          Expanded(
            child: Text(
              value,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: AppTheme.textPrimary),
            ),
          ),
        ],
      ),
    );
  }
}
