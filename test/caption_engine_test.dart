import 'dart:typed_data';

import 'package:editfast_free/services/caption_engine.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('float samples become a valid 16-bit mono WAV', () {
    final samples = Float32List.fromList(List.generate(1600, (i) => 0.5));
    final wav = floatSamplesToWav(samples, 16000);
    final view = ByteData.sublistView(wav);

    expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
    expect(String.fromCharCodes(wav.sublist(8, 12)), 'WAVE');
    expect(String.fromCharCodes(wav.sublist(36, 40)), 'data');
    expect(view.getUint16(22, Endian.little), 1, reason: 'mono');
    expect(view.getUint32(24, Endian.little), 16000);
    expect(view.getUint16(34, Endian.little), 16, reason: '16-bit');
    expect(view.getUint32(40, Endian.little), samples.length * 2);
    expect(wav.length, 44 + samples.length * 2);
    // 0.5 of full scale in signed 16-bit.
    expect(view.getInt16(44, Endian.little), closeTo(16383, 2));
  });

  test('an empty key is refused with a message, not a network call', () async {
    expect(
      () => CaptionEngine.transcribe(wav: Uint8List(0), apiKey: '  '),
      throwsA(isA<CaptionException>()),
    );
  });
}
