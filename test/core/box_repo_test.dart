import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_tracker/core/box.dart';
import 'package:prayer_tracker/core/box_repo.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/db.dart';

void main() {
  setUpAll(useFfi);
  late Database db;
  late BoxRepo repo;
  setUp(() async {
    db = await memDb();
    repo = BoxRepo(db);
  });
  tearDown(() => db.close());

  Future<void> owe(String item, List<String> dates) async {
    for (final d in dates) {
      await repo.set('prayer', item, d, BoxState.owed);
    }
  }

  test('fillLatestOwed fills newest owed box, undo restores it', () async {
    await owe('fajr', ['2026-11-28', '2026-11-29', '2026-11-30']);
    expect(await repo.fillLatestOwed('prayer', 'fajr'), isTrue);
    expect(await repo.get('prayer', 'fajr', '2026-11-30'), BoxState.qada);
    expect((await repo.owedCounts('prayer', ['fajr']))['fajr'], 2);
    expect(await repo.undoLastFill('prayer', 'fajr'), isTrue);
    expect((await repo.owedCounts('prayer', ['fajr']))['fajr'], 3);
    expect(await repo.get('prayer', 'fajr', '2026-11-30'), BoxState.owed);
  });

  test('fillLatestOwed with nothing owed returns false and changes nothing', () async {
    await repo.set('prayer', 'fajr', '2026-11-30', BoxState.ada);
    expect(await repo.fillLatestOwed('prayer', 'fajr'), isFalse);
    expect(await repo.get('prayer', 'fajr', '2026-11-30'), BoxState.ada);
    expect(await repo.undoLastFill('prayer', 'fajr'), isFalse);
  });

  test('owedCounts only counts given items; hidden witr boxes are kept', () async {
    await owe('fajr', ['2026-11-30']);
    await owe('witr', ['2026-11-29', '2026-11-30']);
    expect(await repo.owedCounts('prayer', ['fajr']), {'fajr': 1});
    expect(await repo.owedCounts('prayer', ['fajr', 'witr']), {'fajr': 1, 'witr': 2});
  });

  test('owedCounts reports 0 for items with no boxes', () async {
    expect(await repo.owedCounts('prayer', ['isha']), {'isha': 0});
  });

  test('replaceGenerated keeps boxes recorded in the app', () async {
    await repo.set('prayer', 'fajr', '2026-11-30', BoxState.ada);
    await repo.replaceGenerated('prayer', [
      const Box('prayer', 'fajr', '2026-11-29', BoxState.owed, generated: true),
      const Box('prayer', 'fajr', '2026-11-30', BoxState.owed, generated: true),
    ]);
    expect(await repo.get('prayer', 'fajr', '2026-11-30'), BoxState.ada);
    expect(await repo.get('prayer', 'fajr', '2026-11-29'), BoxState.owed);
    await repo.replaceGenerated('prayer', []);
    expect(await repo.get('prayer', 'fajr', '2026-11-29'), isNull);
    expect(await repo.get('prayer', 'fajr', '2026-11-30'), BoxState.ada);
  });

  test('range returns boxes of a module between dates inclusive', () async {
    await owe('fajr', ['2026-11-27', '2026-11-28', '2026-11-30']);
    final r = await repo.range('prayer', '2026-11-28', '2026-11-30');
    expect(r.map((b) => b.date), ['2026-11-28', '2026-11-30']);
  });

  test('menstrual days set and cleared', () async {
    await repo.setMenstrual('2026-11-30', true);
    expect(await repo.isMenstrual('2026-11-30'), isTrue);
    expect(await repo.menstrualDates('2026-11-01', '2026-11-30'), {'2026-11-30'});
    await repo.setMenstrual('2026-11-30', false);
    expect(await repo.isMenstrual('2026-11-30'), isFalse);
  });

  test('replaceAll swaps all history and menstrual days', () async {
    await owe('fajr', ['2026-11-30']);
    await repo.setMenstrual('2026-11-29', true);
    await repo.fillLatestOwed('prayer', 'fajr');
    await repo.replaceAll([const Box('prayer', 'isha', '2026-10-01', BoxState.ada)], {'2026-10-02'});
    expect(await repo.get('prayer', 'fajr', '2026-11-30'), isNull);
    expect(await repo.get('prayer', 'isha', '2026-10-01'), BoxState.ada);
    expect(await repo.menstrualDates('2026-01-01', '2026-12-31'), {'2026-10-02'});
    expect(await repo.undoLastFill('prayer', 'fajr'), isFalse);
  });
}
