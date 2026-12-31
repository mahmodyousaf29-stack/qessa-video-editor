/// Outcome of an export attempt.
class ExportResult {
  const ExportResult({
    required this.ok,
    required this.message,
    this.outputPath,
    this.edlText,
    this.canDownloadEdl = false,
  });

  final bool ok;
  final String message;

  /// Desktop: the file that was written.
  final String? outputPath;

  /// Web: the edit decision list, offered as a download instead of a video.
  final String? edlText;
  final bool canDownloadEdl;
}
