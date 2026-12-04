import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_tracker/core/box.dart';
import 'package:prayer_tracker/core/box_repo.dart';
import 'package:prayer_tracker/core/settings.dart';
import 'package:prayer_tracker/modules/prayer/prayer_module.dart';
import 'package:prayer_tracker/modules/prayer/prayer_rules.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../helpers/db.dart';

DayTimes times(String date, {int fajrH = 5, int fajrM = 42}) {
  final d = DateTime.parse(date);
  DateTime at(int h, int m) => DateTime(d.year, d.month, d.day, h, m);
  return DayTimes(date, at(fajrH, fajrM), at(7, 5), at(12, 10), at(14, 48), at(16, 55), at(18, 30), at(3, 10));
}

void main() {
  setUpAll(useFfi);

  group('prayerDayOf', () {
    test('before Fajr belongs to yesterday', () {
      expect(prayerDayOf(DateTime(2026, 12, 2, 0, 30), times('2026-12-02')), '2026-12-01');
    });
    test('after Fajr belongs to today', () {
      expect(prayerDayOf(DateTime(2026, 12, 2, 6, 0), times('2026-12-02')), '2026-12-02');
    });
    test('without times the boundary is midnight', () {
      expect(prayerDayOf(DateTime(2026, 12, 2, 0, 30), null), '2026-12-02');
    });
  });

  group('PrayerModule', () {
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

    test('items follow witr/qiyam toggles; qiyam never in qada', () async {
      expect(m.items(s), allPrayers);
      expect(m.qadaItems(s), {'fajr', 'dhuhr', 'asr', 'maghrib', 'isha', 'witr'});
      await s.setWitr(false);
      await s.setQiyam(false);
      expect(m.items(s), ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha']);
      expect(m.qadaItems(s), {'fajr', 'dhuhr', 'asr', 'maghrib', 'isha'});
    });

    test('closeDay turns unticked obligatory prayers into owed, leaves qiyam', () async {
      await repo.set('prayer', 'fajr', '2026-12-01', BoxState.ada);
      await m.closeDay('2026-12-01', repo, s);
      expect(await repo.owedCounts('prayer', m.qadaItems(s)),
          {'fajr': 0, 'dhuhr': 1, 'asr': 1, 'maghrib': 1, 'isha': 1, 'witr': 1});
      expect(await repo.get('prayer', 'qiyam', '2026-12-01'), isNull);
    });

    test('closeDay with witr off owes 4', () async {
      await s.setWitr(false);
      await repo.set('prayer', 'fajr', '2026-12-01', BoxState.ada);
      await m.closeDay('2026-12-01', repo, s);
      final c = await repo.owedCounts('prayer', allPrayers);
      expect(c.values.fold<int>(0, (a, b) => a + b), 4);
      expect(c['witr'], 0);
    });

    test('closeDay on a menstrual day owes nothing', () async {
      await repo.setMenstrual('2026-12-01', true);
      await m.closeDay('2026-12-01', repo, s);
      expect(await repo.get('prayer', 'asr', '2026-12-01'), BoxState.menstrual);
      final c = await repo.owedCounts('prayer', allPrayers);
      expect(c.values.every((v) => v == 0), isTrue);
    });

    test('setAda ticks and unticks; untick on a closed day makes it owed', () async {
      await m.setAda('asr', '2026-12-01', true);
      expect(await repo.get('prayer', 'asr', '2026-12-01'), BoxState.ada);
      await m.setAda('asr', '2026-12-01', false);
      expect(await repo.get('prayer', 'asr', '2026-12-01'), BoxState.open);
      await s.setLastChecked('prayer', '2026-12-01');
      await m.setAda('asr', '2026-12-01', false);
      expect(await repo.get('prayer', 'asr', '2026-12-01'), BoxState.owed);
    });

    test('qiyam untick on a closed day stays open, never owed', () async {
      await s.setLastChecked('prayer', '2026-12-01');
      await m.setAda('qiyam', '2026-12-01', false);
      expect(await repo.get('prayer', 'qiyam', '2026-12-01'), BoxState.open);
    });

    Future<int> owed() async => (await repo.owedCounts('prayer', allPrayers)).values.fold<int>(0, (a, b) => a + b);
    Future<BoxState?> st(String item, [String d = '2026-12-01']) => repo.get('prayer', item, d);
    Future<Map<String, BoxState?>> all([String d = '2026-12-01']) async => {for (final p in allPrayers) p: await st(p, d)};
    const rest = ['dhuhr', 'maghrib', 'isha', 'witr'];

    // Closed 2026-12-01 with fajr=ada, asr=qada, the other four owed.
    Future<void> closedDay() async {
      await repo.set('prayer', 'fajr', '2026-12-01', BoxState.ada);
      await repo.set('prayer', 'asr', '2026-12-01', BoxState.qada);
      await m.closeDay('2026-12-01', repo, s);
      await s.setLastChecked('prayer', '2026-12-01');
    }

    // Unchecked 2026-12-02 with fajr=ada, dhuhr=open, marked menstrual.
    Future<void> markedOpenDay() async {
      await repo.set('prayer', 'fajr', '2026-12-02', BoxState.ada);
      await repo.set('prayer', 'dhuhr', '2026-12-02', BoxState.open);
      await m.setMenstrual('2026-12-02', true);
    }

    // US-028 AC-4 / FR-007.3: closeDay on a menstrual day keeps ada and qada, is idempotent (ADR-006).
    test('AC-4 closeDay on a menstrual day keeps ada and qada', () async {
      await repo.set('prayer', 'fajr', '2026-12-01', BoxState.ada);
      await repo.set('prayer', 'asr', '2026-12-01', BoxState.qada);
      await repo.set('prayer', 'dhuhr', '2026-12-01', BoxState.owed);
      await repo.set('prayer', 'maghrib', '2026-12-01', BoxState.open);
      await repo.setMenstrual('2026-12-01', true);
      await m.closeDay('2026-12-01', repo, s);
      expect(await st('fajr'), BoxState.ada);
      expect(await st('asr'), BoxState.qada);
      for (final p in ['dhuhr', 'maghrib', 'isha', 'witr']) {
        expect(await st(p), BoxState.menstrual, reason: p);
      }
      expect(await st('qiyam'), isNull);
      expect(await owed(), 0);
      final before = await all();
      await m.closeDay('2026-12-01', repo, s);
      expect(await all(), before);
    });

    // US-028 AC-5 / FR-007.4: marking a closed day turns owed into menstrual at once; ada/qada kept.
    test('AC-5 marking a closed day turns owed into menstrual at once', () async {
      await closedDay();
      expect(await owed(), 4);
      await m.setMenstrual('2026-12-01', true);
      expect(await owed(), 0);
      for (final p in rest) {
        expect(await st(p), BoxState.menstrual, reason: p);
      }
      expect(await st('fajr'), BoxState.ada);
      expect(await st('asr'), BoxState.qada);
      expect(await repo.isMenstrual('2026-12-01'), isTrue);
      final before = await all();
      await m.setMenstrual('2026-12-01', true);
      expect(await all(), before);
    });

    // US-028 AC-5: marking an unchecked day fills missing/open as menstrual; a later closeDay changes nothing.
    test('AC-5 marking an unchecked day', () async {
      await markedOpenDay();
      expect(await st('fajr', '2026-12-02'), BoxState.ada);
      for (final p in ['dhuhr', 'asr', 'maghrib', 'isha', 'witr']) {
        expect(await st(p, '2026-12-02'), BoxState.menstrual, reason: p);
      }
      expect(await st('qiyam', '2026-12-02'), isNull);
      final before = await all('2026-12-02');
      await m.closeDay('2026-12-02', repo, s);
      expect(await all('2026-12-02'), before);
      expect(await owed(), 0);
    });

    // US-028 AC-6 / FR-007.5: unmark on a closed day restores only menstrual boxes, as owed.
    test('AC-6 unmark on a closed day restores only menstrual boxes as owed', () async {
      await closedDay();
      await m.setMenstrual('2026-12-01', true);
      await m.setMenstrual('2026-12-01', false);
      for (final p in rest) {
        expect(await st(p), BoxState.owed, reason: p);
      }
      expect(await st('fajr'), BoxState.ada);
      expect(await st('asr'), BoxState.qada);
      expect(await owed(), 4);
      expect(await repo.isMenstrual('2026-12-01'), isFalse);
    });

    // US-028 AC-6: unmark on an unchecked day restores open, never owed.
    test('AC-6 unmark on an unchecked day restores open', () async {
      await markedOpenDay();
      await m.setMenstrual('2026-12-02', false);
      for (final p in ['dhuhr', 'asr', 'maghrib', 'isha', 'witr']) {
        expect(await st(p, '2026-12-02'), BoxState.open, reason: p);
      }
      expect(await st('fajr', '2026-12-02'), BoxState.ada);
      expect(await owed(), 0);
      expect(await repo.isMenstrual('2026-12-02'), isFalse);
    });

    // ADR-018 B scope: with witr off, a witr box is outside qadaItems and is left untouched.
    test('setMenstrual with witr off still clears an owed witr', () async {
      await s.setWitr(false);
      await repo.set('prayer', 'witr', '2026-12-01', BoxState.owed);
      await s.setLastChecked('prayer', '2026-12-01');
      await m.setMenstrual('2026-12-01', true);
      expect(await st('witr'), BoxState.menstrual);
      for (final p in fardPrayers) {
        expect(await st(p), BoxState.menstrual, reason: p);
      }
    });

    test('unmark after switching witr off restores witr as owed', () async {
      await s.setLastChecked('prayer', '2026-12-01');
      await m.setMenstrual('2026-12-01', true);
      await s.setWitr(false);
      await m.setMenstrual('2026-12-01', false);
      expect(await st('witr'), BoxState.owed);
    });

    // FR-006.2: no new Witr box while Witr is off, through mark/unmark either (Verify G-1).
    test('mark/unmark with witr off and no witr box creates none', () async {
      await s.setWitr(false);
      await s.setLastChecked('prayer', '2026-12-01');
      await m.setMenstrual('2026-12-01', true);
      expect(await st('witr'), isNull);
      await m.setMenstrual('2026-12-01', false);
      expect(await st('witr'), isNull);
      await s.setWitr(true);
      expect(await repo.owedCounts('prayer', ['witr']), isNot(containsPair('witr', isPositive)));
    });

    test('prayerDay uses times of the calendar date', () async {
      final mt = PrayerModule(repo, s, (d) async => times(d));
      expect(await mt.prayerDay(DateTime(2026, 12, 2, 0, 30)), '2026-12-01');
    });
  });
}
