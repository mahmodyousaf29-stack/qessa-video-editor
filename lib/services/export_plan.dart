import 'dart:convert';

/// One piece of the source video that survives the edit.
class ExportSegment {
  const ExportSegment({required this.sourceStartSec, required this.durationSec});

  final double sourceStartSec;
  final double durationSec;

  double get sourceEndSec => sourceStartSec + durationSec;

  Map<String, dynamic> toJson() => {
        'start': double.parse(sourceStartSec.toStringAsFixed(3)),
        'duration': double.parse(durationSec.toStringAsFixed(3)),
      };
}

/// What an export would actually produce: the ordered list of source ranges
/// that end up in the finished file.
///
/// Pure Dart (no Flutter import) so the same plan can be unit tested and driven
/// by a command line harness that runs a real ffmpeg.
class ExportPlan {
  const ExportPlan({
    required this.segments,
    required this.sourceName,
    required this.fps,
    required this.hasAudio,
  });

  final List<ExportSegment> segments;
  final String sourceName;
  final int fps;
  final bool hasAudio;

  bool get isEmpty => segments.isEmpty;

  double get totalDurationSec =>
      segments.fold(0.0, (sum, s) => sum + s.durationSec);

  /// Build a plan from [start, end) ranges of the source.
  factory ExportPlan.fromRanges(
    List<({double start, double end})> ranges, {
    required String sourceName,
    int fps = 30,
    bool hasAudio = true,
  }) {
    final segments = <ExportSegment>[];
    for (final r in ranges) {
      final duration = r.end - r.start;
      if (duration <= 0.01) continue;
      segments.add(ExportSegment(sourceStartSec: r.start, durationSec: duration));
    }
    return ExportPlan(
      segments: segments,
      sourceName: sourceName,
      fps: fps,
      hasAudio: hasAudio,
    );
  }

  /// ffmpeg arguments that cut and join exactly these segments.
  ///
  /// This is the real render path on Windows desktop. The browser build cannot
  /// run it (a Flutter web app has no process or file system access), so the web
  /// build hands the user this same command instead of pretending to encode.
  List<String> ffmpegArgs({
    required String inputPath,
    required String outputPath,
    String? videoCodec,
  }) {
    final args = <String>[
      '-y',
      '-hide_banner',
      '-i',
      inputPath,
      '-filter_complex',
      filterGraph(),
      '-map',
      '[vout]',
    ];
    if (hasAudio) {
      args.addAll(['-map', '[aout]']);
    }
    args.addAll([
      '-c:v',
      videoCodec ?? 'libx264',
      '-preset',
      'veryfast',
      '-crf',
      '20',
      '-pix_fmt',
      'yuv420p',
      '-r',
      '$fps',
      '-movflags',
      '+faststart',
    ]);
    if (hasAudio) {
      args.addAll(['-c:a', 'aac', '-b:a', '192k']);
    }
    args
      ..add('-progress')
      ..add('pipe:1')
      ..add('-nostats')
      ..add(outputPath);
    return args;
  }

  /// The trim/concat filter graph used by [ffmpegArgs].
  String filterGraph() {
    final parts = <String>[];
    for (var i = 0; i < segments.length; i++) {
      final s = segments[i];
      final start = s.sourceStartSec.toStringAsFixed(3);
      final end = s.sourceEndSec.toStringAsFixed(3);
      parts.add('[0:v]trim=start=$start:end=$end,setpts=PTS-STARTPTS[v$i]');
      if (hasAudio) {
        parts.add('[0:a]atrim=start=$start:end=$end,asetpts=PTS-STARTPTS[a$i]');
      }
    }
    final inputs = StringBuffer();
    for (var i = 0; i < segments.length; i++) {
      inputs.write('[v$i]');
      if (hasAudio) inputs.write('[a$i]');
    }
    parts.add(
      '${inputs}concat=n=${segments.length}:v=1:a=${hasAudio ? 1 : 0}[vout]'
      '${hasAudio ? '[aout]' : ''}',
    );
    return parts.join(';');
  }

  /// A copy-paste command line for the same render.
  String ffmpegCommandLine({required String inputPath, required String outputPath}) {
    final args = ffmpegArgs(inputPath: inputPath, outputPath: outputPath);
    return 'ffmpeg ${args.map(_shellQuote).join(' ')}';
  }

  /// Edit decision list: the honest, portable description of the edit.
  String toEdlJson({double? sourceDurationSec}) {
    return const JsonEncoder.withIndent('  ').convert({
      'format': 'qessa-edl',
      'version': 1,
      'source': sourceName,
      if (sourceDurationSec != null)
        'sourceDurationSec': double.parse(sourceDurationSec.toStringAsFixed(3)),
      'fps': fps,
      'hasAudio': hasAudio,
      'outputDurationSec': double.parse(totalDurationSec.toStringAsFixed(3)),
      'segments': segments.map((s) => s.toJson()).toList(),
      'ffmpegCommand': ffmpegCommandLine(
        inputPath: sourceName,
        outputPath: 'output.mp4',
      ),
    });
  }

  static String _shellQuote(String value) {
    if (value.isEmpty) return "''";
    if (RegExp(r'^[A-Za-z0-9_\-\./:=,\[\]\+]+$').hasMatch(value)) return value;
    return "'${value.replaceAll("'", "'\\''")}'";
  }
}
