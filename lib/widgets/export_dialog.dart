import 'package:material_ui/material_ui.dart';
import '../state/editor_controller.dart';
import '../theme/app_theme.dart';

class ExportDialog extends StatefulWidget {
  const ExportDialog({super.key, required this.controller});

  final EditorController controller;

  @override
  State<ExportDialog> createState() => _ExportDialogState();
}

class _ExportDialogState extends State<ExportDialog> {
  String _resolution = '1080p (Full HD)';
  int _fps = 60;
  String _format = 'MP4 (H.264)';
  bool _completed = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final isExporting = widget.controller.isExporting;
        final progress = widget.controller.exportProgress;

        return AlertDialog(
          backgroundColor: AppTheme.surface,
          title: const Row(
            children: [
              Icon(Icons.download_done_rounded, color: AppTheme.accentCyan),
              SizedBox(width: 8),
              Text('تصدير الفيديو محلياً', style: TextStyle(fontSize: 16)),
            ],
          ),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppTheme.accentGreen.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.accentGreen.withValues(alpha: 0.4)),
                  ),
                  child: const Row(
                    children: [
                      Icon(Icons.verified_rounded, color: AppTheme.accentGreen, size: 18),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'تصدير مجاني 100% بدون علامة مائية — المعالجة تتم على جهازك بدون رفع ملفات.',
                          style: TextStyle(fontSize: 11.5, color: AppTheme.accentGreen),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: _resolution,
                  decoration: const InputDecoration(labelText: 'الدقة'),
                  items: const [
                    DropdownMenuItem(value: '720p (HD)', child: Text('720p (HD)')),
                    DropdownMenuItem(value: '1080p (Full HD)', child: Text('1080p (Full HD)')),
                    DropdownMenuItem(value: '4K (Ultra HD)', child: Text('4K (Ultra HD)')),
                  ],
                  onChanged: isExporting ? null : (v) => setState(() => _resolution = v!),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: _fps,
                        decoration: const InputDecoration(labelText: 'معدل الإطارات'),
                        items: const [
                          DropdownMenuItem(value: 30, child: Text('30 FPS')),
                          DropdownMenuItem(value: 60, child: Text('60 FPS')),
                        ],
                        onChanged: isExporting ? null : (v) => setState(() => _fps = v!),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _format,
                        decoration: const InputDecoration(labelText: 'الصيغة'),
                        items: const [
                          DropdownMenuItem(value: 'MP4 (H.264)', child: Text('MP4 (H.264)')),
                          DropdownMenuItem(value: 'MOV (Pro)', child: Text('MOV (Pro)')),
                        ],
                        onChanged: isExporting ? null : (v) => setState(() => _format = v!),
                      ),
                    ),
                  ],
                ),
                if (isExporting || _completed) ...[
                  const SizedBox(height: 16),
                  LinearProgressIndicator(
                    value: _completed ? 1.0 : progress,
                    borderRadius: BorderRadius.circular(8),
                    minHeight: 8,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _completed
                        ? 'تم حفظ الفيديو على جهازك بنجاح! 🎉'
                        : 'جاري المعالجة والتصدير... ${((progress) * 100).round()}%',
                    style: TextStyle(
                      fontSize: 12,
                      color: _completed ? AppTheme.accentGreen : AppTheme.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isExporting ? null : () => Navigator.of(context).pop(),
              child: Text(_completed ? 'إغلاق' : 'إلغاء'),
            ),
            if (!_completed)
              FilledButton.icon(
                onPressed: isExporting
                    ? null
                    : () async {
                        await widget.controller.startLocalExport(
                          resolution: _resolution,
                          fps: _fps,
                          format: _format,
                        );
                        if (mounted) setState(() => _completed = true);
                      },
                icon: const Icon(Icons.rocket_launch_rounded, size: 16),
                label: const Text('بدء التصدير'),
              ),
          ],
        );
      },
    );
  }
}
