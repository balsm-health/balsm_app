import 'dart:math';

import 'package:meta/meta.dart';

/// When a change was made, in an order every phone agrees on: a hybrid
/// logical clock's time, counter and phone.
///
/// A change made after seeing another always sorts after it, even when a
/// phone's clock is wrong ([SyncStamp.next]).
@immutable
class SyncStamp implements Comparable<SyncStamp> {
  const SyncStamp(this.ms, this.counter, this.phone);

  /// The starting version of an item that was here before sync was turned on.
  /// Two phones holding the same value give it the same stamp ([valueHash] in
  /// place of a phone), so nothing looks changed. An empty value never beats
  /// a filled one of the same date.
  const SyncStamp.starting(this.ms, {required bool isEmpty, required String valueHash})
      : counter = isEmpty ? 0 : 1,
        phone = '$_startMark$valueHash';

  /// Like [SyncStamp.starting], for an item that was changed before anyone had
  /// looked at it: this value may be the one that was here before, or the
  /// change. It takes nobody's place and gives its own up only to someone who
  /// saw it, so the patient is asked where another phone says otherwise.
  const SyncStamp.unsure(this.ms, {required bool isEmpty, required String valueHash})
      : counter = isEmpty ? 0 : 1,
        phone = '$_unsureMark$valueHash';

  /// The stamp of an edit made at [at] on [phone] that has seen [after].
  factory SyncStamp.next(DateTime at, String phone, {Iterable<SyncStamp> after = const []}) {
    final now = at.millisecondsSinceEpoch;
    final last = after.fold<SyncStamp?>(null, (a, b) => a == null || b > a ? b : a);
    return last == null || now > last.ms ? SyncStamp(now, 0, phone) : SyncStamp(last.ms, last.counter + 1, phone);
  }

  /// The stamp of a change nobody knows the time of: just after what it
  /// replaces ([after]) and no later, so it never beats an edit made since.
  factory SyncStamp.justAfter(Iterable<SyncStamp> after, String phone) => SyncStamp.next(longAgo, phone, after: after);

  /// Reads [encode]'s form. Throws [FormatException] on anything else.
  factory SyncStamp.parse(String text) {
    final parts = text.split('.');
    final ms = int.tryParse(parts.first);
    final counter = parts.length == 3 ? int.tryParse(parts[1]) : null;
    if (ms == null || counter == null || ms < 0 || counter < 0 || parts[2].isEmpty) {
      throw const FormatException('malformed sync stamp');
    }
    return SyncStamp(ms, counter, parts[2]);
  }

  /// The time of what the app decides by itself: any choice the patient made
  /// is later.
  static final longAgo = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  static const _startMark = '~';
  static const _unsureMark = '?';

  final int ms;
  final int counter;
  final String phone;

  bool get isStarting => phone.startsWith(_startMark) || isUnsure;

  bool get isUnsure => phone.startsWith(_unsureMark);

  /// Of a value that was empty when it was first looked at.
  bool get isNeverFilled => isStarting && counter == 0;

  DateTime get time => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);

  /// This stamp, or [ceiling] when it claims to be later than that: a phone
  /// set to 2030 must not win forever.
  SyncStamp clampedTo(DateTime ceiling) =>
      ms <= ceiling.millisecondsSinceEpoch ? this : SyncStamp(ceiling.millisecondsSinceEpoch, counter, phone);

  /// Just after this one, for a mark every phone must work out the same.
  SyncStamp get bumped => SyncStamp(ms, counter + 1, phone);

  bool operator >(SyncStamp other) => compareTo(other) > 0;

  bool operator >=(SyncStamp other) => compareTo(other) >= 0;

  @override
  int compareTo(SyncStamp other) => [
        ms.compareTo(other.ms),
        counter.compareTo(other.counter),
        // An edit beats a starting version of the same moment.
        (isStarting ? 0 : 1).compareTo(other.isStarting ? 0 : 1),
        phone.compareTo(other.phone),
      ].firstWhere((c) => c != 0, orElse: () => 0);

  String encode() => '$ms.$counter.$phone';

  static String newPhoneId([Random? random]) => _randomHex(8, random);

  /// A random name for a synced copy, a scope or an object.
  static String newObjectName() => _randomHex(16);

  static String _randomHex(int bytes, [Random? random]) {
    final rng = random ?? Random.secure();
    return List.generate(bytes, (_) => rng.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  @override
  bool operator ==(Object other) =>
      other is SyncStamp && other.ms == ms && other.counter == counter && other.phone == phone;

  @override
  int get hashCode => Object.hash(ms, counter, phone);

  @override
  String toString() => encode();
}

/// How far this phone's clock is from the cloud's.
@immutable
class ClockCorrection {
  const ClockCorrection._(this.offset);

  /// However small the difference: a change stamped later than the cloud's own
  /// time would be read as made earlier on the other phone, and the two would
  /// disagree about which is newer. The answer takes a moment to arrive, so
  /// the result is a little early, never late.
  factory ClockCorrection.between({required DateTime phone, required DateTime cloud}) =>
      ClockCorrection._(cloud.difference(phone));

  static const none = ClockCorrection._(Duration.zero);

  final Duration offset;

  DateTime apply(DateTime phoneTime) => phoneTime.add(offset);
}
