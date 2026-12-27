import 'package:emergency_card/emergency_card.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('EmergencyCardSnapshot', () {
    test('round-trips, with and without a contact', () {
      final empty = EmergencyCardSnapshot(createdAt: DateTime.utc(2000));
      expect(empty.hasAnyData, isFalse);
      expect(EmergencyCardSnapshot.fromJsonString(empty.toJsonString()).primaryContact, isNull);

      final full = EmergencyCardSnapshot.fromJson({
        'bloodType': 'O+',
        'allergyNames': ['synthetic-allergy'],
        'conditionNames': ['synthetic-condition'],
        'primaryContact': {'name': 'Contact', 'phone': '000'},
        'createdAt': '2000-01-01T00:00:00Z',
      });
      final back = EmergencyCardSnapshot.fromJsonString(full.toJsonString());
      expect(back.bloodType!.code, 'O+');
      expect(back.allergyNames, ['synthetic-allergy']);
      expect(back.conditionNames, ['synthetic-condition']);
      expect(back.primaryContact, (name: 'Contact', phone: '000'));
      expect(back.hasAnyData, isTrue);
    });

    test('refuses more than the maximum list sizes', () {
      expect(
        () => EmergencyCardSnapshot(createdAt: DateTime.utc(2000), allergyNames: List.filled(51, 'a')),
        throwsArgumentError,
      );
      expect(
        () => EmergencyCardSnapshot(createdAt: DateTime.utc(2000), conditionNames: List.filled(11, 'c')),
        throwsArgumentError,
      );
    });
  });

  group('EmergencyQrToken', () {
    const jti = QrTokenId.value('j');

    test('permanent, expired and revoked states', () {
      const permanent = EmergencyQrToken(jti: jti, expiresAt: null, ttlSeconds: 0);
      expect((permanent.isPermanent, permanent.isActive), (true, true));
      final expired = permanent.copyWith(expiresAt: DateTime.utc(2000), ttlSeconds: 60);
      expect((expired.isExpired, expired.isActive, expired.ttlSeconds), (true, false, 60));
      final revoked = permanent.copyWith(revokedAt: DateTime.utc(2000), jti: const QrTokenId.value('k'));
      expect((revoked.isRevoked, revoked.isActive, revoked.jti.value), (true, false, 'k'));
    });

    test('round-trips with and without dates', () {
      for (final token in [
        const EmergencyQrToken(jti: jti, expiresAt: null, ttlSeconds: 0),
        EmergencyQrToken(jti: jti, expiresAt: DateTime.utc(2001), revokedAt: DateTime.utc(2000), ttlSeconds: 1),
      ]) {
        expect(EmergencyQrToken.fromJson(token.toJson()).toJson(), token.toJson());
      }
    });
  });

  test('copying a permanent record with nothing changed keeps it', () {
    const record = PermanentQrRecord(jti: 'j', keyB64Url: 'k', etag: 'e', qrUrl: 'u', synced: false);
    expect(record.copyWith().toJson(), record.toJson());
  });

  test('a token id comes from a string only when there is one', () {
    expect(QrTokenId.fromString(null), isNull);
    expect(QrTokenId.fromString('j')!.value, 'j');
    expect(const QrTokenId.empty().value, isEmpty);
  });

  test('events carry the token id and expiry, nothing else', () {
    const jti = QrTokenId.value('j');
    final minted = EmergencyQrTokenMinted(jti: jti, expiresAt: DateTime.utc(2000));
    expect(minted.eventName, 'emergency_qr_token_minted');
    expect(minted.toJson(), {'jti': 'j', 'expiresAt': '2000-01-01T00:00:00.000Z'});
    const revoked = EmergencyQrTokenRevoked(jti: jti);
    expect(revoked.eventName, 'emergency_qr_token_revoked');
    expect(revoked.toJson(), {'jti': 'j'});
  });
}
