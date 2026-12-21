// Single source of truth for Flutter build/run/test commands across brands,
// environments, and platforms. Consumed by melos scripts, VS Code tasks, and
// CI/CD — so the flavor/target/dart-define wiring lives in ONE typed, validated
// place. Cross-platform (no bash dependency).
//
// Usage: dart run tool/build.dart <action> [brand] [env] [options] [-- extra]
//   action  : run | test | integration | gen
//             build --artifact=<key>   (or the artifact key as the action)
//             install                  push a collected artifact to a device
//   artifact: apk | aab | ipa | ipa-appstore | ipa-archive
//             web | macos | windows | linux
//   brand   : balsm (default)  — see tool/build_config.dart
//   env     : dev (default) | staging | prod
//   options : --artifact=<key>                what to build / install
//             --export=adhoc|appstore|none    ipa signing profile
//             --servers=shared|shared.tunnel  which server list to compile in
//             --device=<id>                   skip the device picker
//             --obfuscate=on|off              hide Dart names in the binary
//                                             (default: on for staging and
//                                             prod, off for dev and for web)
//             --allow-insecure                build prod even though a
//                                             release check failed (before
//                                             or after the build)
//             --no-apk                        with `aab ... prod`, skip the
//                                             APK that is built alongside
//
// Every build collects its artifact into
//   output/<brand>/<version>/<brand>-v<version>-<flavor>[-<suffix>].<ext>
// (flavor = the env: dev | staging | prod; version = pubspec `version:`, build
// number included) so the thing you just built is findable without digging
// through build/. Naming rules and collision suffixes: tool/output_layout.dart.
// An obfuscated build also collects what is needed to read its crash reports
// into output/<brand>/<version>/symbols/<brand>-v<version>-<flavor>-<platform>/.
// Keep that folder; never ship it.
//
// Examples:
//   dart run tool/build.dart run balsm dev -d <device-id>
//   dart run tool/build.dart apk balsm prod
//   dart run tool/build.dart build balsm dev --artifact=macos
//   dart run tool/build.dart ipa balsm dev --servers=shared.tunnel
//   dart run tool/build.dart install balsm dev --artifact=ipa
//   dart run tool/build.dart gen           # build_runner across all packages

import 'dart:convert';
import 'dart:io';

import 'build_config.dart';
import 'output_layout.dart';

final Set<String> _actions = {'run', 'test', 'integration', 'gen', 'install', 'build', ..._artifacts.keys};

/// One buildable artifact: what flutter is asked for, where it lands, and what
/// the collected copy is called.
///
/// `ext` null means the artifact IS a directory (web output, a desktop bundle)
/// and the whole thing is collected under a versioned folder name.
///
/// `flavor` is false where Flutter has no flavor concept — web and every
/// desktop platform. Passing --flavor there fails the build, and the brand is
/// carried by the entrypoint and dart-defines anyway, which is what actually
/// decides how the app behaves.
///
/// `needs` is the platform directory that must exist. Desktop platforms are
/// scaffolded per project, so a missing one is a setup step, not a bug.
typedef Artifact = ({
  String platform,
  List<String> build,
  String dir,
  String? ext,
  bool flavor,
  String needs,
  String? export,
});

const _artifacts = <String, Artifact>{
  'apk': (
    platform: 'android',
    build: ['apk'],
    dir: 'build/app/outputs/flutter-apk',
    ext: 'apk',
    flavor: true,
    needs: 'android',
    export: null,
  ),
  'aab': (
    platform: 'android',
    build: ['appbundle'],
    // One level deeper than the apk (`bundle/<flavor>Release/`); the collector
    // searches recursively rather than encoding that.
    dir: 'build/app/outputs/bundle',
    ext: 'aab',
    flavor: true,
    needs: 'android',
    export: null,
  ),
  'ipa': (
    platform: 'ios',
    build: ['ipa'],
    dir: 'build/ios/ipa',
    ext: 'ipa',
    flavor: true,
    needs: 'ios',
    export: 'adhoc',
  ),
  'ipa-appstore': (
    platform: 'ios',
    build: ['ipa'],
    dir: 'build/ios/ipa',
    ext: 'ipa',
    flavor: true,
    needs: 'ios',
    export: 'appstore',
  ),
  'ipa-archive': (
    platform: 'ios',
    build: ['ipa'],
    dir: 'build/ios/ipa',
    ext: 'ipa',
    flavor: true,
    needs: 'ios',
    export: 'none',
  ),
  'web': (
    platform: 'web',
    build: ['web'],
    dir: 'build/web',
    ext: null,
    flavor: false,
    needs: 'web',
    export: null,
  ),
  'macos': (
    platform: 'macos',
    build: ['macos'],
    dir: 'build/macos/Build/Products/Release',
    // A .app is a directory, not a file — the collector copies it as one so it
    // stays double-clickable.
    ext: 'app',
    flavor: false,
    needs: 'macos',
    export: null,
  ),
  'windows': (
    platform: 'windows',
    build: ['windows'],
    dir: 'build/windows/x64/runner/Release',
    ext: null,
    flavor: false,
    needs: 'windows',
    export: null,
  ),
  'linux': (
    platform: 'linux',
    build: ['linux'],
    dir: 'build/linux/x64/release/bundle',
    ext: null,
    flavor: false,
    needs: 'linux',
    export: null,
  ),
};

