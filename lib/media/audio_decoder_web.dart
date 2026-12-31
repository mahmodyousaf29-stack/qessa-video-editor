import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'decoded_audio.dart';
import 'loaded_media.dart';

export 'decoded_audio.dart';

/// Decodes the file's audio track with the browser's own Web Audio decoder -
/// the same decoder that plays the file, so what we analyse is what you hear.
Future<DecodedAudio> decodeAudioFromMedia(LoadedMedia media) async {
  final bytes = media.bytes;
  if (bytes == null || bytes.isEmpty) {
    throw const AudioDecodeException('الملف مش متحمّل في الذاكرة، جرّب تستورد الفيديو تاني.');
  }

  final web.AudioContext context;
  try {
    context = web.AudioContext();
  } catch (e) {
    throw AudioDecodeException('المتصفح مش سامح بفك تشفير الصوت: $e');
  }

  try {
    final audioBuffer = await context
        .decodeAudioData(bytes.buffer.toJS)
        .toDart;
    final channels = audioBuffer.numberOfChannels;
    final length = audioBuffer.length;
    if (length == 0 || channels == 0) {
      throw const AudioDecodeException('الملف مالوش مسار صوت.');
    }

    final mono = Float32List(length);
    for (var c = 0; c < channels; c++) {
      final channel = audioBuffer.getChannelData(c).toDart;
      for (var i = 0; i < length; i++) {
        mono[i] += channel[i];
      }
    }
    if (channels > 1) {
      for (var i = 0; i < length; i++) {
        mono[i] /= channels;
      }
    }
    return DecodedAudio(samples: mono, sampleRate: audioBuffer.sampleRate.round());
  } catch (e) {
    throw AudioDecodeException(
      'مقدرتش أفك صوت الملف ده في المتصفح. جرّب MP4 أو WebM: $e',
    );
  } finally {
    await context.close().toDart;
  }
}
