import 'package:editfast_free/main.dart';
import 'package:editfast_free/models/editor_models.dart';
import 'package:editfast_free/services/ai_command_engine.dart';
import 'package:editfast_free/services/silence_detector.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('remove-silence command cuts exactly the analysed pauses', () {
    final project = VideoProject(
      id: 'p1',
      title: 'test',
      aspectRatio: AspectRatioPreset.vertical9x16,
      updatedAt: DateTime(2026),
      clips: const [
        TimelineClip(
          id: 'v1',
          title: 'source',
          trackType: TrackType.video,
          startSec: 0,
          durationSec: 10,
        ),
      ],
    );

    const analysis = SilenceAnalysis(
      silences: [
        SilenceRange(startSec: 2, endSec: 3),
        SilenceRange(startSec: 6, endSec: 7),
      ],
      totalDurationSec: 10,
      thresholdDb: -40,
      windowSec: 0.02,
    );

    final result = AiCommandEngine.executeCommand(
      project,
      'شيل السكتات',
      audioAnalysis: analysis,
    );

    final videoClips = result.updatedProject.clips
        .where((c) => c.trackType == TrackType.video)
        .toList();
    expect(videoClips.length, 3);
    expect(result.appliedActions, isNotEmpty);

    // The three surviving pieces keep their place in the source file.
    expect(videoClips[0].sourceStartSec, 0);
    expect(videoClips[0].durationSec, 2);
    expect(videoClips[1].sourceStartSec, 3);
    expect(videoClips[1].durationSec, 3);
    expect(videoClips[2].sourceStartSec, 7);
    expect(videoClips[2].durationSec, 3);

    // ...and the timeline is ripple-deleted, so total time is now 8s.
    expect(result.updatedProject.totalDurationSec, closeTo(8, 0.001));
    expect(videoClips[1].startSec, 2);
    expect(videoClips[2].startSec, 5);
  });

  test('without an analysis the command says so instead of guessing', () {
    final project = VideoProject(
      id: 'p1',
      title: 'test',
      aspectRatio: AspectRatioPreset.vertical9x16,
      updatedAt: DateTime(2026),
      clips: const [
        TimelineClip(
          id: 'v1',
          title: 'source',
          trackType: TrackType.video,
          startSec: 0,
          durationSec: 10,
        ),
      ],
    );

    final result = AiCommandEngine.executeCommand(project, 'شيل السكتات');
    expect(result.appliedActions, isEmpty);
    expect(result.updatedProject.clips.length, 1);
  });

  testWidgets('the app boots and opens the editor', (WidgetTester tester) async {
    await tester.pumpWidget(const EditFastFreeApp());
    expect(find.text('قصة'), findsOneWidget);
    expect(find.text('استورد فيديو من جهازك'), findsOneWidget);

    await tester.tap(find.text('جرّب المشروع التجريبي'));
    await tester.pumpAndSettle();

    expect(find.text('مساعد قصة الذكي'), findsOneWidget);
  });
}