/// iOS export profiles — `ios/signing/<name>.plist`. `none` archives without
/// signing, for export from the Xcode Organizer.
const _exports = {'adhoc', 'appstore', 'none'};

/// Artifacts that can be pushed to a device, and how.
const _installable = {'apk', 'ipa'};

Never _fail(String msg) {
  stderr.writeln('build: $msg');
  exit(2);
}

Future<void> main(List<String> argv) async {
  final args = [...argv];
  if (args.isEmpty || args.first == '-h' || args.first == '--help') {
    _fail('usage: dart run tool/build.dart <action> [brand] [env] [options] [-- extra]\n'
        '  action  : run | test | integration | gen | install | build | <artifact>\n'
        '  brand   : ${brands.keys.join(' | ')} (default: ${brands.keys.first})\n'
        '  env     : dev | staging | prod (default: dev)\n'
        '  artifact: ${_artifacts.keys.join(' | ')}\n'
        '  options : --artifact=<key> --export=${_exports.join('|')} '
        '--servers=<name> --device=<id> --obfuscate=on|off --allow-insecure --no-apk');
  }

  var action = args.removeAt(0);
  // Kept for callers that predate the artifact registry.
  if (action == 'ios') action = 'ipa-archive';
  if (!_actions.contains(action)) {
    _fail("unknown action '$action' (${_actions.join(' | ')})");
  }

  // Code generation is workspace-wide (not a single flutter command): run
  // build_runner in every package that depends on it. Handled before the
  // brand/env parsing below, which does not apply.
  if (action == 'gen') {
    await _codegen(args);
    return;
  }

  // brand/env are optional positionals; anything starting with '-' is passthrough.
  final brandKey = args.isNotEmpty && !args.first.startsWith('-') ? args.removeAt(0) : brands.keys.first;
  final brand = brands[brandKey];
  if (brand == null) {
    _fail("unknown brand '$brandKey' (valid: ${brands.keys.join(', ')})");
  }

  final env = args.isNotEmpty && !args.first.startsWith('-') ? args.removeAt(0) : brand.envs.first;
  if (action != 'test' && !brand.envs.contains(env)) {
    _fail("unknown env '$env' for brand '$brandKey' "
        '(valid: ${brand.envs.join(', ')})');
  }

  // Installing needs no flutter invocation — it pushes an artifact that a
  // previous build already collected.
  if (action == 'install') {
    await _install(brandKey, env, args);
    return;
  }

  // Named options are pulled out of the passthrough list before it reaches
  // flutter, which would reject them.

  // `build --artifact=x` and the bare `x` action are the same thing; the first
  // exists so a VS Code task can drive everything from one picker.
  final artifactKey = action == 'build' ? (_takeOption(args, 'artifact') ?? 'apk') : action;
  final artifact = _artifacts[artifactKey];
  if (action == 'build' && artifact == null) {
    _fail("unknown artifact '$artifactKey' (${_artifacts.keys.join(' | ')})");
  }

  // An explicit --export overrides the artifact's own default, so `ipa
  // --export=appstore` keeps working alongside the `ipa-appstore` key.
  final export = _takeOption(args, 'export') ?? artifact?.export ?? 'adhoc';
  if (artifact?.platform == 'ios' && !_exports.contains(export)) {
    _fail("unknown export '$export' (${_exports.join(' | ')})");
  }

  // Obfuscation: class, method and field names in the compiled Dart are
  // replaced with meaningless ones, so the binary gives away far less about
  // how the app works. On for anything that leaves the building (staging,
  // prod); off for dev, where a readable stack trace matters more. Never on
  // web: `flutter build web` has no such flag — dart2js minifies by itself.
  final obfuscateOpt = _takeOption(args, 'obfuscate');
  if (obfuscateOpt != null && obfuscateOpt != 'on' && obfuscateOpt != 'off') {
    _fail("unknown --obfuscate '$obfuscateOpt' (on | off)");
  }
  final obfuscate =
      artifact != null && artifact.platform != 'web' && (obfuscateOpt ?? (env == 'dev' ? 'off' : 'on')) == 'on';
  // Where flutter writes the files that turn an obfuscated stack trace back
  // into names. App-relative, one folder per platform and env so two builds
  // never mix.
  final symbolsDir = 'build/symbols/${artifact?.platform}-$env';

  // Which server list gets compiled in. `shared.tunnel` adds the devtunnel and
  // LAN presets for testing against a machine on the desk.
  final servers = _takeOption(args, 'servers') ?? 'shared';
  final serversFile = File.fromUri(Platform.script.resolve('../app/env/$servers.json'));
  if (!serversFile.existsSync()) {
    _fail("no server list 'app/env/$servers.json' — these are git-ignored, so a "
        'fresh clone creates its own.\n'
        '  cp app/env/shared.example.json app/env/$servers.json\n'
        '  then edit it; see app/env/README.md');
  }

  final appDirEarly = Platform.script.resolve('../app').toFilePath();

  // Release checks: things that make a production build unsafe to hand out
  // and that nothing else would catch before it reached a store.
  final allowInsecure = args.remove('--allow-insecure');
  // A production app bundle is for Play only: a phone cannot install one. So
  // every prod `aab` also produces the same build as an APK, to hand to a
  // phone directly. Same code, same flags, same signing key.
  final noApk = args.remove('--no-apk');
  final alsoApk = artifactKey == 'aab' && env == 'prod' && !noApk;
  if (artifact != null && env == 'prod') {
    final problems = _releaseProblems(
      artifactKey: artifactKey,
      platform: artifact.platform,
      appDir: appDirEarly,
      serversFile: serversFile,
      obfuscate: obfuscate,
      passthrough: args,
    );
    for (final w in problems.warnings) {
      stderr.writeln('build: warning — $w');
    }
    if (problems.blockers.isNotEmpty) {
      final list = problems.blockers.map((b) => '  - $b').join('\n');
      if (!allowInsecure) {
        _fail('this production build is not safe to release:\n$list\n'
            'fix the above, or pass --allow-insecure to build anyway.');
      }
      stderr.writeln('build: --allow-insecure — building despite:\n$list');
    }
  }
  if (artifact != null && !Directory('$appDirEarly/${artifact.needs}').existsSync()) {
    _fail('no app/${artifact.needs} — this project has not been scaffolded for '
        '${artifact.platform}.\n'
        '  enable it:  (cd app && fvm flutter create --platforms=${artifact.needs} .)\n'
        '  then check `git status` — flutter create also drops a template\n'
        '  lib/main.dart and test/widget_test.dart this project does not use,\n'
        '  and rewrites the platform list in .metadata rather than adding to it.');
  }

  // --device=<id> is documented for every action; flutter itself only takes
  // -d, so translate here (previously it worked for `install` but leaked
  // through to `flutter run` verbatim, which rejects it).
  final device = _takeOption(args, 'device');
  if (device != null) args.addAll(['-d', device]);

  final extra = args; // remaining args pass straight through to flutter
  final target = 'lib/brands/$brandKey/main_$brandKey.dart';
  // Later files win on a duplicate key, so the tracked per-brand file goes
  // last: brand-owned values (APP, FLAVOR, HOST_SUFFIX, the Google OAuth client
  // ids) cannot be overridden by a machine's or CI's shared server list.
  final defines = [
    '--dart-define-from-file=env/$servers.json',
    '--dart-define-from-file=env/$brandKey/$env.json',
  ];
  // Omitted where Flutter has no flavor concept — see [Artifact.flavor].
  final flavor = (artifact?.flavor ?? true) ? ['--flavor', brand.flavor] : const <String>[];
  final exportOptions = export == 'none' ? ['--no-codesign'] : ['--export-options-plist=ios/signing/$export.plist'];

  final flutterArgs = <String>[
    ...switch (action) {
      'run' => ['run', ...flavor, '-t', target, ...defines],
      'test' => ['test'],
      'integration' => ['test', 'integration_test', ...flavor],
      // Every artifact builds the same way; only the sub-command, the flavor
      // rule and the iOS export options differ, and all three come from the
      // registry rather than a case per artifact.
      _ => [
          'build',
          // Non-null here: every action that reaches this arm is an artifact
          // key, and `build` without a valid --artifact already failed above.
          ...artifact!.build,
          '--release',
          ...flavor,
          '-t',
          target,
          ...defines,
          if (artifact.platform == 'ios') ...exportOptions,
          if (obfuscate) ...['--obfuscate', '--split-debug-info=$symbolsDir'],
          // Stated rather than left to the default: a source map hands back the
          // names and structure that minifying removed.
          if (artifact.platform == 'web' && env != 'dev') '--no-source-maps',
          if (artifact.platform == 'web' && env == 'prod') ...[
            // Hosted at https://balsm.health/apps/balsm — asset URLs must be
            // prefixed or flutter.js 404s under the site's locale router.
            '--base-href=/apps/balsm/',
            // Local canvaskit — gstatic.com is blocked by the site CSP.
            '--no-web-resources-cdn',
          ],
        ],
    },
    ...extra,
  ];

  // Paths above are app-relative — run flutter from the app package, wherever
  // the caller's cwd is (repo root under melos/CI, or elsewhere).
  final appDir = Platform.script.resolve('../app').toFilePath();
  final flutter = Platform.isWindows ? 'flutter.bat' : 'flutter';

  stderr.writeln('\$ (cd app && flutter ${flutterArgs.join(' ')})');
  final proc = await Process.start(
    flutter,
    flutterArgs,
    workingDirectory: appDir,
    mode: ProcessStartMode.inheritStdio,
    runInShell: true,
  );
  var code = await proc.exitCode;
  // A production build that came out unprotected is a failed build: nothing is
  // collected, so it cannot be picked up from output/ and shipped.
  if (code == 0 && artifact != null && env == 'prod' && !allowInsecure) {
    final exposed = _exposed(artifact, appDir, obfuscate: obfuscate, symbolsDir: symbolsDir);
    if (exposed.isNotEmpty) {
      _fail('built, but not safe to release:\n${exposed.map((e) => '  - $e').join('\n')}\n'
          'nothing was collected. Pass --allow-insecure to keep it anyway.');
    }
  }
  // run/test/integration produce no artifact to collect.
  if (code == 0 && artifact != null) {
    final version = resolveVersion(flutterArgs, _appVersion(appDir));
    _collect(artifactKey, artifact, brandKey, env, appDir, version);
    if (obfuscate) _collectSymbols(artifact, brandKey, env, appDir, symbolsDir, version);
  }

  if (code == 0 && alsoApk) {
    // The bundle's arguments with the sub-command swapped, so the two can
    // never be built differently. Flutter reuses the compiled Dart from the
    // bundle build, so this adds packaging time only, and the symbols already
    // collected read this APK's crashes too.
    final apk = _artifacts['apk']!;
    final apkArgs = [
      for (final a in flutterArgs)
        if (a == artifact!.build.single) apk.build.single else a,
    ];
    stderr.writeln('\$ (cd app && flutter ${apkArgs.join(' ')})');
    final apkProc = await Process.start(
      flutter,
      apkArgs,
      workingDirectory: appDir,
      mode: ProcessStartMode.inheritStdio,
      runInShell: true,
    );
    code = await apkProc.exitCode;
    if (code == 0) _collect('apk', apk, brandKey, env, appDir, resolveVersion(flutterArgs, _appVersion(appDir)));
  }
  exit(code);
}

