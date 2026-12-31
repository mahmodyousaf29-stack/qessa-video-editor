import 'dart:io';

import 'package:video_player_win/video_player_win_plugin.dart';

/// Windows has no official Flutter video player, so register the community
/// implementation that talks to Media Foundation. Every other platform's
/// official plugin registers itself.
void configureVideoBackend() {
  if (Platform.isWindows) {
    WindowsVideoPlayer.registerWith();
  }
}
