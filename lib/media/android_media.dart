import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'decoded_audio.dart';

/// The Android side of the media work: MediaExtractor + MediaCodec decode the
/// audio track, MediaExtractor + MediaMuxer cut the video. Implemented in
/// android/app/src/main/kotlin/.../QessaMediaPlugin.kt. Windows never calls this.
const MethodChannel _channel = MethodChannel('qessa/media');

/// Converts little-endian 16-bit PCM into the float samples the analyser wants.
/// Pure and tested, because it is the one piece of the Android path that can be
/// checked without a phone.
Float32List pcm16ToFloat32(Uint8List bytes) {
  final usable = bytes.lengthInBytes - (bytes.lengthInBytes % 2);
  final samples = Float32List(usable ~/ 2);
  final view = ByteData.sublistView(bytes, 0, usable);
  for (var i = 0; i < samples.length; i++) {
    samples[i] = view.getInt16(i * 2, Endian.little) / 32768.0;
  }
  return samples;
}

class AndroidCutResult {
  const AndroidCutResult({required this.path, required this.uri});

  final String path;
  final String uri;
}

/// Decodes the file's audio track to mono float samples on the phone.
Future<DecodedAudio> decodeAudioOnAndroid(String path) async {
  final Map<String, dynamic>? result;
  try {
    result = await _channel.invokeMapMethod<String, dynamic>(
      'decodeAudioPcm',
      <String, dynamic>{'path': path},
    );
  } on PlatformException catch (e) {
    throw AudioDecodeException(e.message ?? 'تحليل الصوت فشل على الموبايل.');
  } on MissingPluginException {
    throw const AudioDecodeException('مسار الصوت على أندرويد مش متسجل في النسخة دي.');
  }

  if (result == null) {
    throw const AudioDecodeException('الصوت اتفك بس مفيش نتيجة راجعة.');
  }
  final bytes = result['bytes'] as Uint8List?;
  final rate = (result['sampleRate'] as num?)?.round() ?? 44100;
  if (bytes == null || bytes.isEmpty) {
    throw const AudioDecodeException('الملف مالوش مسار صوت.');
  }
  return DecodedAudio(samples: pcm16ToFloat32(bytes), sampleRate: rate);
}

/// Cuts the source into [segments] with Android's MediaMuxer (no re-encode) and
/// saves the result to Movies/Qessa on Android 10+.
Future<AndroidCutResult> cutOnAndroid({
  required String path,
  required List<({double startSec, double endSec})> segments,
  required String fileName,
}) async {
  final payload = segments
      .map((s) => <String, dynamic>{
            'startMs': (s.startSec * 1000).round(),
            'endMs': (s.endSec * 1000).round(),
          })
      .toList();

  final Map<String, dynamic>? result;
  try {
    result = await _channel.invokeMapMethod<String, dynamic>(
      'cutSegments',
      <String, dynamic>{
        'path': path,
        'segments': payload,
        'name': fileName,
      },
    );
  } on PlatformException catch (e) {
    throw AudioDecodeException(e.message ?? 'التصدير فشل على الموبايل.');
  } on MissingPluginException {
    throw const AudioDecodeException('مسار التصدير على أندرويد مش متسجل في النسخة دي.');
  }

  final savedPath = result?['path'] as String? ?? '';
  return AndroidCutResult(
    path: savedPath,
    uri: result?['uri'] as String? ?? '',
  );
}