/// Extracts `--name=value` from [args] and removes it, so the rest can pass
/// through to flutter untouched. Returns null when absent.
String? _takeOption(List<String> args, String name) {
  final i = args.indexWhere((a) => a.startsWith('--$name='));
  if (i < 0) return null;
  return args.removeAt(i).substring(name.length + 3);
}

/// Copies what was just built to
/// `output/<brand>/<version>/<brand>-v<version>-<env>[-<suffix>].<ext>` (see
/// `output_layout.dart` for the collision rules).
///
/// A copy, not a move: `flutter build` prints the path under `build/`, and
/// tooling that expects it there (an Xcode Organizer upload, a CI step written
/// against the default layout) keeps working.
///
/// Collection failing never fails the build — the artifact exists either way,
/// and turning a good build red over a file copy would be worse than a warning.
void _collect(String artifactKey, Artifact artifact, String brand, String env, String appDir, String version) {
  final root = Directory.fromUri(Platform.script.resolve('..'));
  final destPath =
      '${root.path}/output/${collectedPath(brand: brand, version: version, flavor: env, artifactKey: artifactKey, platform: artifact.platform, ext: artifact.ext)}';
  final outDir = File(destPath).parent;
  final src = Directory('$appDir/${artifact.dir}');

  // ext == null: the artifact IS this directory (web output, a desktop
  // bundle). Collected whole, under a versioned folder name — the web build is
  // deployed by serving these files and a desktop bundle is run in place, so
  // archiving either would only mean unarchiving it again.
  if (artifact.ext == null) {
    if (!src.existsSync()) {
      stderr.writeln('build: warning — built ok but ${artifact.dir} is missing');
      return;
    }
    final dest = Directory(destPath);
    if (dest.existsSync()) dest.deleteSync(recursive: true);
    _copyDir(src, dest);
    stderr.writeln('build: collected → ${_rel(dest.path, root.path)}');
    return;
  }

  final found = _newestWithExtension(src, artifact.ext!);
  if (found == null) {
    stderr.writeln('build: warning — built ok but no .${artifact.ext} found under ${artifact.dir}');
    return;
  }

  final dest = destPath;
  outDir.createSync(recursive: true);
  // A macOS .app carries the right extension but is a directory.
  if (found is Directory) {
    final d = Directory(dest);
    if (d.existsSync()) d.deleteSync(recursive: true);
    _copyDir(found, d);
  } else {
    (found as File).copySync(dest);
  }
  stderr.writeln('build: collected → ${_rel(dest, root.path)}');
}

