import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// `CHANGELOG.md` and the version being built must agree: every change adds a
/// line under the top section, and that section is the release in
/// `app/pubspec.yaml`. See CODING_STANDARDS.md, "Versioning and the changelog".
void main() {
  final changelog = File('../CHANGELOG.md').readAsStringSync();
  // The version this checkout builds, without the build number.
  final building =
      RegExp(r'^version:\s*([0-9.]+)', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1)!;
  final sections = RegExp(r'^## \[([^\]]+)\] - (.+)$', multiLine: true).allMatches(changelog).toList();

  test('the top section is the version being built', () {
    expect(sections, isNotEmpty, reason: 'no "## [x.y.z] - …" heading in CHANGELOG.md');
    expect(
      sections.first.group(1),
      building,
      reason: 'raise app/pubspec.yaml and the top heading of CHANGELOG.md together',
    );
  });

  test('every version says something', () {
    void check(int i) {
      final end = i + 1 < sections.length ? sections[i + 1].start : changelog.length;
      final entries = RegExp('^- ', multiLine: true).allMatches(changelog.substring(sections[i].end, end));
      expect(entries, isNotEmpty, reason: '${sections[i].group(1)} has nothing in its changelog');
    }

    Iterable<int>.generate(sections.length).forEach(check);
  });

  test('each version appears once, newest first', () {
    final versions = sections.map((m) => m.group(1)!).toList();
    expect(versions.toSet().length, versions.length, reason: 'a version listed twice');
    void check(int i) => expect(
          _compare(versions[i - 1], versions[i]),
          greaterThan(0),
          reason: '${versions[i - 1]} sits above ${versions[i]} but is not newer',
        );
    Iterable<int>.generate(versions.length).skip(1).forEach(check);
  });

  test('a version is Unreleased or dated, and nothing unreleased sits below a release', () {
    final date = RegExp(r'^\d{4}-\d{2}-\d{2}$');
    bool check(bool released, RegExpMatch m) {
      final status = m.group(2)!;
      expect(
        status == 'Unreleased' || date.hasMatch(status),
        isTrue,
        reason: '${m.group(1)}: "$status" is neither Unreleased nor a date',
      );
      if (date.hasMatch(status)) return true;
      expect(
        released,
        isFalse,
        reason: '${m.group(1)} is Unreleased below a released version; date it with the release that shipped it',
      );
      return released;
    }

    sections.fold(false, check);
  });
}

/// Compares two `MAJOR.MINOR.PATCH` versions numerically.
int _compare(String a, String b) {
  final x = a.split('.').map(int.parse).toList();
  final y = b.split('.').map(int.parse).toList();
  return Iterable<int>.generate(3).map((i) => x[i].compareTo(y[i])).firstWhere((c) => c != 0, orElse: () => 0);
}
