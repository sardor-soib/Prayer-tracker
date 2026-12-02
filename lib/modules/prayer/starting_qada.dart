import 'dart:math';

import '../../core/box.dart';
import '../../core/dates.dart';

/// Upper bound on days written by one generation (D3): untrusted input must not build an unbounded list.
const kMaxStartingDays = 36500;

/// Text field -> count. Null for empty, non-digits, negative, or more than 9 digits (no defaults, FR-008.7).
int? parseCount(String text) {
  final t = text.trim();
  return RegExp(r'^\d{1,9}$').hasMatch(t) ? int.parse(t) : null;
}

Map<String, int> owedByYears(int years, List<String> items) {
  if (years < 0) throw ArgumentError.value(years, 'years', 'must not be negative');
  return {for (final i in items) i: years * 365};
}

Map<String, int> owedByDays(int days, List<String> items) {
  if (days < 0) throw ArgumentError.value(days, 'days', 'must not be negative');
  return {for (final i in items) i: days};
}

/// Calendar days from [a] to [b] on UTC dates, so DST cannot shift the result.
int _diff(DateTime a, DateTime b) =>
    DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// Days from (birth + bulughAge years) to prayingStart, 0 if not positive, same for every item.
Map<String, int> owedByAge(
    {required DateTime birth, required int bulughAge, required DateTime prayingStart, required List<String> items}) {
  if (bulughAge < 0) throw ArgumentError.value(bulughAge, 'bulughAge', 'must not be negative');
  final days = max(0, _diff(DateTime(birth.year + bulughAge, birth.month, birth.day), prayingStart));
  return {for (final i in items) i: days};
}

/// Generated 'prayer' boxes ending the day before [firstDay] (or before [prayingStart], followed by an ada
/// region up to firstDay−1). Per item the newest `n` days are owed, the rest of the span is qada (spec §4).
List<Box> generateHistory({required Map<String, int> owed, required String firstDay, DateTime? prayingStart}) {
  if (owed.values.any((n) => n < 0)) throw ArgumentError.value(owed, 'owed', 'must not be negative');
  final start = prayingStart == null ? null : ymd(prayingStart);
  if (start != null && start.compareTo(firstDay) > 0) {
    throw ArgumentError.value(prayingStart, 'prayingStart', 'must not be after firstDay');
  }
  final span = owed.values.fold(0, max);
  final adaDays = start == null ? 0 : _diff(parseYmd(start), parseYmd(firstDay));
  if (span + adaDays > kMaxStartingDays) throw ArgumentError('more than $kMaxStartingDays days');
  final end = addDays(start ?? firstDay, -1);
  final dates = [for (var i = 0; i < span; i++) addDays(end, -i)];
  final out = <Box>[
    for (final e in owed.entries)
      for (var i = 0; i < span; i++)
        Box('prayer', e.key, dates[i], i < e.value ? BoxState.owed : BoxState.qada, generated: true),
  ];
  for (var d = start; d != null && d.compareTo(firstDay) < 0; d = addDays(d, 1)) {
    for (final item in owed.keys) {
      out.add(Box('prayer', item, d, BoxState.ada, generated: true));
    }
  }
  return out;
}
