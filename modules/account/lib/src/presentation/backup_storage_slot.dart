import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

/// Extension point of the "Storage & sync" screen (`BackupSettingsScreen`):
/// the storage section the design puts between "Backup password" and
/// "Restore" (`backup.jsx` BkStorageOverview: space on this phone and in the
/// cloud by category, Drive's quota; `storage.jsx` StorageSyncBody: what
/// syncs where). Those widgets live in the app, which this module cannot
/// import, so the app supplies them here.
///
/// Null (the default) draws nothing. The app overrides it in its root
/// `ProviderScope`:
///
/// ```dart
/// backupStorageSectionProvider.overrideWithValue((context) => const MyStorageSection()),
/// ```
///
/// The builder's widget is placed in the screen's scrolling list as is (full
/// width inside the 20 px page gutter); it brings its own section headers.
/// The status card's "See what's using space" (phone almost full) scrolls to
/// it, and is only offered when a builder is set.
final backupStorageSectionProvider = Provider<WidgetBuilder?>((ref) => null);
