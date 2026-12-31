import 'dart:io';

import 'package:video_player/video_player.dart';

import 'loaded_media.dart';

/// Desktop reads the file straight from disk.
VideoPlayerController createVideoController(LoadedMedia media) {
  return VideoPlayerController.file(File(media.filePath!));
}
