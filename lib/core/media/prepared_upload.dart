import 'dart:io';

/// The chosen file is damaged or in a format the phone cannot read.
class UnreadablePhoto implements Exception {
  const UnreadablePhoto();
}

/// Native compression runs off the UI isolate and corrects camera orientation.
class PreparedUpload {
  PreparedUpload(this.directory, this.fullPath, this.thumbnailPath);
  final Directory directory;
  final String fullPath;
  final String? thumbnailPath;
  Future<void> dispose() async {
    if (await directory.exists()) await directory.delete(recursive: true);
  }
}
