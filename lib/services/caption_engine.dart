import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'export_plan.dart';

class CaptionException implements Exception {
  const CaptionException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Turns float samples into a 16-bit mono WAV, which is what speech-to-text
/// services accept. Pure and tested.
Uint8List floatSamplesToWav(Float32List samples, int sampleRate) {
  final dataLength = samples.length * 2;
  final header = ByteData(44);
  void ascii(int offset, String text) {
    for (var i = 0; i < text.length; i++) {
      header.setUint8(offset + i, text.codeUnitAt(i));
    }
  }

  ascii(0, 'RIFF');
  header.setUint32(4, 36 + dataLength, Endian.little);
  ascii(8, 'WAVE');
  ascii(12, 'fmt ');
  header.setUint32(16, 16, Endian.little);
  header.setUint16(20, 1, Endian.little); // PCM
  header.setUint16(22, 1, Endian.little); // mono
  header.setUint32(24, sampleRate, Endian.little);
  header.setUint32(28, sampleRate * 2, Endian.little);
  header.setUint16(32, 2, Endian.little);
  header.setUint16(34, 16, Endian.little);
  ascii(36, 'data');
  header.setUint32(40, dataLength, Endian.little);

  final pcm = ByteData(dataLength);
  for (var i = 0; i < samples.length; i++) {
    final v = (samples[i].clamp(-1.0, 1.0) * 32767).round();
    pcm.setInt16(i * 2, v, Endian.little);
  }

  final out = BytesBuilder(copy: false)
    ..add(header.buffer.asUint8List())
    ..add(pcm.buffer.asUint8List());
  return out.toBytes();
}

/// Arabic speech to timed caption lines, through Groq's Whisper endpoint.
///
/// This is a network service with a free tier: it needs the user's own API key
/// and an internet connection. There is no on-device Arabic speech recognition
/// in this build, and the app says so instead of inventing captions.
class CaptionEngine {
  static const String endpoint =
      'https://api.groq.com/openai/v1/audio/transcriptions';
  static const String model = 'whisper-large-v3-turbo';

  static Future<List<ExportCaption>> transcribe({
    required Uint8List wav,
    required String apiKey,
    String language = 'ar',
    http.Client? client,
  }) async {
    if (apiKey.trim().isEmpty) {
      throw const CaptionException(
        'محتاج مفتاح Groq المجاني علشان الكابشن التلقائي. اضغط "مفتاح الكابشن" '
        'وحطه، وبعد كده هشتغل من غير نت كتير.',
      );
    }

    final request = http.MultipartRequest('POST', Uri.parse(endpoint))
      ..headers['Authorization'] = 'Bearer ${apiKey.trim()}'
      ..fields['model'] = model
      ..fields['language'] = language
      ..fields['response_format'] = 'verbose_json'
      ..files.add(
        http.MultipartFile.fromBytes('file', wav, filename: 'audio.wav'),
      );

    http.StreamedResponse streamed;
    try {
      streamed = await (client ?? http.Client())
          .send(request)
          .timeout(const Duration(minutes: 3));
    } catch (e) {
      throw CaptionException('مش قادر أوصل لخدمة الكابشن. اتأكد من النت: $e');
    }

    final body = await streamed.stream.bytesToString();
    if (streamed.statusCode != 200) {
      final short = body.length > 300 ? body.substring(0, 300) : body;
      if (streamed.statusCode == 401) {
        throw const CaptionException('مفتاح Groq مرفوض. جرّب تحطه تاني.');
      }
      throw CaptionException(
        'خدمة الكابشن ردت بخطأ ${streamed.statusCode}: $short',
      );
    }

    final Map<String, dynamic> json;
    try {
      json = jsonDecode(body) as Map<String, dynamic>;
    } catch (e) {
      throw const CaptionException('رد الخدمة مش مفهوم.');
    }

    final segments = json['segments'];
    final captions = <ExportCaption>[];
    if (segments is List) {
      for (final item in segments) {
        if (item is! Map) continue;
        final text = (item['text'] as String? ?? '').trim();
        final start = (item['start'] as num?)?.toDouble();
        final end = (item['end'] as num?)?.toDouble();
        if (text.isEmpty || start == null || end == null) continue;
        captions.add(
          ExportCaption(startSec: start, endSec: end, text: text),
        );
      }
    }

    if (captions.isEmpty) {
      final whole = (json['text'] as String? ?? '').trim();
      if (whole.isEmpty) {
        throw const CaptionException('مفيش كلام اتسمع في الفيديو ده.');
      }
      captions.add(ExportCaption(startSec: 0, endSec: 3, text: whole));
    }
    return captions;
  }
}
