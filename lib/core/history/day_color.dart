import '../box.dart';
import '../dates.dart';

enum DayColor { grey, blue, green, yellow, red, empty }

/// Colour of one day from its obligatory boxes (D6). [menstrual] = female and the day is flagged.
DayColor dayColor(List<BoxState> obligatory, {required bool menstrual, required bool closed}) {
  if (menstrual) return DayColor.grey;
  if (!closed) return DayColor.empty;
  final s = [
    for (final x in obligatory)
      if (x != BoxState.menstrual && x != BoxState.open) x,
  ];
  if (s.isEmpty) return DayColor.empty; // a closed day before history started is not "all on time"
  if (s.every((x) => x == BoxState.ada)) return DayColor.blue;
  if (!s.contains(BoxState.owed)) return DayColor.green;
  if (s.every((x) => x == BoxState.owed)) return DayColor.red;
  return DayColor.yellow;
}

/// Owed total at the end of each day from..to (inclusive), prefix sum over [deltas] (date -> delta),
/// including all deltas before [from].
List<int> owedSeries(Map<String, int> deltas, String from, String to) {
  var n = 0;
  for (final e in deltas.entries) {
    if (e.key.compareTo(from) < 0) n += e.value;
  }
  return [for (var d = from; d.compareTo(to) <= 0; d = addDays(d, 1)) n += deltas[d] ?? 0];
}

/// Sums per-item deltas of [items] into one date -> delta map (By days graph).
Map<String, int> sumDeltas(Map<String, Map<String, int>> perItem, Iterable<String> items) {
  final out = <String, int>{};
  for (final i in items) {
    for (final e in (perItem[i] ?? const <String, int>{}).entries) {
      out.update(e.key, (v) => v + e.value, ifAbsent: () => e.value);
    }
  }
  return out;
}