/// What is wrong with a production build before it is made.
///
/// A blocker stops the build (unless `--allow-insecure`); a warning is printed
/// and the build goes on. Blockers are kept to things that are certainly
/// wrong for a store release, so the check never becomes something people
/// learn to bypass.
({List<String> blockers, List<String> warnings}) _releaseProblems({
  required String artifactKey,
  required String platform,
  required String appDir,
  required File serversFile,
  required bool obfuscate,
  required List<String> passthrough,
}) {
  final blockers = <String>[];
  final warnings = <String>[];

  // Flags handed straight to flutter that would undo the protection this tool
  // adds. Everything after the brand and env reaches flutter untouched, so
  // without this a production build could be weakened without it showing.
  const weakening = {
    '--no-obfuscate': 'turns obfuscation off',
    '--source-maps': 'ships a map from the minified web code back to its source',
    '--debug': 'is a debug build',
    '--profile': 'is a profile build',
    '--no-shrink': 'turns off R8, leaving Java/Kotlin names readable',
    '--no-minify': 'leaves the web code unminified',
    '--dump-info': 'writes a description of the compiled web code next to it',
  };
  for (final a in passthrough) {
    final flag = a.split('=').first;
    final why = weakening[flag];
    if (why != null) blockers.add('$flag $why');
    // -O0 … -O2 keep names and checks that -O4, the release default, removes.
    if (RegExp(r'^-O[0-2]$').hasMatch(a) || RegExp(r'^--dart2js-optimization=O[0-2]$').hasMatch(a)) {
      blockers.add('$a compiles the web code with less optimisation than a release uses');
    }
  }

  // An app bundle exists only to go to Play, and Play needs it signed with the
  // upload key. Without key.properties Gradle signs with the debug key, which
  // anyone has.
  final signed = File('$appDir/android/key.properties').existsSync();
  if (platform == 'android' && !signed) {
    const why = 'no app/android/key.properties, so this would be signed with the debug key';
    (artifactKey == 'aab' ? blockers : warnings).add(why);
  }

  // A placeholder left in the iOS Info.plist reaches the store: App Store
  // Connect rejected an upload over one in a URL scheme (error 90158).
  if (platform == 'ios') {
    final plist = File('$appDir/ios/Runner/Info.plist');
    // Comments are dropped first: only a value that ships counts.
    final shipped =
        plist.existsSync() ? plist.readAsStringSync().replaceAll(RegExp('<!--.*?-->', dotAll: true), '') : '';
    if (shipped.contains('REPLACE_ME')) {
      blockers.add('app/ios/Runner/Info.plist still contains a REPLACE_ME placeholder');
    }
  }

  if (platform != 'web' && !obfuscate) {
    blockers.add('not obfuscated (--obfuscate=off): Dart class and method names are readable in the binary');
  }

  Map<String, dynamic> defines;
  try {
    defines = jsonDecode(serversFile.readAsStringSync()) as Map<String, dynamic>;
  } on Object catch (_) {
    blockers.add('${serversFile.uri.pathSegments.last} is not valid JSON');
    return (blockers: blockers, warnings: warnings);
  }

  // The API a prod build talks to by default is the entry named Production.
  final servers = defines['ENVS'];
  final production = servers is List
      ? servers
          .whereType<Map<dynamic, dynamic>>()
          .where((s) => '${s['name']}'.toLowerCase() == 'production')
          .firstOrNull
      : null;
  final url = '${production?['url'] ?? ''}';
  if (production == null) {
    blockers.add('no "Production" server in ENVS; a prod build would fall back to the first one listed');
  } else if (!url.startsWith('https://')) {
    blockers.add('the Production server is not https ($url)');
  } else if (_isPlaceholderHost(url)) {
    // The tracked template (app/env/shared.example.json) points Production at
    // api.example.com, and CI copies it when the SHARED_ENV_JSON secret is unset.
    blockers.add(
      'the Production server is a placeholder ($url): put the real API in app/env/shared.json '
      '(CI: the SHARED_ENV_JSON secret)',
    );
  }

  for (final e in defines.entries) {
    final v = e.value;
    if (v is! String || !v.contains('REPLACE_ME')) continue;
    blockers.add('${e.key} is still the REPLACE_ME placeholder');
  }

  if ('${defines['SENTRY_DSN'] ?? ''}'.isEmpty) {
    warnings.add('no SENTRY_DSN: crashes from this build will not be reported');
  }
  return (blockers: blockers, warnings: warnings);
}

