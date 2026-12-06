import 'dart:convert';

import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';

/// The version check: what a brand's manifest demands of an installed build.
void main() {
  const manifest = '''
  {
    "stores": { "ios": "https://apps.apple.com/app/id1", "android": "ftp://nope" },
    "min": { "ios": "1.0.0" },
    "versions": {
      "1.2.0": { "force": false, "platforms": ["ios", "android"], "notes": { "en": ["one-two"], "ar": ["واحد"] } },
      "1.3.0": { "force": true,  "platforms": ["ios"],            "notes": { "en": ["one-three"] } },
      "1.4.0": { "force": false, "platforms": ["ios", "android"], "date": "2026-10-09",
                 "notes": { "en": [ { "title": "Smarter reminders", "body": " Even offline. " },
                                    { "title": "" }, 7, { "body": "no title" }, "  Fixes  " ] } },
      "1.10.0": { "force": false, "platforms": ["macos"] }
    }
  }''';

  AppUpdateInfo eval(String installed, {String platform = 'ios', String? m = manifest, String lang = 'en'}) =>
      evaluateUpdate(installed: installed, manifest: m, platform: platform, lang: lang);

  group('compareVersions', () {
    test('compares numerically, not as text', () {
      expect(compareVersions('1.10.0', '1.9.3')! > 0, isTrue);
      expect(compareVersions('1.2', '1.2.0'), 0);
      expect(compareVersions('0.1.0+7', '0.1.0'), 0, reason: 'the build number is not the version');
    });

    test('an unreadable version compares to nothing', () {
      expect(compareVersions('abc', '1.0.0'), isNull);
      expect(compareVersions('1.0.0', ''), isNull);
    });
  });

  group('evaluateUpdate', () {
    test('the newest build owes nothing', () {
      expect(eval('1.4.0').status, UpdateStatus.none);
      expect(eval('2.0.0').status, UpdateStatus.none, reason: 'a build ahead of the manifest is fine');
    });

    test('a newer optional release is offered', () {
      final info = eval('1.3.0');
      expect(info.status, UpdateStatus.available);
      expect(info.latest, '1.4.0');
      expect(info.url, 'https://apps.apple.com/app/id1');
      expect(info.installed, '1.3.0');
    });

    test('the installed version is shown without its build number', () {
      expect(eval('1.3.0+42').installed, '1.3.0');
    });

    test('a forced release cannot be skipped by a later optional one', () {
      // 1.3.0 is forced; 1.4.0 after it is not. A 1.2.0 install is still forced.
      final info = eval('1.2.0');
      expect(info.status, UpdateStatus.required);
      expect(info.latest, '1.4.0', reason: 'it is sent to the newest, not the forced one');
    });

    group('forced on some platforms only', () {
      const m = '''
      {
        "versions": {
          "2.0.0": { "platforms": ["ios", "android", "macos"], "force": ["ios"] },
          "2.1.0": { "platforms": ["ios", "android"], "force": ["android", "macos"] }
        }
      }''';

      test('the named platform is forced, the others are only offered it', () {
        expect(eval('1.9.0', m: m).status, UpdateStatus.required);
        expect(eval('1.9.0', platform: 'macos', m: m).status, UpdateStatus.available);
        expect(eval('1.9.0', platform: 'macos', m: m).latest, '2.0.0');
      });

      test('each release is judged on its own list', () {
        // Android is forced by 2.1.0, not by 2.0.0.
        expect(eval('1.9.0', platform: 'android', m: m).status, UpdateStatus.required);
        expect(eval('2.0.0', platform: 'android', m: m).status, UpdateStatus.required);
        // iOS already past its forced release: 2.1.0 is optional there.
        expect(eval('2.0.0', m: m).status, UpdateStatus.available);
      });

      test('a platform is never forced to a release it does not have', () {
        // 2.1.0 names macos in `force` but is not released on macos.
        expect(eval('2.0.0', platform: 'macos', m: m).status, UpdateStatus.none);
      });

      test('an empty or malformed force forces nobody', () {
        void forcesNobody(String force) {
          final bad = '{"versions": {"2.0.0": {"force": $force}}}';
          expect(eval('1.0.0', m: bad).status, UpdateStatus.available, reason: 'force: $force');
        }

        ['[]', 'false', '"ios"', '1', '{"ios": true}', 'null'].forEach(forcesNobody);
      });
    });

    test('a forced release behind the installed build no longer forces', () {
      expect(eval('1.3.0').status, UpdateStatus.available);
    });

    test('a release only counts on the platforms it names', () {
      // 1.3.0 is forced for iOS only.
      expect(eval('1.2.0', platform: 'android').status, UpdateStatus.available);
      expect(eval('1.2.0', platform: 'android').latest, '1.4.0');
      expect(eval('1.4.0', platform: 'macos').latest, '1.10.0');
    });

    test('below the platform minimum is required even with nothing forced', () {
      const m = '{"min": {"ios": "2.0.0"}, "versions": {"2.0.0": {"platforms": ["ios"]}}}';
      final info = eval('1.9.0', m: m);
      expect(info.status, UpdateStatus.required);
      expect(info.latest, '2.0.0');
      expect(eval('1.9.0', m: m, platform: 'android').status, UpdateStatus.none);
    });

    group('nobody is locked out with nothing to install', () {
      test('a minimum above everything on offer is ignored', () {
        // A typo ("10.2.0" for "1.2.0"), or the floor was raised before the
        // release reached the store.
        expect(eval('1.9.0', m: '{"min": {"ios": "2.0.0"}, "versions": {}}').status, UpdateStatus.none);
        const typo = '{"min": {"ios": "10.2.0"}, "versions": {"1.9.5": {}}}';
        expect(eval('1.9.0', m: typo).status, UpdateStatus.available);
      });

      test("a minimum met only by another platform's release is ignored", () {
        const m = '{"min": {"ios": "2.0.0"}, "versions": {"2.0.0": {"platforms": ["android"]}}}';
        expect(eval('1.9.0', m: m).status, UpdateStatus.none);
      });
    });

    group('rollback: a withdrawn release', () {
      String m(Object withdrawn, {bool force = true, String min = ''}) => jsonEncode({
            'min': {if (min.isNotEmpty) 'ios': min},
            'versions': {
              '1.0.0': {
                'notes': {
                  'en': ['one'],
                },
              },
              '1.1.0': {
                'force': force,
                'withdrawn': withdrawn,
                'notes': {
                  'en': ['pulled'],
                },
              },
            },
          });

      test('is not offered, forces nobody, and shows no notes', () {
        final info = eval('1.0.0', m: m(true));
        expect(info.status, UpdateStatus.none);
        expect(info.notes, isEmpty);
      });

      test('can be withdrawn on one platform and stay forced on another', () {
        expect(eval('1.0.0', m: m(['ios'])).status, UpdateStatus.none);
        expect(eval('1.0.0', m: m(['ios']), platform: 'android').status, UpdateStatus.required);
      });

      test('does not hold up the minimum it used to satisfy', () {
        expect(eval('1.0.0', m: m(true, min: '1.1.0')).status, UpdateStatus.none);
      });

      test('leaves whoever already installed it alone until a fix is listed', () {
        expect(eval('1.1.0', m: m(true)).status, UpdateStatus.none);
        final fixed = jsonEncode({
          'versions': {
            '1.1.0': {'withdrawn': true},
            '1.1.1': {
              'force': true,
              'notes': {
                'en': ['fix'],
              },
            },
          },
        });
        expect(eval('1.1.0', m: fixed).status, UpdateStatus.required);
        // Those still on 1.0.0 skip straight to the fix.
        expect(eval('1.0.0', m: fixed).latest, '1.1.1');
        expect(eval('1.0.0', m: fixed).notes.map((n) => n.version), ['1.1.1']);
      });

      test('a release no longer in the file at all is treated the same', () {
        expect(eval('1.0.0', m: '{"versions": {"1.0.0": {}}}').status, UpdateStatus.none);
      });

      test('anything but true or a list withdraws nothing', () {
        void withdrawsNothing(Object w) =>
            expect(eval('1.0.0', m: m(w)).status, UpdateStatus.required, reason: 'withdrawn: $w');
        <Object>['ios', 1, false, <String>[]].forEach(withdrawsNothing);
      });
    });

    group('compatibility: a build keeps reading the file for as long as it is installed', () {
      test('keys it does not know are ignored, at every level', () {
        const future = '''
        {
          "schema": 9, "rollout": {"ios": 0.2}, "channels": ["beta"],
          "stores": {"ios": "https://apps.apple.com/app/id1", "visionos": "https://example.com"},
          "min": {"ios": "1.0.0", "visionos": "9.0.0"},
          "versions": {
            "1.5.0": {"force": false, "platforms": ["ios", "visionos"], "sha": "abc", "rollout": 0.5,
                      "notes": {"en": [{"title": "T", "body": "B", "icon": "star", "link": "https://x"}], "fr": ["F"]}}
          }
        }''';
        final info = eval('1.4.0', m: future);
        expect(info.status, UpdateStatus.available);
        expect(info.latest, '1.5.0');
        expect(info.notes.single.items.single.title, 'T');
      });

      test('a known key with a value of a new type counts as absent, and never forces', () {
        const future = '''
        {
          "stores": ["https://apps.apple.com"], "min": "2.0.0",
          "versions": {
            "1.5.0": {"force": {"ios": true}, "platforms": "ios", "date": 20261009, "notes": "<p>html</p>",
                      "withdrawn": {"ios": true}}
          }
        }''';
        final info = eval('1.4.0', m: future);
        expect(info.status, UpdateStatus.available);
        expect(info.url, kAppDownloadUrl);
        expect(info.notes, isEmpty);
      });

      test('the first manifest ever shipped still reads the same', () {
        const v1 = '{"stores": {"ios": "https://apps.apple.com/app/id1"}, "min": {}, '
            '"versions": {"0.2.0": {"force": false, "platforms": ["ios"], "date": "2026-10-10T09:00:00Z", '
            '"notes": {"en": [{"title": "Update prompts", "body": "b"}]}}, '
            '"0.1.0": {"force": false, "platforms": ["ios"], "date": "2026-10-09", "notes": {"en": ["First"]}}}}';
        final info = eval('0.1.0', m: v1);
        expect(info.status, UpdateStatus.available);
        expect(info.latest, '0.2.0');
        expect(info.notes.single.items.single.body, 'b');
        expect(info.notes.single.hasTime, isTrue);
      });
    });

    test('notes cover every release the build is behind, newest first', () {
      final notes = eval('1.1.0').notes;
      expect(notes.map((n) => n.version), ['1.4.0', '1.3.0', '1.2.0']);
      expect(notes[1].items.single.title, 'one-three');
    });

    test('a note is a title with an optional body, or just a string; bad entries are dropped', () {
      final note = eval('1.3.0').notes.single;
      expect(note.date, DateTime(2026, 10, 9));
      expect(note.items.map((i) => i.title), ['Smarter reminders', 'Fixes']);
      expect(note.items.first.body, 'Even offline.');
      expect(note.items.last.body, isEmpty);
    });

    test('notes are plain text: markup is not interpreted, and HTML strings are not notes', () {
      const m = '{"versions": {"2.0.0": {"notes": {"en": [{"title": "<b>Bold</b>", "body": "a &amp; b"}]}}, '
          '"2.1.0": {"notes": {"en": "<p>old html form</p>"}}}}';
      final notes = eval('1.0.0', m: m).notes;
      expect(notes.single.version, '2.0.0', reason: 'a string where a list belongs is ignored');
      expect(notes.single.items.single.title, '<b>Bold</b>');
      expect(notes.single.items.single.body, 'a &amp; b');
    });

    test('a release with no usable notes contributes none', () {
      const m = '{"versions": {"2.0.0": {"notes": {"en": []}}, "2.1.0": {"notes": {"en": ["  "]}}, "2.2.0": {}}}';
      final info = eval('1.0.0', m: m);
      expect(info.status, UpdateStatus.available);
      expect(info.notes, isEmpty);
    });

    test('notes come in the asked language, falling back to English', () {
      final notes = eval('1.1.0', lang: 'ar').notes;
      expect(notes.last.items.single.title, 'واحد');
      expect(notes.first.items.first.title, 'Smarter reminders', reason: '1.4.0 has no Arabic');
    });

    test('a non-https store link is not followed', () {
      expect(eval('1.2.0', platform: 'android').url, kAppDownloadUrl);
    });

    test('fails open: a bad manifest never blocks the app', () {
      void failsOpen(String? m) => expect(eval('0.0.1', m: m).status, UpdateStatus.none, reason: 'manifest: $m');
      <String?>[
        null,
        '',
        'not json',
        '[]',
        '{"versions": "nope"}',
        '{"versions": {"x.y": {"force": true}}}',
        '{"versions": {"9.0.0": "nope"}}',
        '{"min": {"ios": "soon"}}',
      ].forEach(failsOpen);
    });

    test('a build the manifest does not list is left alone', () {
      // Dev and unreleased builds must not be treated as retired.
      expect(eval('1.3.5').status, UpdateStatus.available);
      expect(eval('7.7.7').status, UpdateStatus.none);
    });

    test('an unreadable installed version is left alone', () {
      expect(eval('dev').status, UpdateStatus.none);
    });
  });

  group('release date', () {
    test('a day stays a day', () {
      final when = parseReleaseDate('2026-10-09')!;
      expect(when.hasTime, isFalse);
      expect(when.date, DateTime(2026, 10, 9));
      expect(formatReleaseDate(ReleaseNote(version: '1.0.0', date: when.date)), '09/10/2026');
    });

    test('a date and time is one instant, whatever zone it was written in', () {
      final utc = parseReleaseDate('2026-10-09T14:30:00Z')!;
      final cairo = parseReleaseDate('2026-10-09T17:30:00+03:00')!;
      expect(utc.hasTime, isTrue);
      expect(utc.date, DateTime.utc(2026, 10, 9, 14, 30));
      expect(cairo.date, utc.date);
    });

    test("a time with no zone is read as UTC, not as the phone's local time", () {
      expect(parseReleaseDate('2026-10-09T14:30:00')!.date, DateTime.utc(2026, 10, 9, 14, 30));
      expect(parseReleaseDate('2026-10-09 14:30')!.date, DateTime.utc(2026, 10, 9, 14, 30));
    });

    test("a time is shown in the reader's own zone", () {
      final at = DateTime.utc(2026, 10, 9, 14, 30);
      final local = at.toLocal();
      String two(int n) => n.toString().padLeft(2, '0');
      expect(
        formatReleaseDate(ReleaseNote(version: '1.0.0', date: at, hasTime: true)),
        '${two(local.day)}/${two(local.month)}/${local.year} ${two(local.hour)}:${two(local.minute)}',
      );
    });

    test('nonsense is no date at all', () {
      void isNoDate(Object? raw) =>
          expect(parseReleaseDate(raw)?.date.year, anyOf(isNull, isNot(2026)), reason: '$raw');
      <Object?>[null, 7, '', 'soon', '2026-13-45T99:99'].forEach(isNoDate);
      expect(formatReleaseDate(const ReleaseNote(version: '1.0.0')), '');
    });

    test("the manifest's date reaches the note, with or without a time", () {
      const m = '{"versions": {"2.0.0": {"date": "2026-10-09T14:30:00Z", "notes": {"en": ["a"]}}, '
          '"1.5.0": {"date": "2026-09-01", "notes": {"en": ["b"]}}}}';
      final notes = eval('1.0.0', m: m).notes;
      expect(notes.first.hasTime, isTrue);
      expect(notes.first.date, DateTime.utc(2026, 10, 9, 14, 30));
      expect(notes.last.hasTime, isFalse);
      expect(notes.last.date, DateTime(2026, 9));
    });
  });

  group('full release notes link', () {
    test('is narrowed to this build: brand, platform, language, installed version', () {
      final uri = Uri.parse(
        evaluateUpdate(
          installed: '1.2.0+9',
          manifest: manifest,
          platform: 'ios',
          lang: 'ar',
          brand: AppBrand.balsm_pro,
        ).notesUrl!,
      );
      expect('${uri.scheme}://${uri.host}${uri.path}', 'https://pro.balsm.health/whats-new');
      expect(uri.queryParameters, {'brand': 'balsm_pro', 'from': '1.2.0', 'platform': 'ios', 'lang': 'ar'});
    });

    test('a manifest may point somewhere else, over https only', () {
      const base = '{"versions": {"2.0.0": {}}, "more": ';
      final custom = Uri.parse(eval('1.0.0', m: '$base"https://pro.balsm.health/notes?x=1"}').notesUrl!);
      expect(custom.host, 'pro.balsm.health');
      expect(custom.queryParameters['x'], '1');
      expect(custom.queryParameters['from'], '1.0.0');
      expect(eval('1.0.0', m: '$base"javascript:alert(1)"}').notesUrl, startsWith(releaseNotesUrl(AppBrand.balsm)));
      expect(eval('1.0.0', m: '${base}7}').notesUrl, startsWith(releaseNotesUrl(AppBrand.balsm)));
    });

    test('nothing to update, nothing to link', () {
      expect(eval('9.9.9').notesUrl, isNull);
    });
  });

  group('per brand', () {
    test('every brand reads its own manifest', () {
      expect(appVersionUrl(AppBrand.balsm), 'https://app.balsm.health/version/balsm.json');
      expect(appVersionUrl(AppBrand.balsm_pro), 'https://pro.balsm.health/version/balsm_pro.json');
      expect(AppBrand.values.map(appVersionUrl).toSet().length, AppBrand.values.length);
    });

    test('every brand is served from a host of its own', () {
      // Storage, sessions and service workers are isolated by host, not path.
      expect(AppBrand.values.map((b) => b.webHost).toSet().length, AppBrand.values.length);
      void servedFromOwnHost(AppBrand b) {
        expect(b.webHost, endsWith('.balsm.health'), reason: b.name);
        expect(b.webHost, isNot(contains('/')), reason: b.name);
        expect(b.webOrigin, 'https://${b.webHost}');
      }

      AppBrand.values.forEach(servedFromOwnHost);
    });

    test('the patient app host never moves', () {
      // Printed permanent QR codes and shipped deep links point at it.
      expect(AppBrand.balsm.webHost, 'app.balsm.health');
    });

    test('a brand is named in the language of the sentence around it', () {
      expect(AppBrand.balsm.nameIn('en'), 'Balsm');
      expect(AppBrand.balsm_pro.nameIn('en'), 'Balsm Pro');
      expect(AppBrand.balsm.nameIn('ar'), 'بلسم');
      expect(AppBrand.balsm_pro.nameIn('ar'), 'بلسم برو');
    });
  });
}
