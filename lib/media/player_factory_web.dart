import 'package:video_player/video_player.dart';

import 'loaded_media.dart';

/// The browser plays the blob URL the picked file was loaded into.
VideoPlayerController createVideoController(LoadedMedia media) {
  return VideoPlayerController.networkUrl(Uri.parse(media.playUri));
}
