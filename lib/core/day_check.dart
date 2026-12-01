import 'box_repo.dart';
import 'dates.dart';
import 'module.dart';
import 'settings.dart';

/// Closes every finished day not yet closed, once. Safe to call on every app open.
Future<void> runDayCheck(DateTime now, List<TrackerModule> mods, BoxRepo repo, Settings s) async {
  for (final m in mods) {
    final today = await m.prayerDay(now);
    if (s.firstDay == null) await s.setFirstDay(today);
    var d = addDays(s.lastChecked(m.id) ?? addDays(s.firstDay!, -1), 1);
    while (d.compareTo(today) < 0) {
      await m.closeDay(d, repo, s);
      await s.setLastChecked(m.id, d);
      d = addDays(d, 1);
    }
  }
}
