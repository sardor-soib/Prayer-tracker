import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_tracker/core/box.dart';
import 'package:prayer_tracker/core/box_repo.dart';
import 'package:prayer_tracker/core/day_check.dart';
import 'package:prayer_tracker/core/settings.dart';
import 'package:prayer_tracker/modules/prayer/prayer_module.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/db.dart';

/// Fault injection: throws before or after closing the given day.
class _Flaky extends PrayerModule {
  String? failBefore, failAfter;
  _Flaky(super.repo, super.settings, super.timesFor);

  @override
  Future<void> closeDay(String d, BoxRepo r, Settings s) async {
    if (d == failBefore) throw StateError('x');
    await super.closeDay(d, r, s);
    if (d == failAfter) throw StateError('x');
  }
}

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

  // Audit 5: settings listeners rebuild the whole app, so a long gap saves the marker once.
  test('a 30-day gap notifies settings listeners once', () async {
    await s.setFirstDay('2026-10-01');
    await s.setLastChecked('prayer', '2026-10-31');
    var n = 0;
    s.addListener(() => n++);
    await runDayCheck(DateTime(2026, 12, 1, 10), [m], repo, s);
    expect(s.lastChecked('prayer'), '2026-11-30');
    expect(n, 1);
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

  // FR-002.1, NFR-002 AC-3: a close that fails keeps the marker before it; a rerun closes each day once.
  test('V6 failure before a close resumes at that day, none skipped or doubled', () async {
    final f = _Flaky(repo, s, (_) async => null)..failBefore = '2026-11-29';
    await s.setLastChecked('prayer', '2026-11-27');
    await expectLater(runDayCheck(DateTime(2026, 12, 1, 10), [f], repo, s), throwsStateError);
    expect(s.lastChecked('prayer'), '2026-11-28');
    expect(await totalOwed(), 6);
    f.failBefore = null;
    await runDayCheck(DateTime(2026, 12, 1, 10), [f], repo, s);
    expect(s.lastChecked('prayer'), '2026-11-30');
    expect(await totalOwed(), 18);
    for (final d in ['2026-11-28', '2026-11-29', '2026-11-30']) {
      final owed = (await repo.range('prayer', d, d)).where((b) => b.state == BoxState.owed);
      expect(owed, hasLength(6), reason: d);
    }
  });

  // US-005 AC-4, NFR-002 AC-3: a crash after a close but before the marker re-closes idempotently.
  test('V7 crash after close, before the marker: re-close owes nothing twice', () async {
    final f = _Flaky(repo, s, (_) async => null)..failAfter = '2026-11-29';
    await s.setLastChecked('prayer', '2026-11-27');
    await f.setAda('fajr', '2026-11-29', true);
    await expectLater(runDayCheck(DateTime(2026, 12, 1, 10), [f], repo, s), throwsStateError);
    expect(s.lastChecked('prayer'), '2026-11-28');
    expect((await repo.range('prayer', '2026-11-29', '2026-11-29')).where((b) => b.state == BoxState.owed),
        hasLength(5));
    f.failAfter = null;
    await runDayCheck(DateTime(2026, 12, 1, 10), [f], repo, s);
    expect(await totalOwed(), 17);
    expect(await repo.get('prayer', 'fajr', '2026-11-29'), BoxState.ada);
    expect(s.lastChecked('prayer'), '2026-11-30');
  });
}
