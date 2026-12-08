import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'set_state_baseline.dart';

/// Layering rules from CLAUDE.md, enforced instead of documented.
///
/// These held when written. They are the kind of rule that rots silently — a
/// single convenience import is invisible in review and only shows up later as
/// a module that cannot be tested or replaced. Failing here costs one line to
/// read; finding it after the fact costs a refactor.
void main() {
  final root = _repoRoot();
  final modules = Directory('${root.path}/modules')
      .listSync()
      .whereType<Directory>()
      .map((d) => d.path.split(Platform.pathSeparator).last)
      .toList()
    ..sort();

  test('the module list was actually discovered', () {
    expect(modules, isNotEmpty, reason: 'repo root resolved to ${root.path}');
    expect(modules, contains('records'));
  });

  group('modules are independent', () {
    test('no module imports another module', () {
      final offenders = <String>[];
      for (final m in modules) {
        for (final f in _dartFiles('${root.path}/modules/$m/lib')) {
          for (final other in modules) {
            if (other == m) continue;
            if (f.text.contains('package:$other/')) {
              offenders.add('${f.rel(root)} imports package:$other/');
            }
          }
        }
      }
      expect(
        offenders,
        isEmpty,
        reason: 'cross-module reads go through core contracts/ports, never a '
            'direct import:\n${offenders.join('\n')}',
      );
    });

    test('no module declares another module as a dependency', () {
      final offenders = <String>[];
      for (final m in modules) {
        final pubspec = File('${root.path}/modules/$m/pubspec.yaml');
        if (!pubspec.existsSync()) continue;
        final deps = pubspec.readAsStringSync();
        for (final other in modules) {
          if (other == m) continue;
          if (RegExp('^  $other:', multiLine: true).hasMatch(deps)) {
            offenders.add('modules/$m/pubspec.yaml declares $other');
          }
        }
      }
      // A declared-but-unused dependency is worse than a used one: it makes the
      // boundary look optional and lets the next import in without review.
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    });
  });

  group('layers point inward', () {
    test('domain depends on nothing above it', () {
      final banned = RegExp(
        r"import\s+'[^']*(?:infrastructure|application|presentation)/|import\s+'package:flutter_riverpod/",
      );
      final offenders = <String>[];
      for (final m in modules) {
        for (final f in _dartFiles('${root.path}/modules/$m/lib/src/domain')) {
          if (banned.hasMatch(f.text)) offenders.add(f.rel(root));
        }
      }
      expect(
        offenders,
        isEmpty,
        reason: 'the domain layer must not know about storage, use cases, '
            'widgets or DI:\n${offenders.join('\n')}',
      );
    });

    test("nothing outside a module names that module's Drift classes", () {
      // Each module's barrel deliberately exports its own `Drift*` class so the
      // module's own tests can construct one against an in-memory database.
      // That is the whole permitted blast radius: application, presentation and
      // the app shell type against the port, per CLAUDE.md.
      final drift = RegExp(r'\bDrift[A-Z]\w*\b');
      final offenders = <String>[];
      final roots = <String>[
        '${root.path}/app/lib',
        for (final m in modules) '${root.path}/modules/$m/lib',
      ];
      for (final dir in roots) {
        final owner = dir.contains('/modules/') ? dir.split('/modules/')[1].split('/').first : null;
        for (final f in _dartFiles(dir)) {
          if (f.path.contains('/infrastructure/')) continue;
          // The composition root is the one place whose job IS naming
          // concretes — it binds implementations into ports so that nothing
          // else has to. Exempting it does not widen the blast radius: every
          // consumer still types against the port, which is what the rule
          // protects. Narrow by design — `brands/<brand>/main_<brand>.dart`
          // only, not the whole shell.
          if (RegExp(r'/brands/[^/]+/main_[^/]+\.dart$').hasMatch(f.path)) continue;
          if (owner != null && f.path.endsWith('/$owner.dart')) continue; // the barrel
          for (final hit in drift.allMatches(_stripCommentsAndImports(f.text))) {
            offenders.add('${f.rel(root)}: ${hit.group(0)}');
          }
        }
      }
      expect(offenders, isEmpty, reason: offenders.join('\n'));
    });
  });

  group('telemetry goes through the facade', () {
    // Everything that logs goes through core's `AnalyticsLogger`, so the
    // composition root decides which backends run and no call site can bypass
    // the PHI scrub the adapters apply on the way out. Same shape as the Drift
    // rule above: name the concretes in exactly one place.
    //
    // This lives here rather than in balsm_boundary_lint because custom_lint is
    // commented out of every package's analysis_options.yaml (isolate leak,
    // 2026-07-31), so a rule added there would never run.
    const vendors = ['sentry_flutter', 'sentry', 'posthog_flutter', 'firebase_analytics', 'mixpanel_flutter'];

    /// The adapters and SDK inits — an `AnalyticsLogger` implementation, or the
    /// setup the composition root calls. Extending this list is the review
    /// moment where a new backend's scrub and consent gate get checked.
    const adapters = [
      '/packages/core/lib/src/telemetry/sentry_analytics_logger.dart',
      '/packages/core/lib/src/telemetry/posthog_analytics_logger.dart',
      '/packages/core/lib/src/telemetry/posthog_init.dart',
      '/packages/core/lib/src/crash/sentry_init.dart',
      // Reads Sentry's own client state for the Dev Config diagnostics screen.
      '/packages/core/lib/src/dev/dev_diagnostics.dart',
      // PostHog as a feature-flag source, behind FeatureFlagSource.
      '/packages/core/lib/src/flags/posthog_flag_source.dart',
      // Choice-only, consent-gated PostHog surveys and their context observer.
      '/packages/core/lib/src/telemetry/survey_guard.dart',
    ];

    test('no vendor SDK is imported outside its adapter', () {
      final offenders = <String>[];
      final roots = <String>[
        '${root.path}/app/lib',
        '${root.path}/packages/core/lib',
        for (final m in modules) '${root.path}/modules/$m/lib',
      ];
      for (final dir in roots) {
        for (final f in _dartFiles(dir)) {
          if (adapters.any(f.path.endsWith)) continue;
          for (final vendor in vendors) {
            if (f.text.contains('package:$vendor/')) {
              offenders.add('${f.rel(root)} imports package:$vendor/');
            }
          }
        }
      }
      expect(
        offenders,
        isEmpty,
        reason: 'use ref.watch(analyticsLoggerProvider), or add a new backend '
            'adapter to the `adapters` list above:\n${offenders.join('\n')}',
      );
    });

    test('the adapter list is real, so the rule cannot pass vacuously', () {
      for (final adapter in adapters) {
        expect(File('${root.path}$adapter').existsSync(), isTrue, reason: 'stale exemption: $adapter');
      }
    });
  });

  test('session credentials have one secure store', () {
    // On Android the FlutterSecureStorage options pick the backing file. Sign-in
    // wrote through SecureStorageWrapper while boot and the auth interceptor
    // built their own default-options store — a different, empty file — so
    // every Android restart looked signed out. Found by the deep-link device run.
    final tokenKey = RegExp(r"'balsm\.(user_id|refresh_token|access_token)'");
    final offenders = <String>[
      for (final dir in [
        '${root.path}/app/lib',
        '${root.path}/packages/core/lib',
        for (final m in modules) '${root.path}/modules/$m/lib',
      ])
        for (final f in _dartFiles(dir))
          if (tokenKey.hasMatch(f.text) && f.text.contains('FlutterSecureStorage(')) f.rel(root),
    ];
    expect(offenders, isEmpty, reason: 'use SecureStorageWrapper.storage:\n${offenders.join('\n')}');
  });

  test('setState stays at or below its baseline', () {
    // CODING_STANDARDS §7 limits setState to view-local state, but nothing
    // enforced it and ~500 calls crept in (agent-lessons 2026-11-22). Data goes
    // into a Notifier; this ratchet keeps the backlog from growing back.
    final call = RegExp(r'\bsetState\(');
    final counts = <String, int>{
      for (final dir in [
        '${root.path}/app/lib',
        '${root.path}/packages/core/lib',
        for (final m in modules) '${root.path}/modules/$m/lib',
      ])
        for (final f in _dartFiles(dir))
          if (call.allMatches(_stripCommentsAndImports(f.text)).length case final n when n > 0) f.rel(root): n,
    };
    final paths = {...counts.keys, ...setStateBaseline.keys};
    final offenders =
        paths.map((path) => _setStateOffence(path, counts[path] ?? 0, setStateBaseline[path] ?? 0)).nonNulls.toList();
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  // A text field named only by its hint is placeholder-only to a screen
  // reader: the hint is gone once the patient types, and the drawn label above
  // is a separate node. Every shared field carries its label on its own node.
  test('every AuthInput and PhoneField carries its label', () {
    final call = RegExp(r'\b(AuthInput|PhoneField)\(');
    final dirs = [
      '${root.path}/app/lib',
      ...modules.map((m) => '${root.path}/modules/$m/lib'),
    ];
    final offenders = dirs
        .expand(_dartFiles)
        .expand(
          (f) => call.allMatches(f.text).where((m) {
            final args = _argsAt(f.text, m.end);
            // The constructor declaration itself, not a call.
            if (args.trimLeft().startsWith('{')) return false;
            return !args.contains('semanticsLabel:');
          }).map((m) => '${f.path}:${'\n'.allMatches(f.text.substring(0, m.start)).length + 1}'),
        )
        .toList();
    expect(offenders, isEmpty, reason: 'pass semanticsLabel: (the visible label) to these fields');
  });

  // The same rule for every raw text field: its own node carries a name that
  // outlives typing. The checkable convention is either a floating
  // `labelText:` in its decoration, or a `Semantics(label: …)` directly around
  // it (which merges into the text field's node), with the drawn label above in
  // ExcludeSemantics. A field named only by its hint passes its hint as that
  // label and draws it with `withUnspokenHint()`.
  test('every TextField and TextFormField is named by its label', () {
    // Path suffix → (fields, why they need no name of their own).
    const allowed = <String, (int, String)>{
      'app/lib/balsm_app/screens/add_email_password_sheet.dart': (
        1,
        'hidden OTP input; the boxes are the named control'
      ),
      'app/lib/balsm_app/screens/go_online_sheet.dart': (1, 'hidden OTP input; the boxes are the named control'),
      'app/lib/balsm_app/screens/auth_flow.dart': (1, 'hidden OTP input; the boxes are the named control'),
      'app/lib/balsm_app/screens/account_link_flow.dart': (1, 'hidden OTP input; the boxes are the named control'),
      'packages/core/lib/src/kit/widgets/balsm_otp_row.dart': (1, 'invisible per-digit inputs under the named row'),
      'packages/core/lib/src/kit/widgets/auth_input.dart': (
        1,
        'built as `field`, then wrapped in Semantics(label: semanticsLabel); guarded by the AuthInput test above',
      ),
    };
    final field = RegExp(r'(?<![\w.])(TextField|TextFormField)\(');
    final dirs = [
      '${root.path}/app/lib',
      '${root.path}/packages/core/lib',
      ...modules.map((m) => '${root.path}/modules/$m/lib'),
    ];
    bool named(String text, int start, int argsStart) {
      final args = _argsAt(text, argsStart);
      if (args.contains('labelText:')) return true;
      final (name, outer) = _enclosingCall(text, start) ?? ('', '');
      return name == 'Semantics' && outer.replaceFirst(args, '').contains(RegExp(r'\blabel:'));
    }

    final unnamed = dirs.expand(_dartFiles).expand((f) {
      final rel = f.rel(root);
      final lines = field
          .allMatches(f.text)
          .where((m) {
            final lineStart = f.text.lastIndexOf('\n', m.start) + 1;
            return !f.text.substring(lineStart, m.start).trimLeft().startsWith('//');
          })
          .where((m) => !named(f.text, m.start, m.end))
          .map((m) => '\n'.allMatches(f.text.substring(0, m.start)).length + 1)
          .toList();
      final allowance = allowed.entries.where((e) => rel.endsWith(e.key)).map((e) => e.value.$1).firstOrNull ?? 0;
      return lines.length == allowance ? const <String>[] : lines.map((l) => '$rel:$l');
    }).toList();
    expect(
      unnamed,
      isEmpty,
      reason: 'wrap these fields in Semantics(label: <the visible label>) and ExcludeSemantics the drawn label',
    );
  });

  test('every route, sheet and dialog has a screen name', () {
    // Product analytics names a screen after its route (AnalyticsRouteObserver);
    // an unnamed route is a screen PostHog cannot see. showAppSheet and
    // pushFamilyScreen take a required `name`; raw routes pass `settings:` or
    // `routeSettings:` with RouteSettings(name: …).
    final opener = RegExp(
      r'\b(MaterialPageRoute|CupertinoPageRoute|PageRouteBuilder|DialogRoute|ModalBottomSheetRoute|'
      'showModalBottomSheet|showDialog|showGeneralDialog|showCupertinoModalPopup|showCupertinoDialog|'
      r'showDatePicker|showTimePicker|showDateRangePicker)\b(<[^(]*>)?\(',
    );
    final offenders = <String>[];
    for (final dir in [
      '${root.path}/app/lib',
      '${root.path}/packages/core/lib',
      for (final m in modules) '${root.path}/modules/$m/lib',
    ]) {
      for (final f in _dartFiles(dir)) {
        final text = _stripCommentsAndImports(f.text);
        for (final m in opener.allMatches(text)) {
          final args = _callArguments(text, m.end);
          if (!args.contains('settings:') && !args.contains('routeSettings:')) {
            offenders.add('${f.rel(root)}: ${m.group(1)} without a RouteSettings name');
          }
        }
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });

  test('a Semantics button that excludes its child carries the tap itself', () {
    // `excludeSemantics: true` drops everything below, including the tap
    // action a GestureDetector / Pressable / InkWell would have given the node:
    // TalkBack and VoiceOver then announce a button that a double tap cannot
    // press. Flutter's labeledTapTargetGuideline only looks at nodes that
    // already have a tap, so it cannot see this. Found on a device (#200).
    final semantics = RegExp(r'\bSemantics\(');
    final tapInChild = RegExp(r'\b(onTap|onPressed|GestureDetector|InkWell|Pressable|PressHighlight)\b');
    final offenders = <String>[];
    for (final dir in [
      '${root.path}/app/lib',
      '${root.path}/packages/core/lib',
      for (final m in modules) '${root.path}/modules/$m/lib',
    ]) {
      for (final f in _dartFiles(dir)) {
        final text = _stripCommentsAndImports(f.text);
        for (final m in semantics.allMatches(text)) {
          final args = _callArguments(text, m.end);
          final head = args.split(RegExp(r'\bchild:')).first;
          final excludes = RegExp(r'excludeSemantics:\s*true').hasMatch(head);
          final isButton = RegExp(r'\bbutton:\s*true').hasMatch(head);
          final tapsItself = RegExp(r'\bon(Tap|LongPress):').hasMatch(head);
          if (excludes && isButton && !tapsItself && tapInChild.hasMatch(args.substring(head.length))) {
            offenders.add('${f.rel(root)}: Semantics(button, excludeSemantics) without onTap');
          }
        }
      }
    }
    expect(offenders, isEmpty, reason: offenders.join('\n'));
  });
}

/// The text between the `(` that ends at [start] and its matching `)`.
String _callArguments(String text, int start) {
  var depth = 1;
  for (var i = start; i < text.length; i++) {
    final c = text[i];
    if (c == '(') depth++;
    if (c == ')' && --depth == 0) return text.substring(start, i);
  }
  return text.substring(start);
}

/// The message for one file whose `setState` count breaks the ratchet in
/// `set_state_baseline.dart`, or null when [count] is acceptable for [baseline].
String? _setStateOffence(String path, int count, int baseline) {
  if (count > baseline && baseline == 0) {
    return '$path adds $count setState: data belongs in a Notifier (CODING_STANDARDS §7)';
  }
  if (count > baseline) {
    return '$path has $count setState, baseline $baseline: move the new state into a Notifier (§7)';
  }
  // Strict in both directions, so the headroom a migration frees cannot be
  // spent again later without anyone noticing.
  if (count < baseline) {
    return count == 0
        ? '$path has no setState left: remove it from set_state_baseline.dart'
        : '$path has $count setState, baseline $baseline: lower it in set_state_baseline.dart';
  }
  return null;
}

/// Walks up from the test's working directory to the melos workspace root.
Directory _repoRoot() {
  var dir = Directory.current;
  for (var i = 0; i < 6; i++) {
    if (Directory('${dir.path}/modules').existsSync() && Directory('${dir.path}/packages').existsSync()) {
      return dir;
    }
    dir = dir.parent;
  }
  fail('could not locate the workspace root above ${Directory.current.path}');
}

class _Source {
  _Source(this.path, this.text);
  final String path;
  final String text;
  String rel(Directory root) => path.replaceFirst('${root.path}/', '');
}

Iterable<_Source> _dartFiles(String dir) sync* {
  final d = Directory(dir);
  if (!d.existsSync()) return;
  for (final e in d.listSync(recursive: true).whereType<File>()) {
    if (!e.path.endsWith('.dart') || e.path.endsWith('.g.dart')) continue;
    yield _Source(e.path, e.readAsStringSync());
  }
}

/// Drops `//` comments and import/export lines so prose about a class and the
/// one wiring import that binds it are not mistaken for type coupling.
String _stripCommentsAndImports(String source) => source.split('\n').where((l) {
      final t = l.trimLeft();
      return !t.startsWith('//') && !t.startsWith('import ') && !t.startsWith('export ') && !t.startsWith('show ');
    }).join('\n');

/// The callee name and the arguments of the call whose parenthesis encloses
/// [offset], or null at the top level.
(String, String)? _enclosingCall(String source, int offset) {
  var depth = 0;
  var i = offset - 1;
  while (i >= 0) {
    final c = source[i];
    if (c == ')') depth++;
    if (c == '(') {
      if (depth == 0) {
        final before = source.substring(i < 120 ? 0 : i - 120, i);
        final name = RegExp(r'([\w.]+)\s*(<[^()]*>)?\s*$').firstMatch(before)?.group(1) ?? '';
        return (name, _argsAt(source, i + 1));
      }
      depth--;
    }
    i--;
  }
  return null;
}

/// The text between the parenthesis opened just before [start] and its match.
String _argsAt(String source, int start) {
  var depth = 1;
  var i = start;
  while (i < source.length && depth > 0) {
    final c = source[i];
    if (c == '(') depth++;
    if (c == ')') depth--;
    i++;
  }
  return source.substring(start, i - 1);
}
