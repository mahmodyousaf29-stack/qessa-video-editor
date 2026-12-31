import 'dart:convert';

/// One piece of the source video that survives the edit.
class ExportSegment {
  const ExportSegment({
    required this.sourceStartSec,
    required this.durationSec,
    this.speed = 1.0,
    this.reversed = false,
    this.filter = 'none',
  });

  final double sourceStartSec;
  final double durationSec;

  /// 1.0 = normal, 2.0 = twice as fast, 0.5 = half speed.
  final double speed;

  /// Play this piece backwards.
  final bool reversed;

  /// Colour preset name (see [ExportPlan.filterChain]).
  final String filter;

  double get sourceEndSec => sourceStartSec + durationSec;

  /// Length on the finished timeline once speed is applied.
  double get outputDurationSec => durationSec / speed;

  Map<String, dynamic> toJson() => {
        'start': double.parse(sourceStartSec.toStringAsFixed(3)),
        'duration': double.parse(durationSec.toStringAsFixed(3)),
        'speed': speed,
        'reversed': reversed,
        'filter': filter,
      };
}

/// One caption line placed on the finished timeline.
class ExportCaption {
  const ExportCaption({
    required this.startSec,
    required this.endSec,
    required this.text,
  });

  final double startSec;
  final double endSec;
  final String text;

  Map<String, dynamic> toJson() => {
        'start': double.parse(startSec.toStringAsFixed(3)),
        'end': double.parse(endSec.toStringAsFixed(3)),
        'text': text,
      };
}

/// What an export would actually produce: the ordered list of source ranges,
/// the effects applied to them, and the captions burned on top.
///
/// Pure Dart (no Flutter import) so the same plan can be unit tested and driven
/// by a command line harness that runs a real ffmpeg.
class ExportPlan {
  const ExportPlan({
    required this.segments,
    required this.sourceName,
    required this.fps,
    required this.hasAudio,
    this.transition = 'none',
    this.transitionSec = 0.4,
    this.captions = const [],
    this.fontPath,
    this.width = 0,
    this.height = 0,
    this.crf = 20,
    this.preset = 'veryfast',
  });

  final List<ExportSegment> segments;
  final String sourceName;
  final int fps;
  final bool hasAudio;

  /// 'none' or an ffmpeg xfade transition name such as 'fade' or 'wipeleft'.
  final String transition;
  final double transitionSec;
  final List<ExportCaption> captions;

  /// A TTF with Arabic glyphs, needed to burn captions in.
  final String? fontPath;

  /// 0 means "keep the source resolution".
  final int width;
  final int height;
  final int crf;
  final String preset;

  bool get isEmpty => segments.isEmpty;

  bool get hasEffects =>
      transition != 'none' ||
      captions.isNotEmpty ||
      segments.any((s) => s.speed != 1.0 || s.reversed || s.filter != 'none');

  /// Transitions overlap the pieces, so the finished file is shorter than the
  /// sum of the segments.
  double get totalDurationSec {
    final raw = segments.fold(0.0, (sum, s) => sum + s.outputDurationSec);
    if (segments.length < 2 || transition == 'none' || !hasAudio) return raw;
    final overlap = transitionSec * (segments.length - 1);
    final result = raw - overlap;
    return result > 0 ? result : raw;
  }

  factory ExportPlan.fromRanges(
    List<({double start, double end})> ranges, {
    required String sourceName,
    int fps = 30,
    bool hasAudio = true,
    double speed = 1.0,
    bool reversed = false,
    String filter = 'none',
    String transition = 'none',
    double transitionSec = 0.4,
    List<ExportCaption> captions = const [],
    String? fontPath,
    int width = 0,
    int height = 0,
    int crf = 20,
  }) {
    final segments = <ExportSegment>[];
    for (final r in ranges) {
      final duration = r.end - r.start;
      if (duration <= 0.01) continue;
      segments.add(
        ExportSegment(
          sourceStartSec: r.start,
          durationSec: duration,
          speed: speed,
          reversed: reversed,
          filter: filter,
        ),
      );
    }
    return ExportPlan(
      segments: segments,
      sourceName: sourceName,
      fps: fps,
      hasAudio: hasAudio,
      transition: transition,
      transitionSec: transitionSec,
      captions: captions,
      fontPath: fontPath,
      width: width,
      height: height,
      crf: crf,
    );
  }

  // ---- ffmpeg ------------------------------------------------------------

