import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../i18n/i18n.dart';

/// Backup & sync hub: live status and manual backup. Interim: Task 12
/// rewrites this screen for the new backup (target, password, delete).
class BackupSettingsScreen extends ConsumerWidget {
  const BackupSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final backup = ref.watch(backupServiceProvider);
    final m = ref.watch(accountStringsProvider);

    return Scaffold(
      backgroundColor: AppColors.cream50,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            BalsmAppBar(title: m.backupTitle),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  const SizedBox(height: 8),
                  // Status
                  BalsmListCard(
                    children: [
                      BalsmListRow(
                        leading: const Icon(Icons.cloud_outlined),
                        label: m.backupStatus,
                        trailing: const SyncStatusBadge(),
                        showChevron: false,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  BalsmListCard(
                    children: [
                      BalsmListRow(
                        leading: const Icon(Icons.cloud_upload_outlined),
                        label: m.backupNow,
                        onTap: () => _backUpNow(context, backup, m),
                      ),
                    ],
                  ),
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(4, 16, 4, 0),
                    child: Text(
                      m.backupExplainer,
                      style: const TextStyle(fontSize: FontSizes.meta, height: 1.5, color: AppColors.textTertiary),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _backUpNow(BuildContext context, BackupService backup, Messages m) async {
    final messenger = ScaffoldMessenger.of(context)..showSnackBar(SnackBar(content: Text(m.backingUp)));
    await backup.flush(manual: true);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(m.backupComplete)));
  }
}
