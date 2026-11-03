import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter_image_compress/flutter_image_compress.dart';
import 'package:path_provider/path_provider.dart';

import 'prepared_upload.dart';

Future<PreparedUpload> prepareImage(
  String source, {
  bool receipt = false,
}) async {
  final directory = await (await getTemporaryDirectory()).createTemp(
    'upcx-upload-',
  );
  try {
    final buffer = await ui.ImmutableBuffer.fromFilePath(source);
    late int width;
    late int height;
    try {
      final descriptor = await ui.ImageDescriptor.encoded(buffer);
      width = descriptor.width;
      height = descriptor.height;
      descriptor.dispose();
    } finally {
      buffer.dispose();
    }
    Future<String> compress(int edge, int quality, String name) async {
      final ratio = min(1.0, edge / max(width, height));
      final bytes = await FlutterImageCompress.compressWithFile(
        source,
        minWidth: max(1, (width * ratio).floor()),
        minHeight: max(1, (height * ratio).floor()),
        quality: quality,
        format: CompressFormat.jpeg,
        keepExif: false,
        autoCorrectionAngle: true,
      );
      if (bytes == null || bytes.isEmpty) throw const UnreadablePhoto();
      final file = File('${directory.path}/$name.jpg');
      await file.writeAsBytes(bytes);
      return file.path;
    }

    final full = await compress(
      receipt ? 2000 : 1600,
      receipt ? 85 : 80,
      'full',
    );
    final thumbnail = receipt ? null : await compress(480, 70, 'thumb');
    return PreparedUpload(directory, full, thumbnail);
  } catch (_) {
    await directory.delete(recursive: true);
    // Whatever went wrong here, it is about the file and not the connection.
    throw const UnreadablePhoto();
  }
}