/// What a finished production build still gives away, checked on what was
/// actually written rather than on the flags that were passed.
List<String> _exposed(Artifact artifact, String appDir, {required bool obfuscate, required String symbolsDir}) {
  final found = <String>[];
  final out = Directory('$appDir/${artifact.dir}');

  // Obfuscation writes its debug info to symbolsDir. None there means the
  // flag did not take effect, whatever was asked for.
  if (obfuscate) {
    final symbols = Directory('$appDir/$symbolsDir');
    final any = symbols.existsSync() && symbols.listSync().any((e) => e.path.endsWith('.symbols'));
    if (!any) found.add('obfuscation produced no debug info under $symbolsDir, so it did not run');
  }

  // R8 writes mapping.txt when, and only when, it renamed the Java/Kotlin side.
  if (artifact.platform == 'android' &&
      _newestNamed(Directory('$appDir/build/app/outputs/mapping'), 'mapping.txt') == null) {
    found.add('no R8 mapping.txt: the Java/Kotlin code was not renamed or shrunk');
  }

  // Files that undo the protection must never sit inside what gets deployed.
  // Web is the case that matters: build/web is served as it is.
  if (artifact.platform == 'web' && out.existsSync()) {
    for (final f in out.listSync(recursive: true, followLinks: false).whereType<File>()) {
      // canvaskit/ is Flutter's rendering engine, the same public files in
      // every Flutter web app. Its .symbols describe the engine, not this app.
      if (f.uri.pathSegments.contains('canvaskit')) continue;
      final name = f.uri.pathSegments.last;
      // flutter.js is Flutter's own loader, the same public script in every
      // Flutter web app; newer Flutter writes its map even with
      // --no-source-maps. It maps the loader, not this app's code.
      if (name == 'flutter.js.map' && f.parent.path == out.path) continue;
      if (name.endsWith('.map') || name.endsWith('.symbols') || name.endsWith('.info.json')) {
        found.add('${_rel(f.path, appDir)} would be served with the site');
      }
    }
  }
  return found;
}

