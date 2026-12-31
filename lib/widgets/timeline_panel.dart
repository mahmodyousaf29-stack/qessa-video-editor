import 'package:material_ui/material_ui.dart';
import '../models/editor_models.dart';
import '../services/silence_detector.dart';
import '../state/editor_controller.dart';
import '../theme/app_theme.dart';

class TimelinePanel extends StatelessWidget {
  const TimelinePanel({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final project = controller.activeProject;
    if (project == null) return const SizedBox.shrink();

    final pps = controller.pixelsPerSecond;
    final totalSec = project.totalDurationSec + 3.0;
    final timelineWidth = totalSec * pps;

    return Container(
      decoration: BoxDecoration(
        color: AppTheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.border),
      ),
      child: Column(
        children: [
          // شريط أدوات التايم لاين
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  IconButton(
                    onPressed: controller.canUndo ? controller.undo : null,
                    icon: const Icon(Icons.undo_rounded, size: 18),
                    tooltip: 'تراجع',
                    visualDensity: VisualDensity.compact,
                  ),
                  IconButton(
                    onPressed: controller.canRedo ? controller.redo : null,
                    icon: const Icon(Icons.redo_rounded, size: 18),
                    tooltip: 'إعادة',
                    visualDensity: VisualDensity.compact,
                  ),
                  const SizedBox(width: 6),
                  FilledButton.tonalIcon(
                    onPressed: controller.splitSelectedOrAtPlayhead,
                    icon: const Icon(Icons.content_cut_rounded, size: 15),
                    label: const Text('قص عند المؤشر', style: TextStyle(fontSize: 12)),
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: AppTheme.cardElevated,
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (controller.selectedClipId != null)
                    FilledButton.tonalIcon(
                      onPressed: controller.deleteSelectedClip,
                      icon: const Icon(Icons.delete_outline_rounded, size: 15, color: AppTheme.danger),
                      label: const Text('حذف', style: TextStyle(fontSize: 12, color: AppTheme.danger)),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        backgroundColor: AppTheme.danger.withValues(alpha: 0.12),
                      ),
                    ),
                  const SizedBox(width: 14),
                  const Icon(Icons.zoom_out_rounded, size: 16, color: AppTheme.textMuted),
                  SizedBox(
                    width: 100,
                    child: Slider(
                      value: pps,
                      min: 18.0,
                      max: 90.0,
                      onChanged: controller.setZoom,
                    ),
                  ),
                  const Icon(Icons.zoom_in_rounded, size: 16, color: AppTheme.textMuted),
                  const SizedBox(width: 12),
                  _AudioStatusChip(controller: controller),
                ],
              ),
            ),
          ),
          const Divider(height: 1),

