import '../../core/box.dart';
import '../../core/box_repo.dart';
import '../../core/dates.dart';
import '../../core/module.dart';
import '../../core/settings.dart';
import 'prayer_rules.dart';
import 'starting_qada.dart';

export 'prayer_rules.dart' show allPrayers, fardPrayers, DayTimes;

typedef TimesLookup = Future<DayTimes?> Function(String date);

class PrayerModule implements TrackerModule {
  final BoxRepo repo;
  final Settings settings;
  final TimesLookup timesFor;
  PrayerModule(this.repo, this.settings, this.timesFor);

  @override
  String get id => 'prayer';

  // v1 schema (no release yet, ADR-012); after the first release a schema change is a kDbUpgrades step.
  static const List<String> migrationSql = [
    'CREATE TABLE IF NOT EXISTS times(date TEXT PRIMARY KEY, fajr TEXT NOT NULL, sunrise TEXT NOT NULL, '
        'dhuhr TEXT NOT NULL, asr TEXT NOT NULL, maghrib TEXT NOT NULL, isha TEXT NOT NULL, lastthird TEXT NOT NULL)',
  ];

  @override
  List<String> items(Settings s) =>
      [for (final p in allPrayers) if ((p != 'witr' || s.witr) && (p != 'qiyam' || s.qiyam)) p];

  @override
  Set<String> get allItems => allPrayers.toSet();

  @override
  Set<String> qadaItems(Settings s) => {...fardPrayers, if (s.witr) 'witr'};

  @override
  Future<String> prayerDay(DateTime now) async => prayerDayOf(now, await timesFor(ymd(now)));

  @override
  Future<void> closeDay(String date, BoxRepo repo, Settings s) async {
    final menstrual = await repo.isMenstrual(date);
    for (final item in qadaItems(s)) {
      final st = await repo.get(id, item, date);
      if (st == null || st == BoxState.open || (menstrual && st == BoxState.owed)) {
        await repo.set(id, item, date, menstrual ? BoxState.menstrual : BoxState.owed);
      }
    }
  }

  bool isClosed(String date) => (settings.lastChecked(id) ?? '').compareTo(date) >= 0;

  /// Tick or untick a prayer prayed on time. Unticking a closed obligatory day makes it owed.
  Future<void> setAda(String item, String date, bool on) => repo.set(
      id,
      item,
      date,
      on
          ? BoxState.ada
          : (isClosed(date) && qadaItems(settings).contains(item) ? BoxState.owed : BoxState.open));

  /// Mark or unmark a menstrual day (ADR-018 B): missing/open/owed obligatory boxes become menstrual,
  /// ada/qada are kept; unmark turns only menstrual boxes back to owed (closed day) or open.
  /// Witr is included while enabled or when its box already exists, so toggling Witr between mark and unmark
  /// loses nothing, and a switched-off Witr never gains a new box (FR-006.2).
  @override
  Future<void> setMenstrual(String date, bool on) async {
    final witr = settings.witr || await repo.get(id, 'witr', date) != null;
    await repo.setMenstrual(date, on,
        module: id, items: [...fardPrayers, if (witr) 'witr'], restore: isClosed(date) ? BoxState.owed : BoxState.open);
  }

  /// Writes starting qada as generated history ending at firstDay−1 (sets firstDay if unset, D2).
  /// Only qada-able items are kept (Witr only if enabled, never Qiyam). Redo-safe via replaceGenerated.
  Future<void> applyStartingQada(Map<String, int> owed, {DateTime? prayingStart, DateTime? now}) async {
    var first = settings.firstDay;
    if (first == null) await settings.setFirstDay(first = await prayerDay(now ?? DateTime.now()));
    final items = qadaItems(settings);
    await repo.replaceGenerated(
        id,
        generateHistory(
            owed: {for (final e in owed.entries) if (items.contains(e.key)) e.key: e.value},
            firstDay: first,
            prayingStart: prayingStart),
        items: items);
  }
}
