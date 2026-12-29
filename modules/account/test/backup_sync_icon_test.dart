import 'package:account/src/presentation/widgets/backup_status_card.dart';
import 'package:account/src/presentation/widgets/backup_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('the sync icon turns counter-clockwise, as its arrows point', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: BackupStatusCard(
            view: const BackupStatusView(
              kind: 'running',
              tone: BackupTone.accent,
              icon: Icons.sync,
              title: 'title',
              body: 'body',
              running: true,
            ),
            onAction: (_) {},
          ),
        ),
      ),
    );
    final icon = find.ancestor(of: find.byIcon(Icons.sync), matching: find.byType(RotationTransition));
    double turned() => tester.widget<RotationTransition>(icon.first).turns.value;
    await tester.pump(const Duration(milliseconds: 100));
    final before = turned();
    await tester.pump(const Duration(milliseconds: 100));
    expect(turned(), lessThan(before));
  });
}
