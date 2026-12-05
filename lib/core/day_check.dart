import 'box_repo.dart';
import 'dates.dart';
import 'module.dart';
import 'settings.dart';

/// Closes every finished day not yet closed, once. Safe to call on every app open.
Future<void> runDayCheck(DateTime now, List<TrackerModule> mods, BoxRepo repo, Settings s) async {
  for (final m in mods) {
    final today = await m.prayerDay(now);
    if (s.firstDay == null) await s.setFirstDay(today);
    // A module never checked starts today, so one added later does not owe the days before it existed.
    if (s.lastChecked(m.id) == null) await s.setLastChecked(m.id, addDays(today, -1));
    var d = addDays(s.lastChecked(m.id)!, 1);
    String? closed;
    // The marker is saved once (each save rebuilds the app), also when a close throws; closeDay is idempotent.
    try {
      while (d.compareTo(today) < 0) {
        await m.closeDay(d, repo, s);
        closed = d;
        d = addDays(d, 1);
      }
    } finally {
      if (closed != null) await s.setLastChecked(m.id, closed);
    }
  }
}
