import 'package:material_ui/material_ui.dart';
import 'package:video_player/video_player.dart';

import '../models/editor_models.dart';
import '../state/editor_controller.dart';
import '../theme/app_theme.dart';

class PreviewCanvas extends StatelessWidget {
  const PreviewCanvas({super.key, required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final project = controller.activeProject;
    if (project == null) return const SizedBox.shrink();

    final t = controller.currentTimeSec;
    TimelineClip? activeVideo;
    TimelineClip? activeCaption;
    TimelineClip? activeMotion;

    for (final clip in project.clips) {
      if (t >= clip.startSec && t <= clip.endSec) {
        if (clip.trackType == TrackType.video) activeVideo ??= clip;
        if (clip.trackType == TrackType.caption) activeCaption ??= clip;
        if (clip.trackType == TrackType.motionGraphic) activeMotion ??= clip;
      }
    }

    return Column(
      children: [
        Expanded(
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.bgDark,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Center(
              child: AspectRatio(
                aspectRatio: project.aspectRatio.ratio,
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.border, width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.primary.withValues(alpha: 0.15),
                        blurRadius: 24,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(11),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        if (controller.hasVideo)
                          _VideoSurface(controller: controller)
                        else
                          _Placeholder(controller: controller, clip: activeVideo),

                        // لون الفلتر
                        if (activeVideo?.filterName != null)
                          IgnorePointer(
                            child: Container(
                              color: _filterTint(activeVideo!.filterName!)
                                  .withValues(alpha: 0.16),
                            ),
                          ),

                        // شارة المقاس
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Container(
                            padding:
                                const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.55),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              project.aspectRatio.label,
                              style: const TextStyle(fontSize: 11, color: Colors.white70),
                            ),
                          ),
                        ),

                        // الموشن جرافيك النشط
                        if (activeMotion != null)
                          Positioned(
                            top: 38,
                            left: 12,
                            right: 12,
                            child: Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(
                                    colors: [AppTheme.primary, AppTheme.accentPink],
                                  ),
                                  borderRadius: BorderRadius.circular(20),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withValues(alpha: 0.4),
                                      blurRadius: 8,
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.notifications_active,
                                        size: 14, color: Colors.white),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        activeMotion.motionTemplate ??
                                            activeMotion.title,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),

                        // الكابشن النشط
                        if (activeCaption != null)
                          Positioned(
                            bottom: 18,
                            left: 10,
                            right: 10,
                            child: Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 12, vertical: 6),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.78),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: AppTheme.accentAmber.withValues(alpha: 0.8),
                                    width: 1.2,
                                  ),
                                ),
                                child: Text(
                                  activeCaption.captionText ?? activeCaption.title,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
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
        ),
        const SizedBox(height: 8),
        // شريط التحكم بالتشغيل
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: AppTheme.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.border),
          ),
          child: Row(
            children: [
              IconButton(
                onPressed: () => controller.seek(0),
                icon: const Icon(Icons.skip_next_rounded, size: 20),
                tooltip: 'البداية',
                visualDensity: VisualDensity.compact,
              ),
              IconButton.filled(
                onPressed: controller.togglePlay,
                style: IconButton.styleFrom(backgroundColor: AppTheme.primary),
                icon: Icon(
                  controller.isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  color: Colors.white,
                ),
                tooltip: controller.isPlaying ? 'إيقاف مؤقت' : 'تشغيل',
              ),
              const SizedBox(width: 10),
              Text(
                '${_formatSec(t)} / ${_formatSec(project.totalDurationSec)}',
                style: const TextStyle(
                  fontFeatures: [FontFeature.tabularFigures()],
                  fontSize: 12,
                  color: AppTheme.textSecondary,
                ),
              ),
              const Spacer(),
              DropdownButtonHideUnderline(
                child: DropdownButton<AspectRatioPreset>(
                  value: project.aspectRatio,
                  dropdownColor: AppTheme.card,
                  isDense: true,
                  style: const TextStyle(fontSize: 12, color: AppTheme.textPrimary),
                  items: AspectRatioPreset.values
                      .map((r) => DropdownMenuItem(
                            value: r,
                            child: Text('${r.label} (${r.description})'),
                          ))
                      .toList(),
                  onChanged: (val) {
                    if (val != null) controller.setAspectRatio(val);
                  },
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Color _filterTint(String filterName) {
    switch (filterName) {
      case 'سينمائي دافئ':
        return const Color(0xFFF59E0B);
      case 'نيون سايبر':
        return const Color(0xFF00D2FF);
      case 'أبيض وأسود كلاسيك':
        return const Color(0xFF9CA3AF);
      default:
        return const Color(0xFF7C5CFF);
    }
  }

  String _formatSec(double sec) {
    final total = sec.floor();
    final mins = (total ~/ 60).toString().padLeft(2, '0');
    final secs = (total % 60).toString().padLeft(2, '0');
    final tenths = ((sec - total) * 10).floor();
    return '$mins:$secs.$tenths';
  }
}

/// The real thing: frames from the imported file.
class _VideoSurface extends StatelessWidget {
  const _VideoSurface({required this.controller});

  final EditorController controller;

  @override
  Widget build(BuildContext context) {
    final player = controller.videoPlayer!;
    final size = player.value.size;
    final width = size.width > 0 ? size.width : 16.0;
    final height = size.height > 0 ? size.height : 9.0;

    return ColoredBox(
      color: Colors.black,
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: width,
          height: height,
          child: VideoPlayer(player),
        ),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.controller, this.clip});

  final EditorController controller;
  final TimelineClip? clip;

  @override
  Widget build(BuildContext context) {
    final hasMediaError = controller.mediaError != null;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF1E1B4B), Color(0xFF0F172A)],
        ),
      ),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                hasMediaError ? Icons.error_outline : Icons.videocam_off_rounded,
                size: 40,
                color: Colors.white.withValues(alpha: 0.8),
              ),
              const SizedBox(height: 10),
              Text(
                hasMediaError
                    ? controller.mediaError!
                    : 'مفيش فيديو في المشروع ده — استورد فيديو من جهازك.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12.5,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: controller.importVideo,
                icon: const Icon(Icons.video_file_rounded, size: 16),
                label: const Text('استيراد فيديو', style: TextStyle(fontSize: 12)),
              ),
              if (clip != null) ...[
                const SizedBox(height: 8),
                Text(
                  'المقطع التجريبي: ${clip!.title}',
                  style: const TextStyle(fontSize: 11, color: Colors.white54),
                ),
              ],
            ],
            ),
          ),
        ),
      ),
    );
  }
}