/// Keeps what is needed to read crash reports from an obfuscated build, in
/// `output/<brand>/<version>/symbols/<brand>-v<version>-<env>-<platform>/`:
///
///  * `dart/` — the split debug info; `flutter symbolize` and Sentry use it to
///    turn an obfuscated Dart stack trace back into names;
///  * `android-mapping.txt` — the same for the Java/Kotlin side, which R8
///    renames on every Android release build.
///
/// These files undo the obfuscation, so they stay with whoever builds: they
/// are never uploaded with the app and `output/` is git-ignored. Without the
/// set that matches a build, that build's crashes cannot be read.
void _collectSymbols(Artifact artifact, String brand, String env, String appDir, String symbolsDir, String version) {
  final root = Directory.fromUri(Platform.script.resolve('..'));
  final dest = Directory(
    '${root.path}/output/${collectedSymbolsPath(brand: brand, version: version, flavor: env, platform: artifact.platform)}',
  );
  final src = Directory('$appDir/$symbolsDir');
  if (!src.existsSync() || src.listSync().isEmpty) {
    stderr.writeln('build: warning — obfuscated, but no debug info under $symbolsDir; '
        'crash reports from this build will not be readable');
    return;
  }
  if (dest.existsSync()) dest.deleteSync(recursive: true);
  dest.createSync(recursive: true);
  _copyDirDart(src, Directory('${dest.path}/dart'));
  if (artifact.platform == 'android') {
    final mapping = _newestNamed(Directory('$appDir/build/app/outputs/mapping'), 'mapping.txt');
    mapping?.copySync('${dest.path}/android-mapping.txt');
  }
  stderr.writeln('build: symbols   → ${_rel(dest.path, root.path)}  (keep, never ship)');
}

/// Newest file called [name] anywhere under [dir].
File? _newestNamed(Directory dir, String name) {
  if (!dir.existsSync()) return null;
  final hits = dir
      .listSync(recursive: true, followLinks: false)
      .whereType<File>()
      .where((f) => f.uri.pathSegments.last == name)
      .toList();
  if (hits.isEmpty) return null;
  hits.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
  return hits.first;
}

/// The `version:` line from app/pubspec.yaml, e.g. `0.1.0+1`. `--build-name` /
/// `--build-number` override its halves; see `resolveVersion`.
///
/// The build number is kept: two builds of one version are different
/// artifacts, and dropping it would have the second silently overwrite the
/// first.
String _appVersion(String appDir) {
  final pubspec = File('$appDir/pubspec.yaml');
  if (!pubspec.existsSync()) return 'unknown';
  final line = RegExp(r'^version:\s*(\S+)', multiLine: true).firstMatch(pubspec.readAsStringSync());
  return line?.group(1) ?? 'unknown';
}

/// Newest entity named `*.[ext]` anywhere under [dir].
///
/// Recursive because Flutter nests the app bundle one level deeper
/// (`bundle/<flavor>Release/`) than the APK. Returns an entity rather than a
/// File because a macOS `.app` is a directory.
FileSystemEntity? _newestWithExtension(Directory dir, String ext) {
  if (!dir.existsSync()) return null;
  final hits = dir.listSync(recursive: true, followLinks: false).where((e) => e.path.endsWith('.$ext')).toList();
  if (hits.isEmpty) return null;
  hits.sort((a, b) => b.statSync().modified.compareTo(a.statSync().modified));
  return hits.first;
}

/// Recursively copies [src] to [dest], preserving symlinks.
///
/// On macOS this shells out to `ditto`, which is the only thing that gets a
/// `.app` right: a bundle is full of symlinks (84 in this app's) plus the
/// extended attributes codesign reads. Copying it entry-by-entry flattens the
/// links — measured at 80MB becoming 239MB — and invalidates the signature, so
/// the collected bundle refuses to launch.
///
/// Elsewhere (web output, a Linux/Windows bundle) a plain recursive copy is
/// enough, but it still walks with `followLinks: false` and recreates links as
/// links, for the same reason in miniature.
void _copyDir(Directory src, Directory dest) {
  if (Platform.isMacOS) {
    dest.parent.createSync(recursive: true);
    final res = Process.runSync('ditto', [src.path, dest.path]);
    if (res.exitCode == 0) return;
    stderr.writeln('build: ditto failed, falling back to a plain copy\n${res.stderr}');
  }
  _copyDirDart(src, dest);
}

void _copyDirDart(Directory src, Directory dest) {
  dest.createSync(recursive: true);
  // followLinks: false — otherwise a symlinked directory is walked into and
  // copied as real files, which is the bug this whole function exists to avoid.
  for (final entity in src.listSync(followLinks: false)) {
    final name = entity.path.substring(src.path.length + 1);
    final target = '${dest.path}/$name';
    // Link first: with followLinks off, a link to a directory is a Link, but
    // ordering this last would still be a trap worth not setting.
    if (entity is Link) {
      Link(target).createSync(entity.targetSync(), recursive: true);
    } else if (entity is Directory) {
      _copyDirDart(entity, Directory(target));
    } else if (entity is File) {
      entity.copySync(target);
    }
  }
}

String _rel(String path, String root) => path.startsWith(root) ? path.substring(root.length + 1) : path;

