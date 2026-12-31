import 'dart:io';

import 'package:flutter/services.dart';

/// Writes the bundled Arabic font to a temp file so ffmpeg can burn captions
/// with real Arabic shaping. Desktop only: the browser build does not encode.
String? _cached;

Future<String?> ensureCaptionFont() async {
  if (_cached != null && File(_cached!).existsSync()) return _cached;
  final data = await rootBundle.load('assets/fonts/NotoSansArabic-Regular.ttf');
  final dir = Directory.systemTemp.createTempSync('qessa_font');
  final file = File('${dir.path}/NotoSansArabic-Regular.ttf');
  await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
  _cached = file.path;
  return _cached;
}
