import 'backup_manifest.dart';

/// Days of backup history kept one copy a day (`backup.jsx` BkHistory: "a
/// copy for each of the last 7 days").
const kHistoryDailyCopies = 7;

/// Weeks before those kept one copy a week ("and one a week for the 4 weeks
/// before").
const kHistoryWeeklyCopies = 4;

/// How long history reaches back, in days: the daily copies and the weekly
/// ones before them. A copy saved before a restore is kept this long.
const int kHistoryWindowDays = kHistoryDailyCopies + kHistoryWeeklyCopies * 7;

/// The generations of [newestFirst] (newest first, as in a manifest) that a
/// backup keeps at [now], in the same order:
///
/// * the two newest, always (the guarantee from before history existed: a
///   corrupt latest snapshot still has one to fall back to);
/// * the newest of each of the last [kHistoryDailyCopies] calendar days
///   (today included), in the phone's time zone;
/// * among older ones, the newest of each of the [kHistoryWeeklyCopies] most
///   recent calendar weeks (Sunday to Saturday);
/// * every copy saved before a restore (`beforeRestore`) younger than
///   [kHistoryWindowDays], even if a later one the same day would otherwise
///   take its day's place.
///
/// Days and weeks are calendar ones, not counted back from [now], so a
/// generation that is the newest of its day or week stays so as time passes
/// (each run keeps what the last one kept, minus what aged out); counting
/// back from [now] would let each newer copy push the weekly ones out.
///
/// A generation with no `createdAt` (written before history) is kept only as
/// one of the two newest. A date in the future (the clock moved back) counts
/// as today. Pure: never reads the clock or the store.
List<ManifestGeneration> retainGenerations(List<ManifestGeneration> newestFirst, DateTime now) {
  final today = _dayNumber(now);
  final lastWeek = _weekOf(today - kHistoryDailyCopies);
  int? dayOf(ManifestGeneration g) {
    final at = g.createdAt;
    if (at == null) return null;
    final d = _dayNumber(at);
    return d > today ? today : d;
  }

  String? slot(int? day) {
    if (day == null) return null;
    if (today - day < kHistoryDailyCopies) return 'day $day';
    final week = _weekOf(day);
    return lastWeek - week < kHistoryWeeklyCopies ? 'week $week' : null;
  }

  final taken = <String>{};
  return newestFirst.indexed
      .where((e) {
        final (i, g) = e;
        final day = dayOf(g);
        final s = slot(day);
        // `add` claims the slot for the newest generation in it (the list is
        // newest first), so it runs for every dated one, kept or not.
        final newestInSlot = s != null && taken.add(s);
        final pinned = g.beforeRestore && day != null && today - day < kHistoryWindowDays;
        return i < 2 || newestInSlot || pinned;
      })
      .map((e) => e.$2)
      .toList();
}

/// The calendar day of [t] in the phone's time zone, as a day number (days
/// since 1 Jan 1970), so differences are whole days whatever daylight saving
/// does.
int _dayNumber(DateTime t) {
  final local = t.toLocal();
  return DateTime.utc(local.year, local.month, local.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
}

/// The calendar week (Sunday to Saturday) of day number [day]. Day 3 (4 Jan
/// 1970) was a Sunday.
int _weekOf(int day) => (day + 4) ~/ 7;
