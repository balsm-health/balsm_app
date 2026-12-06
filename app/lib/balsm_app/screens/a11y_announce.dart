import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';

/// Tells a screen reader [message] when an action changes nothing it would
/// otherwise notice (a toast, a copied link, a saved image). Silent when no
/// screen reader is listening; the text direction follows the screen's.
void announceToScreenReader(BuildContext context, String message) {
  unawaited(SemanticsService.sendAnnouncement(View.of(context), message, Directionality.of(context)));
}
