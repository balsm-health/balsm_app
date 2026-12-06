import 'package:app/balsm_app/app_state.dart';
import 'package:app/balsm_app/care/care_entity.dart';
import 'package:app/balsm_app/deep_link_handler.dart' show deepLinkKind, deletionLinkWebUri;
import 'package:app/balsm_app/deep_links.dart';
import 'package:app/balsm_app/routes.dart';
import 'package:deletion/deletion.dart' show DeletionLinkAction;
import 'package:flutter_test/flutter_test.dart';

/// The deep-link route table. Every URL shape the app can be opened with —
/// App Link / Universal Link, the `balsm://` scheme, and the web shell's own
/// `Uri.base` — must reach the same destination with the same arguments.
void main() {
  DeepLinkTarget? parse(String url) => parseDeepLink(Uri.parse(url));

  group('the three URL shapes agree', () {
    void check(String url) {
      test(url, () {
        final t = parse(url);
        expect(t, isA<TabTarget>());
        expect((t! as TabTarget).tab, AppTab.meds);
      });
    }

    ['https://app.balsm.health/meds', 'balsm://meds', 'http://localhost:8080/meds'].forEach(check);
  });

  group('profile QR carries its arguments', () {
    test('token id from the path, key from the #k= fragment', () {
      final t = parse('https://app.balsm.health/t/01J8XyZaBc#k=Zm9v-YmFy_c2Vj')! as EmergencyCardTarget;
      expect(t.tokenId, '01J8XyZaBc', reason: 'case preserved — the id is case-sensitive');
      expect(t.key, 'Zm9v-YmFy_c2Vj', reason: 'base64url key untouched');
      expect(t.requiresSession, isFalse, reason: 'the scanner is a first responder, not the owner');
    });

    test('legacy /emergency/ alias and the custom scheme parse identically', () {
      void check(String url) {
        final t = parse(url)! as EmergencyCardTarget;
        expect(t.tokenId, '01J8XyZaBc');
        expect(t.key, 'abc');
      }

      ['https://app.balsm.health/emergency/01J8XyZaBc#k=abc', 'balsm://t/01J8XyZaBc#k=abc'].forEach(check);
    });

    test('a link that lost its fragment still routes, with no key', () {
      final t = parse('https://app.balsm.health/t/01J8XyZaBc')! as EmergencyCardTarget;
      expect(t.key, isNull);
    });
  });

  group('magic sign-in link', () {
    test('https and custom-scheme forms carry the token', () {
      void check(String url) => expect((parse(url)! as MagicLinkTarget).token, 'tok_123');
      ['https://app.balsm.health/auth/link?t=tok_123', 'balsm://auth/link?t=tok_123'].forEach(check);
    });

    test('the link says what it was sent for, and is a sign-in when it does not', () {
      MagicLinkPurpose purposeOf(String url) => (parse(url)! as MagicLinkTarget).purpose;

      expect(purposeOf('balsm://auth/link?t=tok_123'), MagicLinkPurpose.signIn);
      expect(purposeOf('balsm://auth/link?t=tok_123&p=delete'), MagicLinkPurpose.deleteAccount);
      expect(purposeOf('https://app.balsm.health/auth/link?t=tok_123&p=reset'), MagicLinkPurpose.resetPassword);
      // A purpose this build has not heard of must still sign the person in.
      expect(purposeOf('balsm://auth/link?t=tok_123&p=something-new'), MagicLinkPurpose.signIn);
      expect((parse('balsm://auth/link?t=tok_123&p=delete')! as MagicLinkTarget).token, 'tok_123');
    });

    test('a truncated link routes with no token, so it can be reported as malformed', () {
      expect((parse('balsm://auth/link')! as MagicLinkTarget).token, isNull);
      expect((parse('balsm://auth/link?t=')! as MagicLinkTarget).token, isNull);
    });
  });

  group('account deletion, current and legacy paths', () {
    test('delete', () {
      expect(parse('https://app.balsm.health/delete-account'), isA<DeleteAccountTarget>());
      expect(parse('https://app.balsm.health/account/delete'), isA<DeleteAccountTarget>());
    });

    test('cancel', () {
      expect(parse('https://app.balsm.health/delete-account-cancel'), isA<DeleteAccountCancelTarget>());
      expect(parse('https://app.balsm.health/account/delete-cancelled'), isA<DeleteAccountCancelTarget>());
    });
  });

  group('emailed deletion confirm / cancel links', () {
    test('confirm on the API host, the token from token= (or the older t=)', () {
      final t = parse('https://api.balsm.health/deletion/confirm?token=Tok_AbC')! as DeletionEmailLinkTarget;
      expect((t.confirm, t.token, t.requiresSession), (true, 'Tok_AbC', false));
      expect((parse('https://api-stg.balsm.health/deletion/confirm?t=x')! as DeletionEmailLinkTarget).token, 'x');
    });

    test('cancel, and the balsm:// form', () {
      final t = parse('balsm://deletion/cancel?token=k')! as DeletionEmailLinkTarget;
      expect((t.confirm, t.token), (false, 'k'));
    });

    test('a truncated link carries no token', () {
      expect((parse('https://api.balsm.health/deletion/confirm')! as DeletionEmailLinkTarget).token, isNull);
      expect((parse('balsm://deletion/cancel?token=')! as DeletionEmailLinkTarget).token, isNull);
    });

    test('the telemetry kind never carries the token', () {
      final t = parse('https://api.balsm.health/deletion/confirm?token=secret')!;
      expect(t.kind, 'account_delete_link_confirm');
      expect(deepLinkKind(Uri.parse('balsm://deletion/cancel?token=secret')), 'account_delete_link_cancel');
    });

    test('the browser fallback always opens the API host page', () {
      // Already on the API host: as is.
      final onApi = Uri.parse('https://api.balsm.health/deletion/confirm?token=a');
      expect(deletionLinkWebUri(onApi, 'https://api.balsm.health', DeletionLinkAction.confirm, 'a'), onApi);
      // Any other host (the web app's own domain would route straight back
      // into the app and loop): rebuilt on the API host.
      expect(
        deletionLinkWebUri(
          Uri.parse('https://app.balsm.health/deletion/confirm?t=a'),
          'https://api.balsm.health',
          DeletionLinkAction.confirm,
          'a',
        ).toString(),
        'https://api.balsm.health/deletion/confirm?token=a',
      );
      expect(
        deletionLinkWebUri(
          Uri.parse('http://localhost:8080/deletion/cancel?token=c'),
          'https://api-stg.balsm.health/',
          DeletionLinkAction.cancel,
          'c',
        ).toString(),
        'https://api-stg.balsm.health/deletion/cancel?token=c',
      );
      expect(
        deletionLinkWebUri(
          Uri.parse('balsm://deletion/cancel?t=b'),
          'https://api-stg.balsm.health',
          DeletionLinkAction.cancel,
          'b',
        ).toString(),
        'https://api-stg.balsm.health/deletion/cancel?token=b',
      );
    });
  });

  group('signed-in shell', () {
    test('every tab has a link', () {
      void check(AppTab tab) {
        final t = parse('https://app.balsm.health/${tab.id}');
        expect(t!.requiresSession, isTrue, reason: tab.id);
        if (tab == AppTab.map) {
          expect(t, isA<MapTarget>(), reason: 'the map takes a type filter');
        } else {
          expect((t as TabTarget).tab, tab);
        }
      }

      AppTab.values.forEach(check);
    });

    test('every pushed screen has a link', () {
      void check(AppScreen screen) {
        final t = parse('https://app.balsm.health/${screen.path}');
        expect(t, isA<ScreenTarget>(), reason: screen.path);
        expect((t! as ScreenTarget).screen, screen);
        expect(t.requiresSession, isTrue);
      }

      AppScreen.values.forEach(check);
    });

    test('trailing slash, case and campaign params do not change the destination', () {
      final t = parse('https://app.balsm.health/Profile/Privacy/?utm_source=newsletter');
      expect((t! as ScreenTarget).screen, AppScreen.privacy);
    });
  });

  group('map type filter', () {
    Set<CareEntityType> types(String url) => (parse(url)! as MapTarget).types;

    test('a bare /map is unfiltered — empty means "All", like the map itself', () {
      expect(types('https://app.balsm.health/map'), isEmpty);
    });

    test('a single type', () {
      expect(types('https://app.balsm.health/map?type=pharmacy'), {CareEntityType.pharmacy});
    });

    test('a comma list, repeated params, or both', () {
      const both = {CareEntityType.pharmacy, CareEntityType.lab};
      expect(types('https://app.balsm.health/map?type=pharmacy,lab'), both);
      expect(types('https://app.balsm.health/map?type=pharmacy&type=lab'), both);
      expect(types('balsm://map?type=pharmacy,lab&type=scan'), {...both, CareEntityType.scan});
    });

    test('case and whitespace do not matter', () {
      expect(types('https://app.balsm.health/map?type=Pharmacy,%20LAB'), {CareEntityType.pharmacy, CareEntityType.lab});
    });

    test('an unknown type is dropped, never coerced to clinic', () {
      // CareEntityType.fromWire falls back to clinic; a typo in a campaign link
      // must not become a clinics-only map.
      expect(types('https://app.balsm.health/map?type=pharmacyy'), isEmpty);
      expect(types('https://app.balsm.health/map?type=pharmacy,nope'), {CareEntityType.pharmacy});
    });

    test('every care type is reachable by its wire id', () {
      void check(CareEntityType type) => expect(types('https://app.balsm.health/map?type=${type.wire}'), {type});
      CareEntityType.values.forEach(check);
    });

    test('campaign params ride alongside without affecting the filter', () {
      expect(types('https://app.balsm.health/map?type=lab&utm_source=newsletter'), {CareEntityType.lab});
    });
  });

  group('PatientAppState.openMap', () {
    test('switches to the map tab and issues the filter', () {
      final s = PatientAppState()..openMap(types: {CareEntityType.pharmacy});
      expect(s.tab, AppTab.map);
      expect(s.mapFilterRequest!.types, {CareEntityType.pharmacy});
    });

    test('the same filter twice is still two distinct requests', () {
      // So a second tap on the same link re-applies over a filter the patient
      // changed by hand in between.
      final s = PatientAppState()..openMap(types: {CareEntityType.lab});
      final first = s.mapFilterRequest!.serial;
      s.openMap(types: {CareEntityType.lab});
      expect(s.mapFilterRequest!.serial, isNot(first));
    });
  });

  group('not a deep link / unknown', () {
    test('the bare root is not a deep link — a normal web load or launch', () {
      expect(parse('https://app.balsm.health/'), isNull);
      expect(parse('https://app.balsm.health'), isNull);
      expect(parse('balsm://'), isNull);
    });

    test('an unknown path is an UnknownTarget, never a guessed destination', () {
      expect(parse('https://app.balsm.health/nope'), isA<UnknownTarget>());
      expect(parse('https://app.balsm.health/t/'), isA<UnknownTarget>(), reason: 'no token id');
      expect(parse('https://app.balsm.health/t/a/b'), isA<UnknownTarget>());
    });
  });

  group('telemetry kind', () {
    test('is a constant label, never a slice of the URL', () {
      const urls = [
        'balsm://auth/link?t=live-credential-token',
        'https://app.balsm.health/t/01J8XYZ#k=Zm9vYmFyc2VjcmV0',
      ];
      void check(String url) {
        final kind = parse(url)!.kind;
        void expectAbsent(String secret) => expect(kind, isNot(contains(secret)));
        ['live-credential-token', 'Zm9vYmFyc2VjcmV0', '01J8XYZ'].forEach(expectAbsent);
      }

      urls.forEach(check);
    });
  });
}
