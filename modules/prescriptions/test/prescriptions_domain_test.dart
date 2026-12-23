import 'package:core/core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prescriptions/prescriptions.dart';

/// Synthetic placeholders only.
void main() {
  Prescription rx({String id = 'r1', String? source, String? reference, DateTime? until}) => Prescription(
        id: PrescriptionId.value(id),
        userId: const UserId.value('u-1'),
        clinician: 'Test clinician',
        source: source,
        reference: reference,
        validUntil: until,
        issuedAt: DateTime.utc(2026),
        createdAt: DateTime.utc(2026),
      );

  test('a line reads from json, taking the old "desc" key as its note', () {
    final line = PrescribedItem.fromJson(const {'name': 'Item A', 'desc': 'Old note'});
    expect(line, const PrescribedItem(name: 'Item A', notes: 'Old note'));
  });

  test('a line writes only what it has, and compares by value', () {
    const make = PrescribedItem.new;
    final full = make(name: 'Item A', dose: 'Dose A', notes: 'Note A');
    expect(full.toJson(), {'name': 'Item A', 'dose': 'Dose A', 'notes': 'Note A'});
    expect(make(name: 'Item A').toJson(), {'name': 'Item A'});
    expect(full, make(name: 'Item A', dose: 'Dose A', notes: 'Note A'));
    expect(full.hashCode, make(name: 'Item A', dose: 'Dose A', notes: 'Note A').hashCode);
    expect(full, isNot(make(name: 'Item A')));
  });

  test('source decides who entered it, the reference only when it is unknown', () {
    expect(rx(source: 'clinic').isSelf, isFalse);
    expect(rx(source: 'self', reference: 'REF').isSelf, isTrue);
    expect(rx().isSelf, isTrue);
    expect(rx(reference: '').isSelf, isTrue);
    expect(rx(reference: 'REF').isSelf, isFalse);
  });

  test('copyWith replaces what is given and keeps the rest', () {
    final base = rx(until: DateTime.utc(2027));
    final same = base.copyWith();
    expect((same.clinician, same.validUntil, same.createdAt), ('Test clinician', base.validUntil, base.createdAt));
    final edited = base.copyWith(
      clinician: 'B',
      title: 'T',
      specialty: 'S',
      reference: 'R',
      source: 'self',
      attachmentPath: 'p',
      attachmentKind: 'pdf',
      items: const [PrescribedItem(name: 'Item A')],
      issuedAt: DateTime.utc(2026, 2),
      validUntil: DateTime.utc(2028),
    );
    expect(
      (edited.clinician, edited.title, edited.specialty, edited.reference, edited.source),
      ('B', 'T', 'S', 'R', 'self'),
    );
    expect((edited.attachmentPath, edited.attachmentKind, edited.items.single.name), ('p', 'pdf', 'Item A'));
    expect((edited.issuedAt, edited.validUntil, edited.id), (DateTime.utc(2026, 2), DateTime.utc(2028), base.id));
  });

  test('identity is the id', () {
    expect(rx(), rx(source: 'clinic'));
    expect(rx().hashCode, rx(source: 'clinic').hashCode);
    expect(rx(), isNot(rx(id: 'r2')));
  });

  test('ids are minted local, parse, or stay null', () {
    expect(PrescriptionId.uuid().value, isNot(PrescriptionId.uuid().value));
    expect(PrescriptionId.fromString('a'), const PrescriptionId.value('a'));
    expect(PrescriptionId.fromString(null), isNull);
    const empty = PrescriptionId.empty;
    expect(empty().value, isEmpty);
  });

  test('the not-deletable error says why', () {
    expect(const PrescriptionNotDeletableException().toString(), 'Only patient-entered prescriptions can be deleted.');
  });
}