/// Runs build_runner across every workspace package that depends on it (i69n
/// bundles, drift, json/freezed). Packages without build_runner are skipped
/// (running it there errors). Cross-platform; independent of melos wiring.
///
/// Pass `--watch` to rebuild on change. Watch spawns one long-running process
/// per package and streams their output together (Ctrl-C stops them all); a
/// one-shot `build` runs sequentially and fails fast on the first error.
Future<void> _codegen(List<String> extra) async {
  final watch = extra.remove('--watch') || extra.remove('-w');
  final root = Directory.fromUri(Platform.script.resolve('..'));
  final dart = Platform.isWindows ? 'dart.bat' : 'dart';
  final sub = watch ? 'watch' : 'build';

  // Collect candidate package dirs: app + packages/* + modules/* (stable order).
  final candidates = <Directory>[Directory.fromUri(root.uri.resolve('app'))];
  for (final group in const ['packages', 'modules']) {
    final dir = Directory.fromUri(root.uri.resolve(group));
    if (!dir.existsSync()) continue;
    final children = dir.listSync().whereType<Directory>().toList()..sort((a, b) => a.path.compareTo(b.path));
    candidates.addAll(children);
  }

  // Keep only packages that actually depend on build_runner.
  final targets = candidates.where((d) {
    final pubspec = File.fromUri(d.uri.resolve('pubspec.yaml'));
    return pubspec.existsSync() && pubspec.readAsStringSync().contains('build_runner');
  }).toList();
  if (targets.isEmpty) _fail('codegen: no packages depend on build_runner');

  Future<Process> start(Directory d) {
    stderr.writeln('\$ (cd ${d.path} && dart run build_runner $sub)');
    return Process.start(
      dart,
      ['run', 'build_runner', sub],
      workingDirectory: d.path,
      mode: ProcessStartMode.inheritStdio,
      runInShell: true,
    );
  }

  if (watch) {
    // Long-running: one process per package, all streaming; Ctrl-C stops all.
    final procs = await Future.wait(targets.map(start));
    final codes = await Future.wait(procs.map((p) => p.exitCode));
    exit(codes.firstWhere((c) => c != 0, orElse: () => 0));
  }

  // One-shot: sequential, fail fast on the first package that errors.
  for (final d in targets) {
    final code = await (await start(d)).exitCode;
    if (code != 0) exit(code);
  }
  stderr.writeln('build: codegen complete (${targets.length} packages)');
}

/// A device this machine can install onto.
typedef Device = ({String id, String name, String platform});

/// Installs a collected artifact onto a connected device.
///
/// Installs what a previous build left in `output/`, rather than building: the
/// common loop is build once and install onto several devices, and rebuilding
/// each time would cost minutes for nothing. The VS Code task that wants both
/// chains this after a build task.
///
/// Picks the device when there is exactly one, and asks when there are
/// several — a static VS Code picker cannot enumerate what is plugged in right
/// now, so the choice has to happen here.
Future<void> _install(String brand, String env, List<String> args) async {
  final wanted = _takeOption(args, 'artifact') ?? 'ipa';
  if (!_installable.contains(wanted)) {
    _fail("install: cannot push '$wanted' to a device (${_installable.join(' | ')})");
  }

  final artifact = _artifacts[wanted]!;
  final root = Directory.fromUri(Platform.script.resolve('..'));
  final appDir = Platform.script.resolve('../app').toFilePath();
  String pathFor(String version) => '${root.path}/output/${collectedPath(
        brand: brand,
        version: version,
        flavor: env,
        artifactKey: wanted,
        platform: artifact.platform,
        ext: artifact.ext,
      )}';

  // Which version: one named with --build-name / --build-number (the same
  // flags a build takes, each falling back to the pubspec), else the newest
  // collected copy of this brand/flavor/artifact across all version folders —
  // a build number is usually a CI timestamp nobody wants to retype.
  final pinned = args.any((a) => a.startsWith('--build-name') || a.startsWith('--build-number'));
  var file = File(pathFor(resolveVersion(args, _appVersion(appDir))));
  if (!pinned) {
    final brandDir = Directory('${root.path}/output/$brand');
    final hits = brandDir.existsSync()
        ? [
            for (final d in brandDir.listSync().whereType<Directory>())
              if (File(pathFor(d.uri.pathSegments.where((p) => p.isNotEmpty).last)) case final f when f.existsSync()) f,
          ]
        : <File>[]
      // The folder name is the version, which also fixes the filename; newest wins.
      ..sort((x, y) => y.statSync().modified.compareTo(x.statSync().modified));
    if (hits.isNotEmpty) file = hits.first;
  }

  if (!file.existsSync()) {
    _fail('install: no ${_rel(file.path, root.path)}\n'
        '  build it first:  dart run tool/build.dart $wanted $brand $env');
  }

  final explicit = _takeOption(args, 'device');
  final device = explicit != null
      ? (id: explicit, name: explicit, platform: artifact.platform)
      : await _pickDevice(artifact.platform);

  stderr.writeln('install: ${device.name} ← ${_rel(file.path, root.path)}');

  final cmd = switch (artifact.platform) {
    'ios' => ('xcrun', ['devicectl', 'device', 'install', 'app', '--device', device.id, file.path]),
    // -r reinstalls over an existing copy instead of failing on a signature or
    // version clash, which is what iterating on a debug build always hits.
    'android' => ('adb', ['-s', device.id, 'install', '-r', file.path]),
    _ => _fail('install: no installer for ${artifact.platform}'),
  };

  final proc = await Process.start(cmd.$1, cmd.$2, mode: ProcessStartMode.inheritStdio);
  final code = await proc.exitCode;
  if (code != 0) {
    // Listed, not asserted: the tool's own error above says which one it is,
    // and claiming a single cause here would be wrong more often than right.
    stderr.writeln('install: failed. Usual causes:\n'
        '  - the device is locked, unpaired, or not trusted by this machine\n'
        "  - (iOS) the device's UDID is not in the provisioning profile the ipa\n"
        '    was signed with; an ad-hoc build only installs on devices in it\n'
        '  - (iOS) a build signed for the App Store, which never installs directly\n'
        '  - (Android) a different signing key than the installed copy — uninstall first');
  }
  exit(code);
}

