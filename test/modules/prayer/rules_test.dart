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

    test('items follow witr/tahajjud toggles; tahajjud never in qada', () async {
      expect(m.items(s), allPrayers);
      expect(m.qadaItems(s), {'fajr', 'dhuhr', 'asr', 'maghrib', 'isha', 'witr'});
      await s.setWitr(false);
      await s.setTahajjud(false);
      expect(m.items(s), ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha']);
      expect(m.qadaItems(s), {'fajr', 'dhuhr', 'asr', 'maghrib', 'isha'});
    });

    test('closeDay turns unticked obligatory prayers into owed, leaves tahajjud', () async {
      await repo.set('prayer', 'fajr', '2026-12-01', BoxState.ada);
      await m.closeDay('2026-12-01', repo, s);
      expect(await repo.owedCounts('prayer', m.qadaItems(s)),
          {'fajr': 0, 'dhuhr': 1, 'asr': 1, 'maghrib': 1, 'isha': 1, 'witr': 1});
      expect(await repo.get('prayer', 'tahajjud', '2026-12-01'), isNull);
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

    test('tahajjud untick on a closed day stays open, never owed', () async {
      await s.setLastChecked('prayer', '2026-12-01');
      await m.setAda('tahajjud', '2026-12-01', false);
      expect(await repo.get('prayer', 'tahajjud', '2026-12-01'), BoxState.open);
    });

    test('prayerDay uses times of the calendar date', () async {
      final mt = PrayerModule(repo, s, (d) async => times(d));
      expect(await mt.prayerDay(DateTime(2026, 12, 2, 0, 30)), '2026-12-01');
    });
  });
}
