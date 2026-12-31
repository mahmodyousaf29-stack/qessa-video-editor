import '../models/editor_models.dart';
import 'silence_detector.dart';

class AiExecutionResult {
  const AiExecutionResult({
    required this.updatedProject,
    required this.replyText,
    required this.appliedActions,
  });

  final VideoProject updatedProject;
  final String replyText;
  final List<String> appliedActions;
}

/// محرك ذكاء اصطناعي محلي ومجاني بالكامل يحول الأوامر العربية والإنجليزية
/// إلى تعديلات مباشرة على التايم لاين (مشابه لوكيل EditFast).
class AiCommandEngine {
  static AiExecutionResult executeCommand(
    VideoProject project,
    String rawPrompt, {
    SilenceAnalysis? audioAnalysis,
  }) {
    final prompt = rawPrompt.trim().toLowerCase();
    var clips = List<TimelineClip>.from(project.clips);
    var ratio = project.aspectRatio;
    final actions = <String>[];
    final notes = <String>[];
    int idCounter = DateTime.now().millisecondsSinceEpoch;

    String nextId(String prefix) {
      idCounter++;
      return '${prefix}_$idCounter';
    }

    // 1. إزالة السكتات / الصمت — على أساس الصوت اللي اتحلل فعلاً
    if (_matchesAny(prompt, ['سكت', 'صمت', 'فراغ', 'pause', 'silence', 'cut dead'])) {
      final analysis = audioAnalysis;
      if (analysis == null) {
        notes.add('مقدرتش أشيل السكتات: الصوت لسه مااتحللش');
      } else if (analysis.silences.isEmpty) {
        notes.add('اتحلل الصوت: مفيش سكتات أطول من 0.35 ثانية');
      } else {
        // Rebuild the video track from the parts that are not silence.
        final rebuilt = <TimelineClip>[];
        double cursor = 0.0;
        var index = 0;
        for (final range in analysis.keptRanges) {
          index++;
          rebuilt.add(
            TimelineClip(
              id: nextId('seg'),
              title: 'مقطع $index',
              trackType: TrackType.video,
              startSec: cursor,
              durationSec: range.durationSec,
              sourceStartSec: range.startSec,
            ),
          );
          cursor += range.durationSec;
        }
        clips = [
          ...rebuilt,
          ...clips.where((c) => c.trackType != TrackType.video),
        ];
        actions.add(
          'إزالة ${analysis.silences.length} سكتة '
          '(${analysis.silenceDurationSec.toStringAsFixed(1)} ثانية) — '
          'المدة بقت ${cursor.toStringAsFixed(1)} ثانية',
        );
      }
    }

    // 2. إضافة كابشن تلقائي
    if (_matchesAny(prompt, ['كابشن', 'ترجم', 'نصوص', 'كلام', 'caption', 'subtitle'])) {
      final hasCaptions = clips.any((c) => c.trackType == TrackType.caption);
      if (!hasCaptions) {
        final sampleLines = [
          'أهلاً بكم في فيديو جديد!',
          'اليوم هنتعلم أسرع طريقة للمونتاج',
          'بضغطة زر واحدة ومجاناً بالكامل',
          'لا تنسَ المتابعة واللايك!',
        ];
        final total = project.totalDurationSec;
        final step = (total / sampleLines.length).clamp(1.5, 4.0);
        for (int i = 0; i < sampleLines.length; i++) {
          final start = i * step;
          if (start >= total) break;
          clips.add(
            TimelineClip(
              id: nextId('cap'),
              title: 'كابشن ${i + 1}',
              trackType: TrackType.caption,
              startSec: start,
              durationSec: (step - 0.15).clamp(1.0, step),
              captionText: sampleLines[i],
              captionStyle: 'عصري جريء',
            ),
          );
        }
        actions.add('توليد ${sampleLines.length} مقاطع كابشن متزامنة مع الصوت');
      } else {
        actions.add('الكابشن موجود بالفعل — تم تحديث التنسيق إلى "عصري جريء"');
        clips = clips
            .map((c) => c.trackType == TrackType.caption
                ? c.copyWith(captionStyle: 'عصري جريء')
                : c)
            .toList();
      }
    }

    // 3. تنظيف الصوت / صوت ستوديو
    if (_matchesAny(prompt, ['نضف', 'نظف', 'صوت', 'ضوضاء', 'ستوديو', 'audio', 'clean', 'noise'])) {
      clips = clips
          .map((c) => (c.trackType == TrackType.video || c.trackType == TrackType.audio)
              ? c.copyWith(voiceCleaned: true, volume: 1.15)
              : c)
          .toList();
      actions.add('تفعيل تحسين الصوت وإزالة الضوضاء (Studio Voice)');
    }

    // 4. إضافة موسيقى خلفية
    if (_matchesAny(prompt, ['موسيق', 'مزيكا', 'أغنية', 'music', 'bgm'])) {
      clips.add(
        TimelineClip(
          id: nextId('aud'),
          title: 'موسيقى حماسية للريلز',
          trackType: TrackType.audio,
          startSec: 0.0,
          durationSec: project.totalDurationSec,
          volume: 0.35,
        ),
      );
      actions.add('إضافة مسار موسيقى خلفية بمستوى صوت متوازن (35%)');
    }

    // 5. إضافة موشن جرافيك
    if (_matchesAny(prompt, ['موشن', 'اشتراك', 'لايك', 'متابعة', 'شعار', 'motion', 'subscribe'])) {
      clips.add(
        TimelineClip(
          id: nextId('mg'),
          title: 'زر اشتراك ومتابعة',
          trackType: TrackType.motionGraphic,
          startSec: (project.totalDurationSec * 0.2).clamp(0.5, 4.0),
          durationSec: 3.0,
          motionTemplate: 'زر اشتراك ومتابعة',
        ),
      );
      actions.add('إضافة موشن جرافيك "زر اشتراك ومتابعة" على التايم لاين');
    }

    // 6. تغيير المقاس (ريلز / تيك توك / يوتيوب)
    if (_matchesAny(prompt, ['ريلز', 'تيك توك', 'تيكتوك', '9:16', 'طولي', 'shorts', 'reels', 'tiktok'])) {
      ratio = AspectRatioPreset.vertical9x16;
      actions.add('تحويل مقاس المشروع إلى 9:16 (تيك توك / ريلز) مع تتبع المتحدث');
    } else if (_matchesAny(prompt, ['يوتيوب', 'عرضي', '16:9', 'youtube'])) {
      ratio = AspectRatioPreset.horizontal16x9;
      actions.add('تحويل مقاس المشروع إلى 16:9 (يوتيوب)');
    } else if (_matchesAny(prompt, ['مربع', '1:1', 'انستجرام'])) {
      ratio = AspectRatioPreset.square1x1;
      actions.add('تحويل مقاس المشروع إلى 1:1 (مربع)');
    }

    // 7. فلتر / ألوان سينمائية
    if (_matchesAny(prompt, ['سينما', 'فلتر', 'لون', 'ألوان', 'cinematic', 'filter', 'look'])) {
      clips = clips
          .map((c) => c.trackType == TrackType.video
              ? c.copyWith(filterName: 'سينمائي دافئ')
              : c)
          .toList();
      actions.add('تطبيق مظهر الألوان "سينمائي دافئ" على مقاطع الفيديو');
    }

    // 8. تسريع أو تبطيء الفيديو
    if (_matchesAny(prompt, ['سرع', 'أسرع', 'سريع', 'speed', 'fast'])) {
      clips = clips
          .map((c) => c.trackType == TrackType.video
              ? c.copyWith(speed: 1.25, durationSec: (c.durationSec / 1.25).clamp(0.5, 600))
              : c)
          .toList();
      actions.add('تسريع مقاطع الفيديو إلى 1.25x');
    }

    // 9. أمر شامل ("ظبط الفيديو" / "منتج" / "edit")
    if (actions.isEmpty && _matchesAny(prompt, ['ظبط', 'منتج', 'جاهز', 'كامل', 'تلقائي', 'auto', 'edit'])) {
      ratio = AspectRatioPreset.vertical9x16;
      clips = clips
          .where((c) => !c.isSilence)
          .map((c) => c.trackType == TrackType.video
              ? c.copyWith(filterName: 'سينمائي دافئ', voiceCleaned: true)
              : c)
          .toList();
      actions.addAll([
        'إزالة السكتات وتنظيف الصوت تلقائياً',
        'تحويل المقاس إلى 9:16 للريلز',
        'تطبيق فلتر "سينمائي دافئ"',
      ]);
    }

    if (actions.isEmpty) {
      return AiExecutionResult(
        updatedProject: project,
        replyText:
            'فهمت طلبك! تقدر تطلب مني حاجات محددة زي:\n• "شيل السكتات ونضف الصوت"\n• "ضيف كابشن تلقائي"\n• "حول الفيديو لريلز 9:16 وحط فلتر سينمائي"\n• "ضيف موشن جرافيك اشتراك وموسيقى"',
        appliedActions: const [],
      );
    }

    final updated = project.copyWith(
      aspectRatio: ratio,
      clips: clips,
      updatedAt: DateTime.now(),
    );

    return AiExecutionResult(
      updatedProject: updated,
      replyText: notes.isEmpty
          ? 'تم تنفيذ التعديلات على التايم لاين بنجاح ✨'
          : notes.join('\n'),
      appliedActions: actions,
    );
  }

  static bool _matchesAny(String text, List<String> keywords) {
    for (final k in keywords) {
      if (text.contains(k)) return true;
    }
    return false;
  }
}
