import 'dart:convert';

import 'package:editfast_free/services/export_plan.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('plan keeps only the segments that survive the cut', () {
    final plan = ExportPlan.fromRanges(
      [
        (start: 0.0, end: 2.0),
        (start: 3.0, end: 6.0),
        (start: 7.0, end: 10.0),
      ],
      sourceName: 'clip.mp4',
      fps: 30,
    );

    expect(plan.segments.length, 3);
    expect(plan.totalDurationSec, closeTo(8.0, 0.001));
    expect(plan.hasAudio, isTrue);
  });

  test('ffmpeg arguments cut exactly those ranges and join them', () {
    final plan = ExportPlan.fromRanges(
      [
        (start: 0.0, end: 2.0),
        (start: 4.5, end: 7.25),
      ],
      sourceName: 'clip.mp4',
      fps: 30,
    );

    final args = plan.ffmpegArgs(
      inputPath: '/videos/clip.mp4',
      outputPath: '/videos/out.mp4',
    );

    expect(args.first, '-y');
    expect(args, contains('/videos/clip.mp4'));
    final graph = args[args.indexOf('-filter_complex') + 1];
    expect(graph, contains('[0:v]trim=start=0.000:end=2.000,setpts=(PTS-STARTPTS)'));
    expect(graph, contains('[0:v]trim=start=4.500:end=7.250,setpts=(PTS-STARTPTS)'));
    expect(graph, contains('[0:a]atrim=start=0.000:end=2.000,asetpts=PTS-STARTPTS[a0]'));
    expect(graph, contains('concat=n=2:v=1:a=1[cv][ca]'));
    expect(graph, contains('[cv]null[vout]'));
    expect(args.last, '/videos/out.mp4');
    expect(args, contains('-progress'));
  });

  test('a silent file exports video only, with no audio stream', () {
    final plan = ExportPlan.fromRanges(
      [
        (start: 0.0, end: 3.0),
      ],
      sourceName: 'mute.mp4',
      hasAudio: false,
    );

    final graph = plan.filterGraph();
    expect(graph, isNot(contains('atrim')));
    expect(graph, contains('[v0]null[vout]'));
    final args = plan.ffmpegArgs(
      inputPath: '/videos/mute.mp4',
      outputPath: '/videos/out.mp4',
    );
    expect(args, isNot(contains('[aout]')));
    expect(args, isNot(contains('-c:a')));
  });

  test('EDL carries the cut points and a ready ffmpeg command', () {
    final plan = ExportPlan.fromRanges(
      [
        (start: 0.0, end: 2.0),
        (start: 4.5, end: 7.25),
      ],
      sourceName: 'clip.mp4',
      fps: 30,
    );

    final edl = jsonDecode(plan.toEdlJson()) as Map<String, dynamic>;
    expect(edl['format'], 'qessa-edl');
    expect(edl['outputDurationSec'], closeTo(4.75, 0.001));
    final segments = edl['segments'] as List<dynamic>;
    expect(segments.length, 2);
    expect((segments[1] as Map<String, dynamic>)['start'], 4.5);
    expect(edl['ffmpegCommand'], contains('ffmpeg'));
    expect(edl['ffmpegCommand'], contains('concat=n=2'));
  });

  test('speed, reverse, transition and captions reach the ffmpeg graph', () {
    final plan = ExportPlan(
      segments: const [
        ExportSegment(sourceStartSec: 0, durationSec: 2, filter: 'سينمائي دافئ'),
        ExportSegment(sourceStartSec: 3, durationSec: 2, speed: 2, reversed: true),
      ],
      sourceName: 'clip.mp4',
      fps: 30,
      hasAudio: true,
      transition: 'fade',
      transitionSec: 0.5,
      captions: const [
        ExportCaption(startSec: 0.2, endSec: 1.8, text: 'أهلاً بيك'),
      ],
      fontPath: '/tmp/font.ttf',
      width: 720,
      height: 1280,
    );

    final graph = plan.filterGraph();
    expect(graph, contains('setpts=(PTS-STARTPTS)/2.0000'));
    expect(graph, contains('reverse'));
    expect(graph, contains('atempo=2.0000'));
    expect(graph, contains('areverse'));
    expect(graph, contains('eq=contrast=1.08'));
    expect(graph, contains('xfade=transition=fade:duration=0.500:offset=1.500'));
    expect(graph, contains('acrossfade=d=0.500'));
    expect(graph, contains('drawtext=fontfile=/tmp/font.ttf:text=أهلاً بيك'));
    expect(graph, contains('enable=between(t'));
    expect(graph, contains('0.200'));
    expect(graph, contains('1.800'));
    expect(graph, contains('scale=720:1280'));
    expect(plan.hasEffects, isTrue);
    // Two transitions of 0.5s between three pieces would shorten it; here one
    // join: 2s + 1s - 0.5s = 2.5s.
    expect(plan.totalDurationSec, closeTo(2.5, 0.001));
  });
}
