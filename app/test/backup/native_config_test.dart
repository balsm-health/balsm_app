import 'dart:io';

import 'package:app/balsm_app/backup/backup_scheduler.dart';
import 'package:flutter_test/flutter_test.dart';

/// What backup and sync need from the native projects and the release setup.
void main() {
  String read(String path) => File(path).readAsStringSync();

  test('the privacy manifest gives a reason for reading the free space', () {
    expect(read('ios/Runner/PrivacyInfo.xcprivacy'), contains('NSPrivacyAccessedAPICategoryDiskSpace'));
  });

  test('a background run ends before Android stops it', () {
    expect(kBackgroundRunLimit, lessThan(const Duration(minutes: 10)));
  });

  for (final permission in ['POST_NOTIFICATIONS', 'FOREGROUND_SERVICE', 'FOREGROUND_SERVICE_SHORT_SERVICE']) {
    test('Android does not ask for $permission', () {
      expect(
        read('android/app/src/main/AndroidManifest.xml'),
        contains('android.permission.$permission" tools:node="remove"'),
      );
    });
  }

  for (final workflow in ['firebase-develop', 'release']) {
    test('$workflow exports the ad-hoc build for the live iCloud', () {
      expect(
        read('../.github/workflows/$workflow.yml'),
        contains('<key>iCloudContainerEnvironment</key><string>Production</string>'),
      );
    });
  }
}
