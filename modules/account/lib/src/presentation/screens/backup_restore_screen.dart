import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';

/// Placeholder behind `kBackupRestoreRoute` until the restore flow lands
/// (Task 13 replaces this screen; the route name stays).
class BackupRestoreScreen extends ConsumerWidget {
  const BackupRestoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final m = ref.watch(accountStringsProvider);
    return Scaffold(
      backgroundColor: AppColors.cream50,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BalsmAppBar(title: m.restoreTitle),
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(20, 16, 20, 0),
              child: Text(m.restoreSoon, style: const TextStyle(fontSize: FontSizes.body, height: 1.5)),
            ),
          ],
        ),
      ),
    );
  }
}
