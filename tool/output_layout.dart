/// Where `tool/build.dart` collects a finished build, kept free of I/O so the
/// naming rules can be unit-tested (test/tool/output_layout_test.dart).
///
/// Layout, relative to the repo's git-ignored `output/`:
///
///   `<brand>/<version>/<brand>-v<version>-<flavor>[-<suffix>].<ext>`
///   `<brand>/<version>/symbols/<brand>-v<version>-<flavor>-<platform>/`
///
/// `flavor` is the environment (dev | staging | prod); `version` is the version
/// actually built, `<build-name>+<build-number>`: whatever was passed to flutter
/// as `--build-name` / `--build-number`, each falling back to its half of the
/// `version:` line in app/pubspec.yaml (see [resolveVersion]).
///
/// Collisions are resolved by the smallest suffix that keeps names readable:
///  * `ipa` (ad-hoc, the default) takes the bare name; `ipa-appstore` and
///    `ipa-archive` add `-appstore` / `-archive`, since all three end `.ipa`;
///  * an artifact that IS a directory (web, windows, linux bundle) has no
///    extension, so the platform is appended: `…-prod-web/`;
///  * a macOS `.app` keeps the bare name — its extension already sets it apart;
///  * `aab` and its companion `apk` share a folder and differ by extension.
library;

/// The value of `--<name>=v` or `--<name> v` in [args], or null.
String? _flagValue(List<String> args, String name) {
  for (var i = 0; i < args.length; i++) {
    final a = args[i];
    if (a.startsWith('--$name=')) return a.substring(name.length + 3);
    if (a == '--$name' && i + 1 < args.length) return args[i + 1];
  }
  return null;
}

/// The version a build carries: `<build-name>+<build-number>`.
///
/// [args] are the arguments handed to flutter; `--build-name` and
/// `--build-number` in them win over the matching half of [pubspecVersion]
/// (`0.8.0+1`). A pubspec version with no `+` and no number override yields
/// just the name.
String resolveVersion(List<String> args, String pubspecVersion) {
  final plus = pubspecVersion.indexOf('+');
  final pubName = plus < 0 ? pubspecVersion : pubspecVersion.substring(0, plus);
  final pubNumber = plus < 0 ? null : pubspecVersion.substring(plus + 1);
  final name = _flagValue(args, 'build-name') ?? pubName;
  final number = _flagValue(args, 'build-number') ?? pubNumber;
  return number == null || number.isEmpty ? name : '$name+$number';
}

/// Artifact keys whose output shares an extension with another key, and the
/// suffix that tells them apart. A key absent here gets no suffix.
const _artifactSuffix = <String, String>{'ipa-appstore': 'appstore', 'ipa-archive': 'archive'};

/// `<brand>-v<version>-<flavor>` — the stem every collected name starts from.
String collectedStem(String brand, String version, String flavor) => '$brand-v$version-$flavor';

/// The folder every artifact of one brand+version lands in, under `output/`.
String collectedVersionDir(String brand, String version) => '$brand/$version';

/// Path of the collected artifact under `output/`.
///
/// [artifactKey] is the CLI artifact name (`apk`, `ipa-appstore`, `web`, …);
/// [ext] is null when the artifact is a directory with no extension.
String collectedPath({
  required String brand,
  required String version,
  required String flavor,
  required String artifactKey,
  required String platform,
  required String? ext,
}) {
  final stem = collectedStem(brand, version, flavor);
  final dir = collectedVersionDir(brand, version);
  if (ext == null) return '$dir/$stem-$platform';
  final suffix = _artifactSuffix[artifactKey];
  return '$dir/$stem${suffix == null ? '' : '-$suffix'}.$ext';
}

/// Path of the symbols folder for one obfuscated build, under `output/`.
String collectedSymbolsPath({
  required String brand,
  required String version,
  required String flavor,
  required String platform,
}) =>
    '${collectedVersionDir(brand, version)}/symbols/${collectedStem(brand, version, flavor)}-$platform';
