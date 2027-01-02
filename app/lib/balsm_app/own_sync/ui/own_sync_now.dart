import 'package:account/account.dart' show BackupActions, accountMessagesOf;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app_state.dart';
import '../own_sync_controller.dart';

/// "Sync now". On mobile data that is not allowed, asks first, as "Back up
/// now" does; told to wait for Wi-Fi, it does.
Future<void> syncNowAsking(BuildContext context, WidgetRef ref, PatientAppState s) async {
  final controller = ref.read(ownSyncProvider.notifier);
  final mayUseIt = await BackupActions(context, ref, accountMessagesOf(s.lang.value))
      .mayUseMobileData(accent: s.accent, body: s.strings.own_sync.mobile_body);
  return mayUseIt ? controller.syncNow() : controller.syncOnWifi();
}
