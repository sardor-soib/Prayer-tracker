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

/// On-time share (0-100) of [items] over [from]..[to], or null with no data. Counts each (day, item) on days
/// where [days] holds (closed, tracked, not flagged): ada = on time; another state or no box = not on time;
/// menstrual boxes are skipped.
int? onTimeShare(Map<String, BoxState> states, Iterable<String> items, String from, String to, bool Function(String) days) {
  var n = 0, ok = 0;
  for (var d = from; d.compareTo(to) <= 0; d = addDays(d, 1)) {
    if (!days(d)) continue;
    for (final it in items) {
      final st = states['$d/$it'];
      if (st == BoxState.menstrual) continue;
      n++;
      if (st == BoxState.ada) ok++;
    }
  }
  return n == 0 ? null : (100 * ok / n).round();
}

/// [onTimeShare] per 7-day bucket from [from] (the last bucket may be shorter).
List<int?> onTimeSeries(Map<String, BoxState> states, Iterable<String> items, String from, String to, bool Function(String) days) => [
  for (var w = from; w.compareTo(to) <= 0; w = addDays(w, 7))
    onTimeShare(states, items, w, addDays(w, 6).compareTo(to) < 0 ? addDays(w, 6) : to, days),
];
