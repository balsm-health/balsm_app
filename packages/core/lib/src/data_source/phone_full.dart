import 'dart:io';

import 'storage_exceptions.dart';

/// "No space left on device", on iOS and Android alike.
const _noSpace = 28;

/// `SQLITE_FULL`, as the database says it.
final _isDatabaseFull = RegExp(r'database or disk is full|SqliteException\(13\)');

/// Whether [error] is because this phone has no room left. Looks at an
/// error's kind, and never keeps or gives its text.
bool isPhoneFull(Object? error) => switch (error) {
      StorageWriteException(:final cause) => isPhoneFull(cause),
      FileSystemException(:final osError) => osError?.errorCode == _noSpace,
      null => false,
      _ => _isDatabaseFull.hasMatch('$error'),
    };