          // المسارات (Tracks)
          Expanded(
            child: SingleChildScrollView(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapDown: (details) {
                    final sec = details.localPosition.dx / pps;
                    controller.seek(sec);
                  },
                  child: SizedBox(
                    width: timelineWidth < 600 ? 600 : timelineWidth,
                    child: Stack(
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // مسطرة الوقت
                            _TimeRuler(totalSec: totalSec, pps: pps),
                            const Divider(height: 1),
                            if (controller.analysis != null &&
                                controller.analysis!.silences.isNotEmpty)
                              _SilenceLane(
                                analysis: controller.analysis!,
                                pps: pps,
                              ),
                            ...TrackType.values.map(
                              (track) => _TrackRow(
                                track: track,
                                clips: project.clips
                                    .where((c) => c.trackType == track)
                                    .toList(),
                                pps: pps,
                                selectedClipId: controller.selectedClipId,
                                onSelectClip: controller.selectClip,
                              ),
                            ),
                          ],
                        ),
                        // مؤشر التشغيل (Playhead)
                        Positioned(
                          left: controller.currentTimeSec * pps,
                          top: 0,
                          bottom: 0,
                          child: IgnorePointer(
                            child: Container(
                              width: 2,
                              color: AppTheme.accentCyan,
                              child: Align(
                                alignment: Alignment.topCenter,
                                child: Container(
                                  width: 10,
                                  height: 10,
                                  decoration: const BoxDecoration(
                                    color: AppTheme.accentCyan,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TimeRuler extends StatelessWidget {
  const _TimeRuler({required this.totalSec, required this.pps});
  final double totalSec;
  final double pps;

  @override
  Widget build(BuildContext context) {
    final seconds = totalSec.ceil();
    return SizedBox(
      height: 24,
      child: Stack(
        children: List.generate(seconds + 1, (s) {
          return Positioned(
            left: s * pps,
            top: 4,
            child: Row(
              children: [
                Container(width: 1, height: 8, color: AppTheme.textMuted),
                const SizedBox(width: 3),
                Text(
                  '${s}s',
                  style: const TextStyle(fontSize: 10, color: AppTheme.textMuted),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

class _TrackRow extends StatelessWidget {
  const _TrackRow({
    required this.track,
    required this.clips,
    required this.pps,
    required this.selectedClipId,
    required this.onSelectClip,
  });

  final TrackType track;
  final List<TimelineClip> clips;
  final double pps;
  final String? selectedClipId;
  final ValueChanged<String> onSelectClip;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 44,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppTheme.border, width: 0.6)),
      ),
      child: Stack(
        children: [
          Positioned(
            right: 8,
            top: 13,
            child: IgnorePointer(
              child: Text(
                track.label,
                style: TextStyle(
                  fontSize: 10,
                  color: AppTheme.textMuted.withValues(alpha: 0.55),
                ),
              ),
            ),
          ),
          ...clips.map((clip) {
            final isSelected = clip.id == selectedClipId;
            final width = (clip.durationSec * pps).clamp(28.0, 4000.0);
            final color = clip.isSilence ? AppTheme.danger : track.color;

            return Positioned(
              left: clip.startSec * pps,
              top: 5,
              width: width,
              height: 34,
              child: GestureDetector(
                onTap: () => onSelectClip(clip.id),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: isSelected ? 0.38 : 0.22),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isSelected ? Colors.white : color,
                      width: isSelected ? 1.8 : 1.0,
                    ),
                  ),
                  alignment: Alignment.centerRight,
                  child: Row(
                    children: [
                      if (clip.isSilence)
                        const Padding(
                          padding: EdgeInsets.only(left: 4),
                          child: Icon(Icons.volume_off, size: 12, color: AppTheme.danger),
                        ),
                      Expanded(
                        child: Text(
                          clip.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}

/// الشريط اللي بيوضح السكتات اللي اتلقت في الصوت فعلاً.
class _SilenceLane extends StatelessWidget {
  const _SilenceLane({required this.analysis, required this.pps});

  final SilenceAnalysis analysis;
  final double pps;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 26,
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppTheme.border, width: 0.6)),
      ),
      child: Stack(
        children: [
          Positioned(
            right: 8,
            top: 6,
            child: IgnorePointer(
              child: Text(
                'سكتات مكتشفة (${analysis.silences.length})',
                style: const TextStyle(fontSize: 10, color: AppTheme.danger),
              ),
            ),
          ),
          ...analysis.silences.map(
            (s) => Positioned(
              left: s.startSec * pps,
              top: 5,
              width: (s.durationSec * pps).clamp(4.0, 4000.0),
              height: 16,
              child: Container(
                decoration: BoxDecoration(
                  color: AppTheme.danger.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AudioStatusChip extends StatelessWidget {
  const _AudioStatusChip({required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final String label;
    final Color color;
    if (controller.isAnalyzing) {
      label = 'بحلل الصوت...';
      color = AppTheme.accentAmber;
    } else if (controller.analysis != null) {
      final a = controller.analysis!;
      label =
          'الصوت اتحلل: ${a.silences.length} سكتة / ${a.silenceDurationSec.toStringAsFixed(1)}ث';
      color = AppTheme.accentGreen;
    } else if (controller.analysisError != null) {
      label = 'تحليل الصوت مش متاح';
      color = AppTheme.danger;
    } else {
      label = 'الصوت لسه مااتحللش';
      color = AppTheme.textMuted;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(label, style: TextStyle(fontSize: 10.5, color: color)),
    );
  }
}
