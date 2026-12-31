import 'dart:typed_data';

/// A video file the user picked, in the shape the rest of the app needs.
///
/// Web keeps the file in memory and plays it through a blob URL (a browser page
/// has no path); desktop keeps the real path and lets the player read it.
class LoadedMedia {
  const LoadedMedia({
    required this.name,
    required this.playUri,
    required this.isWeb,
    this.bytes,
    this.filePath,
    this.mimeType = '',
  });

  final String name;

  /// What the video player should open: a blob URL on web, a file path on desktop.
  final String playUri;

  final bool isWeb;

  /// Web only: the file bytes, needed to decode the audio track.
  final Uint8List? bytes;

  /// Desktop only: the absolute path of the file on disk.
  final String? filePath;

  final String mimeType;
}
