import 'package:core/core.dart';
import 'package:material_ui/material_ui.dart';

import '../app_state.dart' show UsernameStatus;

/// Tells a screen reader [message] when an action changes nothing it would
/// otherwise notice (a toast, a copied link, a saved image). Silent when no
/// screen reader is listening; the text direction follows the screen's.
/// See [ScreenReader] for focus moves and messages that must not repeat.
void announceToScreenReader(BuildContext context, String message, {bool assertive = false}) =>
    ScreenReader.announce(context, message, assertive: assertive);

/// A handle check's status line ([text], reading [message]): said once as a
/// result arrives ("That handle is taken"), while the "Checking…" shown
/// between keystrokes stays quiet.
Widget handleStatusText(UsernameStatus status, Widget text, String message) =>
    status == UsernameStatus.checking ? text : LiveMessage(message: message, child: text);
