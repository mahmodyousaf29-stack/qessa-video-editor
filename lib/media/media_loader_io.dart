import 'package:file_selector/file_selector.dart';

import 'loaded_media.dart';

/// On desktop the player reads the file straight from disk - no copy into memory.
Future<LoadedMedia> loadPickedMedia(XFile file) async {
  return LoadedMedia(
    name: file.name,
    playUri: file.path,
    isWeb: false,
    filePath: file.path,
  );
}
