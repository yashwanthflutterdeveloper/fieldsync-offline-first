import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

class Photos {
  final Directory root;
  Photos(this.root);
  File file(String key) {
    if (key != p.basename(key) || !key.endsWith('.img')) {
      throw const FormatException();
    }
    return File(p.join(root.path, key));
  }

  Future<Uint8List> checked(File source) async {
    final size = await source.length();
    if (size < 1 || size > 12 * 1024 * 1024) {
      throw const FormatException();
    }
    final bytes = await source.readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes, targetWidth: 96);
    try {
      final frame = await codec.getNextFrame();
      frame.image.dispose();
    } finally {
      codec.dispose();
    }
    return bytes;
  }

  Future<String> stage(File source) async {
    final bytes = await checked(source);
    await root.create(recursive: true);
    final key = '${const Uuid().v4()}.img';
    await file(key).writeAsBytes(bytes, flush: true);
    return key;
  }

  Future<void> discard(String? key) async {
    if (key == null) {
      return;
    }
    try {
      await file(key).delete();
    } on FileSystemException {
      /* Retry at startup. */
    }
  }

  // Run only at startup, before any forms can create new files.
  Future<void> clean(Set<String> retained) async {
    if (!await root.exists()) {
      return;
    }
    await for (final entry in root.list(followLinks: false)) {
      final key = p.basename(entry.path);
      if (entry is File && key.endsWith('.img') && !retained.contains(key)) {
        await discard(key);
      }
    }
  }
}
