import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// Rows under each other, all as high as the highest, whatever each one says.
class OwnSyncEqualRows extends MultiChildRenderObjectWidget {
  const OwnSyncEqualRows({required super.children, super.key});

  @override
  RenderObject createRenderObject(BuildContext context) => _RenderEqualRows();
}

class _RowData extends ContainerBoxParentData<RenderBox> {}

class _RenderEqualRows extends RenderBox
    with ContainerRenderObjectMixin<RenderBox, _RowData>, RenderBoxContainerDefaultsMixin<RenderBox, _RowData> {
  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _RowData) child.parentData = _RowData();
  }

  @override
  void performLayout() {
    final rows = getChildrenAsList();
    final width = constraints.maxWidth;
    final height = rows.fold<double>(0, (highest, row) {
      row.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
      return math.max(highest, row.size.height);
    });
    final bottom = rows.fold<double>(0, (top, row) {
      // Not tight: then a row that changes would not tell the others.
      row.layout(BoxConstraints(minWidth: width, maxWidth: width, minHeight: height), parentUsesSize: true);
      (row.parentData! as _RowData).offset = Offset(0, top);
      return top + height;
    });
    size = constraints.constrain(Size(width, bottom));
  }

  @override
  void paint(PaintingContext context, Offset offset) => defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