  /// ffmpeg arguments that render exactly this edit.
  List<String> ffmpegArgs({
    required String inputPath,
    required String outputPath,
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
      'libx264',
      '-preset',
      preset,
      '-crf',
      '$crf',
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

  /// The whole filter graph: cut, speed, reverse, colour, transitions,
  /// captions, then the output scale.
  String filterGraph() {
    final parts = <String>[];

    for (var i = 0; i < segments.length; i++) {
      final s = segments[i];
      final start = s.sourceStartSec.toStringAsFixed(3);
      final end = s.sourceEndSec.toStringAsFixed(3);

      var vChain = 'trim=start=$start:end=$end,setpts=(PTS-STARTPTS)';
      if (s.speed != 1.0) {
        vChain += '/${s.speed.toStringAsFixed(4)}';
      }
      if (s.reversed) {
        vChain += ',reverse,setpts=PTS-STARTPTS';
      }
      vChain += ',fps=$fps,setsar=1';
      final colour = filterChain(s.filter);
      if (colour.isNotEmpty) {
        vChain += ',$colour';
      }
      parts.add('[0:v]$vChain[v$i]');

      if (hasAudio) {
        var aChain = 'atrim=start=$start:end=$end,asetpts=PTS-STARTPTS';
        if (s.speed != 1.0) {
          aChain += ',atempo=${s.speed.clamp(0.25, 4.0).toStringAsFixed(4)}';
        }
        if (s.reversed) {
          aChain += ',areverse';
        }
        parts.add('[0:a]$aChain[a$i]');
      }
    }

    // Join the pieces, with or without cross transitions.
    String videoOut;
    String? audioOut;
    final canCross = hasAudio && segments.length > 1 && transition != 'none';
    if (canCross) {
      var vPrev = 'v0';
      var aPrev = 'a0';
      var elapsed = segments[0].outputDurationSec;
      for (var i = 1; i < segments.length; i++) {
        final d = transitionSec;
        final offset = (elapsed - d).clamp(0.0, double.infinity);
        parts.add(
          '[$vPrev][v$i]xfade=transition=$transition:duration=${d.toStringAsFixed(3)}'
          ':offset=${offset.toStringAsFixed(3)}[xv$i]',
        );
        parts.add(
          '[$aPrev][a$i]acrossfade=d=${d.toStringAsFixed(3)}:c1=tri:c2=tri[xa$i]',
        );
        vPrev = 'xv$i';
        aPrev = 'xa$i';
        elapsed = elapsed + segments[i].outputDurationSec - d;
      }
      videoOut = vPrev;
      audioOut = aPrev;
    } else if (segments.length > 1) {
      final inputs = StringBuffer();
      for (var i = 0; i < segments.length; i++) {
        inputs.write('[v$i]');
        if (hasAudio) inputs.write('[a$i]');
      }
      parts.add(
        '${inputs}concat=n=${segments.length}:v=1:a=${hasAudio ? 1 : 0}[cv]'
        '${hasAudio ? '[ca]' : ''}',
      );
      videoOut = 'cv';
      audioOut = hasAudio ? 'ca' : null;
    } else {
      videoOut = 'v0';
      audioOut = hasAudio ? 'a0' : null;
    }

    // Captions, burned on the finished timeline. They are drawn before the
    // output scale so they sit on the picture, not in the letterbox.
    var finalVideo = videoOut;
    final usable = captions.where((c) => c.text.trim().isNotEmpty && fontPath != null);
    if (usable.isNotEmpty) {
      var current = videoOut;
      var index = 0;
      for (final c in usable) {
        final next = 'cap$index';
        parts.add('[$current]${_drawText(c)}[$next]');
        current = next;
        index++;
      }
      finalVideo = current;
    }

    // Output scale (quality choice), then the named outputs.
    final scale = _scaleChain();
    if (scale.isNotEmpty) {
      parts.add('[$finalVideo]$scale[vout]');
    } else {
      parts.add('[$finalVideo]null[vout]');
    }
    if (audioOut != null) {
      parts.add('[$audioOut]anull[aout]');
    }
    return parts.join(';');
  }

  String _scaleChain() {
    if (width <= 0 || height <= 0) return '';
    return 'scale=$width:$height:force_original_aspect_ratio=decrease,'
        'pad=$width:$height:(ow-iw)/2:(oh-ih)/2,setsar=1';
  }

  String _drawText(ExportCaption c) {
    final text = _escapeText(c.text);
    final start = c.startSec.toStringAsFixed(3);
    final end = c.endSec.toStringAsFixed(3);
    // Slides up into place over the first 0.35s, then holds.
    final rise = 'if(lt(t-$start\\,0.35)\\,h-70-((t-$start)/0.35)*45\\,h-115)';
    return 'drawtext=fontfile=${_escapePath(fontPath!)}'
        ':text=$text'
        ':fontcolor=white:fontsize=34'
        ':borderw=3:bordercolor=black@0.85'
        ':box=1:boxcolor=black@0.45:boxborderw=14'
        ':x=(w-text_w)/2:y=$rise'
        ':enable=between(t\\,$start\\,$end)';
  }

  /// Maps the app's preset names to ffmpeg filters.
  static String filterChain(String filter) {
    switch (filter) {
      case 'سينمائي دافئ':
        return 'eq=contrast=1.08:saturation=1.12:gamma=0.98,'
            'colorbalance=rs=0.06:gs=0.02:bs=-0.05';
      case 'نيون سايبر':
        return 'eq=contrast=1.15:saturation=1.35,'
            'colorbalance=rs=-0.05:bs=0.12';
      case 'أبيض وأسود كلاسيك':
        return 'hue=s=0,eq=contrast=1.12:brightness=-0.02';
      case 'ضبابية الخلفية':
        return 'eq=brightness=0.03:saturation=1.05';
      case 'توهج ريلز':
        return 'eq=contrast=1.1:brightness=0.05:saturation=1.25';
      default:
        return '';
    }
  }

  static String _escapeText(String text) {
    return text
        .replaceAll('\\', '\\\\')
        .replaceAll("'", "\u2019")
        .replaceAll(':', '\\:')
        .replaceAll('%', '\\%')
        .replaceAll('\n', ' ');
  }

  static String _escapePath(String path) {
    return path.replaceAll('\\', '/').replaceAll(':', '\\:');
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
      'version': 2,
      'source': sourceName,
      if (sourceDurationSec != null)
        'sourceDurationSec': double.parse(sourceDurationSec.toStringAsFixed(3)),
      'fps': fps,
      'hasAudio': hasAudio,
      'transition': transition,
      'transitionSec': transitionSec,
      'outputDurationSec': double.parse(totalDurationSec.toStringAsFixed(3)),
      'segments': segments.map((s) => s.toJson()).toList(),
      'captions': captions.map((c) => c.toJson()).toList(),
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
