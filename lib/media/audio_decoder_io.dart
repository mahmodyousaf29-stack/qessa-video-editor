import 'dart:io';
import 'dart:typed_data';

import 'android_media.dart';
import '../services/ffmpeg_locator.dart';
import 'decoded_audio.dart';
import 'loaded_media.dart';

export 'decoded_audio.dart';

/// Desktop path: ffmpeg decodes the audio track to mono PCM, which the shared
/// Dart analyser then reads. No ffmpeg on the machine means no analysis - we
/// say so instead of guessing.
Future<DecodedAudio> decodeAudioFromMedia(LoadedMedia media) async {
  final path = media.filePath;
  if (path == null || path.isEmpty) {
    throw const AudioDecodeException('مسار الفيديو مش موجود.');
  }

  // Android has no ffmpeg: use its own decoder instead.
  if (Platform.isAndroid) {
    return decodeAudioOnAndroid(path);
  }

  const sampleRate = 16000;
  ProcessResult result;
  try {
    result = await Process.run(
      resolveFfmpeg(),
      <String>[
        '-v',
        'error',
        '-i',
        path,
        '-vn',
        '-ac',
        '1',
        '-ar',
        '$sampleRate',
        '-f',
        'f32le',
        '-',
      ],
      stdoutEncoding: null,
      stderrEncoding: null,
    );
  } on ProcessException {
    throw const AudioDecodeException(
      'تحليل الصوت على الكمبيوتر محتاج ffmpeg متثبت وموجود على PATH. '
      'ثبّته (ffmpeg.org) وأعد المحاولة.',
    );
  }

  if (result.exitCode != 0) {
    final stderrText = String.fromCharCodes(result.stderr as List<int>).trim();
    final short = stderrText.length > 300
        ? '${stderrText.substring(0, 300)}…'
        : stderrText;
    throw AudioDecodeException(
      'الملف ده مالوش صوت أو ffmpeg مقدرش يقراه. $short',
    );
  }

  final raw = result.stdout as List<int>;
  if (raw.isEmpty) {
    throw const AudioDecodeException('الملف مالوش مسار صوت، فمفيش سكتات تتحلل.');
  }
  final bytes = Uint8List.fromList(raw);
  final samples = Float32List.view(
    bytes.buffer,
    bytes.offsetInBytes,
    bytes.lengthInBytes ~/ 4,
  );
  return DecodedAudio(samples: samples, sampleRate: sampleRate);
}
