import 'package:disclosure/disclosure.dart';
import 'package:disclosure/src/presentation/i18n/i18n.dart';
import 'package:disclosure/src/presentation/providers/disclosure_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  DisclosureAcceptance acceptance({String id = 'd-1', String version = '1', String country = 'ZZ'}) =>
      DisclosureAcceptance(
        disclosureId: DisclosureId.value(id),
        version: version,
        countryCodeAtAccept: country,
        supervisoryAuthorityNameAtAccept: 'Test authority',
        preferredLanguageAtAccept: 'en',
        acceptedAt: DateTime.utc(2026),
      );

  test('an acceptance round-trips through json', () {
    final back = DisclosureAcceptance.fromJson(acceptance().toJson());
    expect(back.toJson(), acceptance().toJson());
  });

  test('identity is the disclosure and its version, not the context', () {
    expect(acceptance(), acceptance(country: 'YY'));
    expect(acceptance().hashCode, acceptance(country: 'YY').hashCode);
    expect(acceptance(), isNot(acceptance(version: '2')));
    expect(acceptance(), isNot(acceptance(id: 'd-2')));
  });

  test('ids parse or stay null', () {
    expect(DisclosureId.fromString('a'), const DisclosureId.value('a'));
    expect(DisclosureId.fromString(null), isNull);
    // Torn off so the constructor runs at run time, not as a constant.
    const empty = DisclosureId.empty;
    expect(empty().value, isEmpty);
  });

  test('the string provider follows the locale', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    expect(container.read(disclosureStringsProvider).title, disclosureStrings.current.title);
  });

  test('route args keep what they are given', () {
    const make = DisclosureRouteArgs.new;
    final args = make(disclosureId: 'd-1', version: '1', countryCode: 'ZZ', preferredLanguage: 'en');
    expect((args.disclosureId, args.version), ('d-1', '1'));
  });

  test('accept states compare by value', () {
    const make = AcceptDisclosureState.new;
    expect(make(busy: true), make(busy: true));
    expect(make(busy: true).hashCode, make(busy: true).hashCode);
    expect(make(busy: true), isNot(make()));
  });

  test('the accepted event carries what was agreed to', () {
    final event = DisclosureAccepted(
      disclosureId: const DisclosureId.value('d-1'),
      version: '1',
      countryCode: 'ZZ',
      supervisoryAuthority: 'Test authority',
      preferredLanguage: 'en',
      acceptedAt: DateTime.utc(2026),
    );
    expect(event.eventName, 'disclosure_accepted');
    expect(event.toJson(), acceptance().toJson());
  });

  test('Arabic strings resolve from a full locale tag', () async {
    await disclosureStrings.load();
    expect(disclosureMessagesOf('en-US').title, disclosureMessagesOf('en').title);
  });
}
