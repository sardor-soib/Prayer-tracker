import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_tracker/core/box.dart';
import 'package:prayer_tracker/core/box_repo.dart';
import 'package:prayer_tracker/core/day_check.dart';
import 'package:prayer_tracker/core/settings.dart';
import 'package:prayer_tracker/modules/prayer/prayer_module.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/db.dart';

void main() {
  setUpAll(useFfi);
  late Database db;
  late BoxRepo repo;
  late Settings s;
  late PrayerModule m;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    s = Settings(await SharedPreferences.getInstance());
    db = await memDb();
    repo = BoxRepo(db);
    m = PrayerModule(repo, s, (_) async => null);
  });
  tearDown(() => db.close());

  Future<int> totalOwed() async =>
      (await repo.owedCounts('prayer', allPrayers)).values.fold<int>(0, (a, b) => a + b);

  test('closes every missed day once, second run adds nothing', () async {
    await s.setLastChecked('prayer', '2026-11-25');
    await runDayCheck(DateTime(2026, 12, 1, 10), [m], repo, s);
    expect(await totalOwed(), 5 * 6);
    expect(s.lastChecked('prayer'), '2026-11-30');
    expect(await repo.get('prayer', 'fajr', '2026-11-25'), isNull);
    expect(await repo.get('prayer', 'fajr', '2026-12-01'), isNull);
    await runDayCheck(DateTime(2026, 12, 1, 22), [m], repo, s);
    expect(await totalOwed(), 30);
  });

  test('first run sets firstDay and closes nothing', () async {
    await runDayCheck(DateTime(2026, 12, 1, 10), [m], repo, s);
    expect(s.firstDay, '2026-12-01');
    expect(await totalOwed(), 0);
    await runDayCheck(DateTime(2026, 12, 2, 10), [m], repo, s);
    expect(await totalOwed(), 6);
  });

  // US-028 AC-5 / FR-007.3 / NFR-002 AC-3: a day marked before rollover keeps ada, owes nothing, closes once.
  test('marked-then-rolled-over day keeps ada and owes nothing', () async {
    await s.setLastChecked('prayer', '2026-11-30');
    await m.setAda('fajr', '2026-12-01', true);
    await m.setMenstrual('2026-12-01', true);
    await runDayCheck(DateTime(2026, 12, 2, 12), [m], repo, s);
    expect(await repo.get('prayer', 'fajr', '2026-12-01'), BoxState.ada);
    for (final p in ['dhuhr', 'asr', 'maghrib', 'isha', 'witr']) {
      expect(await repo.get('prayer', p, '2026-12-01'), BoxState.menstrual, reason: p);
    }
    expect(await totalOwed(), 0);
    final before = await repo.range('prayer', '2026-12-01', '2026-12-01');
    await runDayCheck(DateTime(2026, 12, 2, 12), [m], repo, s);
    final after = await repo.range('prayer', '2026-12-01', '2026-12-01');
    expect(after.toSet(), before.toSet());
    expect(await totalOwed(), 0);
  });

  test('a module that joins later starts at today, not at the app first day', () async {
    await s.setFirstDay('2026-11-01');
    await runDayCheck(DateTime(2026, 12, 1, 10), [m], repo, s);
    expect(await totalOwed(), 0);
    expect(s.lastChecked('prayer'), '2026-11-30');
    await runDayCheck(DateTime(2026, 12, 2, 10), [m], repo, s);
    expect(await totalOwed(), 6);
  });
}
