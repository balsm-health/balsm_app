import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/flags.dart';
import 'package:app/balsm_app/screens/storage_sheet.dart';
import 'package:app/balsm_app/storage_target.dart';
import 'package:app/balsm_app/widgets/badges.dart';
import 'package:app/balsm_app/widgets/data_loc_pill.dart';
import 'package:app/balsm_app/widgets/storage_locations.dart';
import 'package:core/core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'support/flag_overrides.dart';

/// Storage & sync, ported from `storage.jsx`'s per-category multi-cloud model.
///
/// The design offers three connectable clouds. None of them can hold a byte in
/// this build, so the screen must render the model without ever claiming a copy
/// left the phone. These tests guard that gate — not the pixels.
///
/// The care team is the exception: it can be mirrored to Balsm Cloud, and the
/// patient can switch that off. The mirror sits behind feature flags that are
/// off by default; the second group turns them on to keep the switch tested.
void main() {
  /// State with care-team sync flagged on, as a build that ships it would be.
  PatientAppState synced() => PatientAppState()..attachFlags(_careSyncOn());

  Future<PatientAppState> pumpSheet(
    WidgetTester tester, {
    bool ar = false,
    bool deviceOnly = false,
    bool sync = false,
  }) async {
    final state = sync ? synced() : PatientAppState();
    if (ar) state.setLang(LanguageCode.ar);
    if (deviceOnly) state.setAccountMode(AccountMode.deviceOnly);
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      ProviderScope(
        retry: noProviderRetry,
        child: AppScope(
          state: state,
          child: MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: TextButton(onPressed: () => showStorageSync(context), child: const Text('open')),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return state;
  }

  group('care team cloud sync, flags at their defaults', () {
    test('every sync flag ships off', () {
      final syncFlags = [AppFlags.sync, for (final c in DataCategory.values) AppFlags.syncFor(c)];
      for (final f in syncFlags) {
        expect(f.fallback, isFalse, reason: '${f.key} would sync on a device that never reached a flag source');
      }
    });

    test('the type flag alone, or the master alone, syncs nothing', () async {
      for (final only in [AppFlags.sync, AppFlags.syncFor(DataCategory.care)]) {
        final flags = FeatureFlags(flags: AppFlags.all, allowOverrides: true);
        await flags.setOverride(only, true);
        expect(cloudSyncOn(DataCategory.care, flags), isFalse, reason: 'only ${only.key} is on');
      }
    });

    test('a flag turned on for a type with no sync engine claims nothing', () async {
      final flags = FeatureFlags(flags: AppFlags.all, allowOverrides: true);
      for (final f in AppFlags.all) {
        await flags.setOverride(f, true);
      }
      final s = PatientAppState()..attachFlags(flags);
      for (final c in DataCategory.values.where((c) => c != DataCategory.care)) {
        expect(cloudSyncOn(c, flags), isFalse, reason: c.id);
        expect(syncTargetsFor(c, s, const SyncStatus()), isEmpty, reason: '${c.id} claims a cloud target');
      }
    });

    test('an online account that left the choice on still reports the device alone', () {
      final s = PatientAppState();
      expect(s.careCloudSync, isTrue, reason: 'the choice itself is untouched');
      expect(careSyncsToCloud(s), isFalse);
      expect(syncTargetsFor(DataCategory.care, s, const SyncStatus()), isEmpty);
      expect(
        locSummary(s.strings.storage, syncTargetsFor(DataCategory.care, s, const SyncStatus())),
        s.strings.storage.store_device_only_sum,
      );
    });
  });

  group('care team cloud sync, flagged on', () {
    test('an online account still sends the care team nowhere but its backup', () {
      expect(syncTargetsFor(DataCategory.care, synced(), const SyncStatus()), isEmpty);
    });

    test('switched off, the care team is on the device alone', () async {
      final s = synced();
      await s.setCareCloudSync(false);
      expect(syncTargetsFor(DataCategory.care, s, const SyncStatus()), isEmpty);
    });

    test('a device-only account never claims the cloud', () {
      final s = synced()..setAccountMode(AccountMode.deviceOnly);
      expect(s.careCloudSync, isTrue, reason: 'the choice itself is untouched');
      expect(syncTargetsFor(DataCategory.care, s, const SyncStatus()), isEmpty);
    });

    testWidgets('clouds are drawn as their own marks, the device as a glyph', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Row(
            children: [
              StorageIcon(StorageTarget.local, size: 20),
              StorageIcon(StorageTarget.icloud, size: 20),
              StorageIcon(StorageTarget.gdrive, size: 20),
              StorageIcon(StorageTarget.balsmCloud, size: 20, muted: true),
            ],
          ),
        ),
      );
      // `base.jsx` BRAND_ICONS: three vendor marks, never Lucide stand-ins.
      expect(find.byType(SvgPicture), findsExactly(3));
      expect(find.byType(Icon), findsOne);
      // `muted` is grayscale + 55% opacity, as in the design.
      expect(find.byType(ColorFiltered), findsOne);
    });
  });

  group('the header pill', () {
    testWidgets('says Only on this phone with backup off, and opens Where this is kept', (tester) async {
      final semantics = tester.ensureSemantics();
      final state = PatientAppState();
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          child: AppScope(
            state: state,
            child: const MaterialApp(
              home: Scaffold(body: Center(child: DataLocPill(category: DataCategory.vitals))),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final st = state.strings.storage;
      expect(find.text(st.loc_phone), findsOne);
      expect(find.bySemanticsLabel(st.loc_a11y(st.loc_phone)), findsOne);
      semantics.dispose();

      await tester.tap(find.byType(DataLocPill));
      await tester.pumpAndSettle();
      expect(find.text(st.store_where), findsOne);
      // Backup is not offered here (its flag is off), so it is not called off.
      expect(find.text(st.loc_off_sub), findsNothing);
    });

    testWidgets('in Arabic: the icon before the words, reading right to left', (tester) async {
      final state = PatientAppState()..setLang(LanguageCode.ar);
      tester.view.physicalSize = const Size(390, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(
        ProviderScope(
          retry: noProviderRetry,
          child: AppScope(
            state: state,
            child: MaterialApp(
              home: Directionality(
                textDirection: state.dir,
                child: const Scaffold(body: Center(child: DataLocPill(category: DataCategory.vitals))),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final label = find.text(state.strings.storage.loc_phone);
      final icon = find.descendant(of: find.byType(DataLocPill), matching: find.byType(Icon));
      expect(tester.getCenter(icon).dx, greaterThan(tester.getCenter(label).dx));
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('lays out in Arabic on a phone without overflowing', (tester) async {
    await pumpSheet(tester, ar: true);
    expect(tester.takeException(), isNull);
  });
}

/// Flags with care-team sync on: the master switch and the type's own.
/// `setOverride` applies before its first await, so no pump is needed.
FeatureFlags _careSyncOn() => flagsWith({AppFlags.sync: true, AppFlags.syncFor(DataCategory.care): true});
