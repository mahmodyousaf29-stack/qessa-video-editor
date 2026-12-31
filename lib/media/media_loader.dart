import 'package:file_selector/file_selector.dart';

import 'loaded_media.dart';
import 'media_loader_io.dart' if (dart.library.js_interop) 'media_loader_web.dart'
    as platform;

/// Video file types the editor accepts.
const videoPickGroup = XTypeGroup(
  label: 'فيديو',
  extensions: <String>['mp4', 'mov', 'm4v', 'webm', 'mkv', 'avi'],
  mimeTypes: <String>[
    'video/mp4',
    'video/quicktime',
    'video/webm',
    'video/x-matroska',
    'video/avi',
  ],
);

/// Let the user pick a video file and turn it into something playable.
Future<LoadedMedia?> pickVideoFile() async {
  final file = await openFile(acceptedTypeGroups: const [videoPickGroup]);
  if (file == null) return null;
  return platform.loadPickedMedia(file);
}
