import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_tracker/core/box.dart';
import 'package:prayer_tracker/core/box_repo.dart';
import 'package:prayer_tracker/core/day_check.dart';
import 'package:prayer_tracker/core/settings.dart';
import 'package:prayer_tracker/modules/prayer/prayer_module.dart';
import 'package:prayer_tracker/modules/prayer/starting_qada.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../helpers/db.dart';

Box g(String item, String date, BoxState s) => Box('prayer', item, date, s, generated: true);

List<String> datesOf(List<Box> bs, String item, BoxState s) => [
  for (final b in bs)
    if (b.item == item && b.state == s) b.date,
]..sort();

void main() {
  setUpAll(useFfi);

  group('parse and owedBy*', () {
    // FR-008.1 AC-1, US-010 AC-2: by years = years * 365 per item.
    test('T1 owedByYears multiplies by 365 for every item', () {
      expect(owedByYears(2, ['fajr']), {'fajr': 730});
      expect(owedByYears(5, fardPrayers), {for (final p in fardPrayers) p: 1825});
      expect(owedByYears(0, ['fajr']), {'fajr': 0});
      expect(owedByYears(3, []), isEmpty);
    });

    // FR-008.1 AC-2: by days = the same count for every item.
    test('T2 owedByDays gives the same count for every item', () {
      expect(owedByDays(7, ['fajr', 'isha']), {'fajr': 7, 'isha': 7});
      expect(owedByDays(0, ['fajr']), {'fajr': 0});
    });

    // FR-008.7 AC-1, US-010 AC-6: negatives are rejected, never generated (security: untrusted input).
    test('T3 negative values throw ArgumentError', () {
      expect(() => owedByYears(-5, ['fajr']), throwsArgumentError);
      expect(() => owedByDays(-1, ['fajr']), throwsArgumentError);
      expect(
        () =>
            owedByAge(birth: DateTime(2000, 1, 1), bulughAge: -1, prayingStart: DateTime(2015, 1, 11), items: ['fajr']),
        throwsArgumentError,
      );
      expect(() => generateHistory(owed: {'fajr': -5}, firstDay: '2026-12-01'), throwsArgumentError);
      expect(() => generateHistory(owed: {'fajr': 3, 'asr': -1}, firstDay: '2026-12-01'), throwsArgumentError);
    });

    // FR-008.7 AC-1, FR-008.1 AC-3, US-010 AC-5: only plain digits are accepted, no defaults (security).
    test('T4 parseCount accepts only 1-9 plain digits after trim', () {
      for (final bad in ['', '  ', 'abc', '-5', '2.5', '0x1F', '+3', '1234567890', '1 2', '1e3', '٣']) {
        expect(parseCount(bad), isNull, reason: bad);
      }
      expect(parseCount(' 12 '), 12);
      expect(parseCount('0'), 0);
      expect(parseCount('999999999'), 999999999);
    });

    // US-010 AC-1: by age = days from (birth + bulugh years) to praying start.
    test('T5 owedByAge counts days from adulthood to praying start', () {
      expect(
        owedByAge(
          birth: DateTime(2000, 1, 1),
          bulughAge: 15,
          prayingStart: DateTime(2015, 1, 11),
          items: ['fajr', 'dhuhr'],
        ),
        {'fajr': 10, 'dhuhr': 10},
      );
    });

    // FR-008.7 AC-2, US-010 AC-6: praying start on or before adulthood owes 0, never negative.
    test('T6 owedByAge is 0 when praying started at or before adulthood', () {
      Map<String, int> at(DateTime start) =>
          owedByAge(birth: DateTime(2000, 1, 1), bulughAge: 15, prayingStart: start, items: ['fajr']);
      expect(at(DateTime(2014, 12, 31)), {'fajr': 0});
      expect(at(DateTime(2015, 1, 1)), {'fajr': 0});
      expect(at(DateTime(2015, 1, 2)), {'fajr': 1});
    });
  });

  group('generateHistory', () {
    // FR-008.2 AC-1/AC-2, US-010 AC-4: owed are the newest days ending at firstDay-1; others' span is qada.
    test('T7 owed boxes end at firstDay - 1, shorter items get older qada', () {
      final bs = generateHistory(owed: {'fajr': 3, 'dhuhr': 1}, firstDay: '2026-12-01');
      expect(
        bs,
        unorderedEquals([
          g('fajr', '2026-11-28', BoxState.owed),
          g('fajr', '2026-11-29', BoxState.owed),
          g('fajr', '2026-11-30', BoxState.owed),
          g('dhuhr', '2026-11-28', BoxState.qada),
          g('dhuhr', '2026-11-29', BoxState.qada),
          g('dhuhr', '2026-11-30', BoxState.owed),
        ]),
      );
      expect(bs.map((b) => b.date).reduce((a, b) => a.compareTo(b) > 0 ? a : b), '2026-11-30');
      expect(bs.every((b) => b.generated && b.module == 'prayer'), isTrue);
      expect(bs.any((b) => b.state == BoxState.menstrual || b.state == BoxState.open), isFalse);
    });

    // FR-008.4 AC-1, US-010 AC-3: custom per-prayer counts.
    test('T8 custom counts per prayer', () {
      final bs = generateHistory(owed: {'fajr': 10, 'asr': 4}, firstDay: '2026-12-01');
      expect(datesOf(bs, 'asr', BoxState.owed), ['2026-11-27', '2026-11-28', '2026-11-29', '2026-11-30']);
      expect(datesOf(bs, 'asr', BoxState.qada), [
        '2026-11-21',
        '2026-11-22',
        '2026-11-23',
        '2026-11-24',
        '2026-11-25',
        '2026-11-26',
      ]);
      expect(datesOf(bs, 'fajr', BoxState.owed).length, 10);
      expect(datesOf(bs, 'fajr', BoxState.qada), isEmpty);
      expect(bs.length, 20);
    });

    // FR-008.3 AC-1, US-010 AC-1: by age writes ada from praying start to firstDay-1, owed before it.
    test('T9 praying start writes an ada region before firstDay', () {
      final bs = generateHistory(owed: {'fajr': 2}, firstDay: '2026-12-01', prayingStart: DateTime(2026, 11, 29));
      expect(
        bs,
        unorderedEquals([
          g('fajr', '2026-11-27', BoxState.owed),
          g('fajr', '2026-11-28', BoxState.owed),
          g('fajr', '2026-11-29', BoxState.ada),
          g('fajr', '2026-11-30', BoxState.ada),
        ]),
      );
      final zero = generateHistory(owed: {'fajr': 0}, firstDay: '2026-12-01', prayingStart: DateTime(2026, 11, 29));
      expect(zero, unorderedEquals([g('fajr', '2026-11-29', BoxState.ada), g('fajr', '2026-11-30', BoxState.ada)]));
    });

    // Edge (ADR-003): a leap year span gives distinct consecutive dates including Feb 29.
    test('T10 366 days across Feb 29 gives distinct dates', () {
      final bs = generateHistory(owed: owedByDays(366, ['fajr']), firstDay: '2025-03-01');
      final ds = bs.map((b) => b.date).toList()..sort();
      expect(ds.toSet().length, 366);
      expect(ds.first, '2024-02-29');
      expect(ds.last, '2025-02-28');
      expect(ds, contains('2024-11-03')); // a DST change date in many zones
      expect(bs.every((b) => b.state == BoxState.owed), isTrue);
    });

    // D3, D4, US-011 AC-4: size cap, start after firstDay rejected, skip writes nothing.
    test('T11 cap, praying start after firstDay, and all zeros', () {
      expect(() => generateHistory(owed: {'fajr': 36501}, firstDay: '2026-12-01'), throwsArgumentError);
      expect(generateHistory(owed: {'fajr': kMaxStartingDays}, firstDay: '2026-12-01').length, 36500);
      // owed span + ada region together count against the cap
      expect(
        () => generateHistory(
          owed: {'fajr': 1},
          firstDay: '2026-12-01',
          prayingStart: DateTime(2026, 12, 1).subtract(const Duration(days: 36550)),
        ),
        throwsArgumentError,
      );
      expect(
        () => generateHistory(owed: {'fajr': 1}, firstDay: '2026-12-01', prayingStart: DateTime(2026, 12, 2)),
        throwsArgumentError,
      );
      // equal to firstDay is valid: no ada region
      expect(generateHistory(owed: {'fajr': 1}, firstDay: '2026-12-01', prayingStart: DateTime(2026, 12, 1)), [
        g('fajr', '2026-11-30', BoxState.owed),
      ]);
      expect(generateHistory(owed: {'fajr': 0, 'asr': 0}, firstDay: '2026-12-01'), isEmpty);
      expect(generateHistory(owed: {}, firstDay: '2026-12-01'), isEmpty);
    });
  });

  group('PrayerModule.applyStartingQada', () {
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

    Future<int> owedOf(String item) async => (await repo.owedCounts('prayer', [item]))[item]!;
    Future<BoxState?> st(String item, String d) => repo.get('prayer', item, d);
    Future<void> first() => s.setFirstDay('2026-12-01');

    // NFR-001, US-010 AC-4: 20 years for 6 items (43,800 rows) applied in one go.
    test('T12 twenty years for every qada item', () async {
      await first();
      final sw = Stopwatch()..start();
      await m.applyStartingQada(owedByYears(20, [...fardPrayers, 'witr']));
      sw.stop();
      expect(await repo.owedCounts('prayer', [...fardPrayers, 'witr']), {
        for (final p in [...fardPrayers, 'witr']) p: 7300,
      });
      expect((await db.rawQuery('SELECT COUNT(*) c FROM box')).first['c'], 43800);
      expect(sw.elapsed, lessThan(const Duration(seconds: 30)));
    });

    // US-011 AC-2/AC-3, FR-008.6: redo replaces generated boxes, recorded boxes always win.
    test('T13 redo keeps recorded boxes and removes old generated ones', () async {
      await first();
      await repo.set('prayer', 'fajr', '2026-11-30', BoxState.ada);
      await m.applyStartingQada({'fajr': 3});
      expect(await st('fajr', '2026-11-30'), BoxState.ada);
      expect(await owedOf('fajr'), 2);
      await m.applyStartingQada({'fajr': 1});
      expect(await st('fajr', '2026-11-30'), BoxState.ada);
      expect(await st('fajr', '2026-11-29'), isNull);
      expect(await st('fajr', '2026-11-28'), isNull);
      expect(await owedOf('fajr'), 0);
    });

    // Spec §2 Witr toggle: only qadaItems are written; never tahajjud; unknown keys dropped (security).
    test('T14 only qada-able items are written', () async {
      await first();
      await s.setWitr(false);
      await m.applyStartingQada({'fajr': 2, 'witr': 2, 'tahajjud': 2, "x'); DROP TABLE box;--": 2});
      final bs = await repo.range('prayer', '0000-01-01', '9999-12-31');
      expect(bs.map((b) => b.item).toSet(), {'fajr'});
      expect(bs.length, 2);
      await s.setWitr(true);
      await m.applyStartingQada({'fajr': 2, 'witr': 2, 'tahajjud': 2});
      expect(await owedOf('witr'), 2);
      expect(await owedOf('fajr'), 2);
      expect((await repo.range('prayer', '0000-01-01', '9999-12-31')).where((b) => b.item == 'tahajjud'), isEmpty);
    });

    // D2 (FR-008.9): missing firstDay is set to the current prayer day; a later day check agrees.
    test('T15 apply before the first day check sets firstDay', () async {
      expect(s.firstDay, isNull);
      await m.applyStartingQada({'fajr': 3}, now: DateTime(2026, 12, 1, 10));
      expect(s.firstDay, '2026-12-01');
      final bs = await repo.range('prayer', '0000-01-01', '9999-12-31');
      expect(bs.map((b) => b.date).reduce((a, b) => a.compareTo(b) > 0 ? a : b), '2026-11-30');
      final before = await repo.owedCounts('prayer', m.qadaItems(s));
      await runDayCheck(DateTime(2026, 12, 1, 11), [m], repo, s);
      expect(s.firstDay, '2026-12-01');
      expect(await repo.owedCounts('prayer', m.qadaItems(s)), before);
      expect(before['fajr'], 3);
    });

    // D1 / ADR-019 (FR-008.8): redo keeps made-up count on the newest owed boxes; undo still works.
    test('T16 redo keeps made-up progress and undo targets it', () async {
      await first();
      await m.applyStartingQada({'fajr': 5});
      expect(await owedOf('fajr'), 5);
      await repo.fillLatestOwed('prayer', 'fajr');
      await repo.fillLatestOwed('prayer', 'fajr');
      expect(await st('fajr', '2026-11-30'), BoxState.qada);
      expect(await st('fajr', '2026-11-29'), BoxState.qada);
      expect(await owedOf('fajr'), 3);
      await m.applyStartingQada({'fajr': 8});
      expect(await st('fajr', '2026-11-30'), BoxState.qada);
      expect(await st('fajr', '2026-11-29'), BoxState.qada);
      for (var d = 23; d <= 28; d++) {
        expect(await st('fajr', '2026-11-$d'), BoxState.owed, reason: '11-$d');
      }
      expect(await owedOf('fajr'), 6);
      expect(await repo.undoLastFill('prayer', 'fajr'), isTrue);
      expect(await st('fajr', '2026-11-29'), BoxState.owed);
      expect(await st('fajr', '2026-11-30'), BoxState.qada);
      expect(await owedOf('fajr'), 7);
    });

    // D1 / ADR-019: made-up count beyond the new owed count is dropped (qada is never stored, ADR-002).
    test('T17 redo with fewer owed than made drops the excess', () async {
      await first();
      await m.applyStartingQada({'fajr': 5});
      await repo.fillLatestOwed('prayer', 'fajr');
      await repo.fillLatestOwed('prayer', 'fajr');
      await m.applyStartingQada({'fajr': 1});
      expect(await owedOf('fajr'), 0);
      expect(await st('fajr', '2026-11-30'), BoxState.qada);
      expect(await st('fajr', '2026-11-29'), isNull);
      expect((await repo.range('prayer', '0000-01-01', '9999-12-31')).length, 1);
    });

    // D1 / ADR-019: generated "older qada" from Custom has no log, so it is not carried over as made-up.
    test('T18 generated custom qada is not counted as made up', () async {
      await first();
      await m.applyStartingQada({'fajr': 3, 'asr': 1});
      await m.applyStartingQada({'fajr': 3, 'asr': 1});
      expect(await owedOf('asr'), 1);
      expect(await st('asr', '2026-11-30'), BoxState.owed);
      expect(await st('asr', '2026-11-29'), BoxState.qada);
      expect(await st('asr', '2026-11-28'), BoxState.qada);
      expect(await owedOf('fajr'), 3);
    });

    // D1 / ADR-019 + ADR-018: redo keeps menstrual days as menstrual, not owed.
    test('T19 redo keeps menstrual flags on regenerated days', () async {
      await first();
      await m.applyStartingQada({'fajr': 3});
      await m.setMenstrual('2026-11-29', true);
      expect(await owedOf('fajr'), 2);
      await m.applyStartingQada({'fajr': 3});
      expect(await st('fajr', '2026-11-29'), BoxState.menstrual);
      expect(await st('fajr', '2026-11-28'), BoxState.owed);
      expect(await st('fajr', '2026-11-30'), BoxState.owed);
      expect(await owedOf('fajr'), 2);
    });

    // W-1 / ADR-019 + spec §2: a redo with Witr off leaves Witr's generated boxes and made-up progress alone.
    test('T20 redo with witr off keeps witr history', () async {
      await first();
      await m.applyStartingQada({'fajr': 2, 'witr': 2});
      await repo.fillLatestOwed('prayer', 'witr');
      await s.setWitr(false);
      await m.applyStartingQada({'fajr': 3});
      await s.setWitr(true);
      expect(await owedOf('witr'), 1);
      expect(await st('witr', '2026-11-30'), BoxState.qada);
      expect(await owedOf('fajr'), 3);
    });
  });
}
