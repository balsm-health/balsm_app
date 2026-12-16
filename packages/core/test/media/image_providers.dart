import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:material_ui/material_ui.dart';

// A 1×1 transparent PNG.
final Uint8List testPng =
    base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=');

/// Never delivers a picture: the file is still on its way.
class PendingImage extends ImageProvider<PendingImage> {
  @override
  Future<PendingImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(PendingImage key, ImageDecoderCallback decode) => OneFrameImageStreamCompleter(
        Completer<ImageInfo>().future,
      );
}

/// Fails the first time it is asked for the picture, then delivers it: a connection that comes back.
class FailsOnceImage extends ImageProvider<FailsOnceImage> {
  int asked = 0;
  final _ok = MemoryImage(Uint8List.fromList(testPng));

  @override
  Future<FailsOnceImage> obtainKey(ImageConfiguration configuration) => SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(FailsOnceImage key, ImageDecoderCallback decode) {
    asked++;
    return asked == 1
        ? OneFrameImageStreamCompleter(Future<ImageInfo>.error(Exception('offline')))
        : _ok.loadImage(_ok, decode);
  }
}
