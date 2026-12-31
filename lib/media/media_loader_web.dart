import 'dart:js_interop';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:web/web.dart' as web;

import 'loaded_media.dart';

/// On web the picked file stays in memory; it is played through a blob URL
/// because a page has no file path to hand to the video element.
Future<LoadedMedia> loadPickedMedia(XFile file) async {
  final Uint8List bytes = await file.readAsBytes();
  final mime = _mimeForName(file.name);
  final blob = web.Blob(<JSAny>[bytes.toJS].toJS, web.BlobPropertyBag(type: mime));
  final url = web.URL.createObjectURL(blob);
  return LoadedMedia(
    name: file.name,
    playUri: url,
    isWeb: true,
    bytes: bytes,
    mimeType: mime,
  );
}

String _mimeForName(String name) {
  final lower = name.toLowerCase();
  if (lower.endsWith('.webm')) return 'video/webm';
  if (lower.endsWith('.mov')) return 'video/quicktime';
  if (lower.endsWith('.mkv')) return 'video/x-matroska';
  if (lower.endsWith('.avi')) return 'video/x-msvideo';
  return 'video/mp4';
}
