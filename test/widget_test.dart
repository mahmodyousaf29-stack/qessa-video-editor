import 'package:flutter_test/flutter_test.dart';
import 'package:editfast_free/main.dart';
import 'package:editfast_free/models/editor_models.dart';
import 'package:editfast_free/state/editor_controller.dart';

void main() {
  test('AI command engine removes silence and adds captions', () {
    final controller = EditorController();
    final demo = controller.projects.first;
    controller.openProject(demo);

    final initialSilences =
        controller.activeProject!.clips.where((c) => c.isSilence).length;
    expect(initialSilences, 1);

    controller.sendAiCommand('شيل السكتات');
    final afterSilences =
        controller.activeProject!.clips.where((c) => c.isSilence).length;
    expect(afterSilences, 0);

    controller.sendAiCommand('ضيف كابشن تلقائي');
    final captions = controller.activeProject!.clips
        .where((c) => c.trackType == TrackType.caption)
        .length;
    expect(captions, greaterThan(0));

    controller.undo();
    expect(
      controller.activeProject!.clips
          .where((c) => c.trackType == TrackType.caption)
          .length,
      0,
    );
    controller.dispose();
  });

  testWidgets('EditFastFreeApp renders HomeScreen and opens EditorScreen',
      (WidgetTester tester) async {
    await tester.pumpWidget(const EditFastFreeApp());
    expect(find.text('قصة'), findsOneWidget);
    expect(find.text('مشروع جديد'), findsOneWidget);

    await tester.tap(find.text('جرّب المشروع التجريبي'));
    await tester.pumpAndSettle();

    expect(find.text('تصدير'), findsOneWidget);
    expect(find.text('مساعد قصة الذكي'), findsOneWidget);
  });
}