/// The connected device for [platform]: the only one, or whichever the user
/// picks from a numbered list.
Future<Device> _pickDevice(String platform) async {
  final devices = platform == 'ios' ? await _iosDevices() : await _androidDevices();

  if (devices.isEmpty) {
    _fail('install: no connected ${platform == 'ios' ? 'iPhone' : 'Android device'}.\n'
        '  Plug it in (or have it on the same network), unlock it, and make sure\n'
        '  it is paired and trusted with this machine.');
  }
  if (devices.length == 1) return devices.single;

  stderr.writeln('install: several devices connected —');
  for (var i = 0; i < devices.length; i++) {
    stderr.writeln('  [${i + 1}] ${devices[i].name}  (${devices[i].id})');
  }
  stderr.write('  choose [1-${devices.length}]: ');

  final answer = stdin.readLineSync()?.trim();
  final choice = int.tryParse(answer ?? '');
  if (choice == null || choice < 1 || choice > devices.length) {
    _fail("install: '$answer' is not one of 1-${devices.length}. "
        'Non-interactively, pass --device=<id>.');
  }
  return devices[choice - 1];
}

/// Connected iPhones, via devicectl.
///
/// JSON rather than parsing the table `devicectl list devices` prints: the
/// table is for humans and its columns shift with device name length.
Future<List<Device>> _iosDevices() async {
  if (!Platform.isMacOS) _fail('install: iOS install is macOS only — devicectl ships with Xcode');

  final tmp = File('${Directory.systemTemp.path}/balsm-devicectl-$pid.json');
  try {
    final res = await Process.run('xcrun', ['devicectl', 'list', 'devices', '--json-output', tmp.path]);
    if (res.exitCode != 0 || !tmp.existsSync()) {
      _fail('install: could not list devices — is Xcode 15+ installed?\n${res.stderr}');
    }
    final parsed = jsonDecode(tmp.readAsStringSync()) as Map<String, dynamic>;
    return ((parsed['result'] as Map<String, dynamic>?)?['devices'] as List? ?? const [])
        .cast<Map<String, dynamic>>()
        .where((d) => (d['hardwareProperties'] as Map?)?['platform'] == 'iOS')
        .where((d) => (d['connectionProperties'] as Map?)?['tunnelState'] == 'connected')
        .map(
          (d) => (
            id: d['identifier'] as String,
            name: (d['deviceProperties'] as Map?)?['name'] as String? ?? 'iPhone',
            platform: 'ios',
          ),
        )
        .toList();
  } finally {
    if (tmp.existsSync()) tmp.deleteSync();
  }
}

/// Connected Android devices, via `adb devices -l`.
///
/// Only rows marked `device` count: `unauthorized` means the trust prompt has
/// not been accepted and `offline` means adb can see it but cannot talk to it,
/// and installing onto either fails with a worse message than this one.
Future<List<Device>> _androidDevices() async {
  final res = await Process.run('adb', ['devices', '-l']);
  if (res.exitCode != 0) {
    _fail('install: adb failed — is the Android SDK platform-tools on PATH?\n${res.stderr}');
  }
  final devices = <Device>[];
  for (final line in const LineSplitter().convert(res.stdout as String).skip(1)) {
    final parts = line.trim().split(RegExp(r'\s+'));
    if (parts.length < 2 || parts[1] != 'device') continue;
    final model = parts.firstWhere((p) => p.startsWith('model:'), orElse: () => '');
    devices.add(
      (
        id: parts[0],
        name: model.isEmpty ? parts[0] : model.substring('model:'.length).replaceAll('_', ' '),
        platform: 'android',
      ),
    );
  }
  return devices;
}

/// True for a host that can never be a real production API: the reserved
/// example / test domains, localhost and loopback or emulator addresses.
bool _isPlaceholderHost(String url) {
  final host = Uri.tryParse(url)?.host.toLowerCase() ?? '';
  if (host.isEmpty) return true;
  const exact = {'localhost', '127.0.0.1', '0.0.0.0', '10.0.2.2', '::1'};
  const suffixes = [
    'example.com',
    'example.org',
    'example.net',
    '.example',
    '.test',
    '.local',
    '.localhost',
    '.invalid',
  ];
  return exact.contains(host) || suffixes.any((s) => host == s.replaceFirst('.', '') || host.endsWith(s));
}
