import 'dart:io';

/// Desktop fallback: write the text next to the working directory.
void downloadText(String filename, String content) {
  File(filename).writeAsStringSync(content);
}
