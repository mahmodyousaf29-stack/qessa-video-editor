import 'dart:io';

/// Where to find ffmpeg.
///
/// The Windows build ships ffmpeg.exe next to qessa.exe so nothing has to be
/// installed; on a development machine the one on PATH is used instead.
String resolveFfmpeg() {
  if (Platform.isWindows) {
    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final bundled = File('$exeDir${Platform.pathSeparator}ffmpeg.exe');
    if (bundled.existsSync()) return bundled.path;
  }
  return 'ffmpeg';
}
