import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Keeps the greatest height [child] has had. In a list that is scrolled to
/// its end, content that gets shorter would pull all of it down, under the
/// patient's finger.
class OwnSyncNeverShorter extends SingleChildRenderObjectWidget {
  const OwnSyncNeverShorter({required Widget super.child, super.key});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderNeverShorter();
}

class _RenderNeverShorter extends RenderProxyBox {
  double _width = 0;
  double _height = 0;

  @override
  void performLayout() {
    // Another width wraps the texts anew.
    if (constraints.maxWidth != _width) _height = 0;
    _width = constraints.maxWidth;
    child!.layout(constraints.copyWith(minHeight: constraints.constrainHeight(_height)), parentUsesSize: true);
    size = child!.size;
    _height = math.max(_height, size.height);
  }
}
