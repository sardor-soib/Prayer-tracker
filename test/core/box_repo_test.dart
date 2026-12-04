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

  /// Every row of box, qada_log and day, ordered.
  Future<List<List<Map<String, Object?>>>> snapshot() async => [
    await db.query('box', orderBy: 'module, item, date'),
    await db.query('qada_log', orderBy: 'id'),
    await db.query('day', orderBy: 'date'),
  ];

  /// Fault injection: the next [event] statement aborts with a DatabaseException.
  Future<void> failOn(String event) => db.execute(
    "CREATE TRIGGER fail $event BEGIN SELECT RAISE(ABORT, 'x'); END",
  );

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

  test(
    'fillLatestOwed with nothing owed returns false and changes nothing',
    () async {
      await repo.set('prayer', 'fajr', '2026-11-30', BoxState.ada);
      expect(await repo.fillLatestOwed('prayer', 'fajr'), isFalse);
      expect(await repo.get('prayer', 'fajr', '2026-11-30'), BoxState.ada);
      expect(await repo.undoLastFill('prayer', 'fajr'), isFalse);
    },
  );

  test(
    'owedCounts only counts given items; hidden witr boxes are kept',
    () async {
      await owe('fajr', ['2026-11-30']);
      await owe('witr', ['2026-11-29', '2026-11-30']);
      expect(await repo.owedCounts('prayer', ['fajr']), {'fajr': 1});
      expect(await repo.owedCounts('prayer', ['fajr', 'witr']), {
        'fajr': 1,
        'witr': 2,
      });
    },
  );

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
    expect(await repo.menstrualDates('2026-11-01', '2026-11-30'), {
      '2026-11-30',
    });
    await repo.setMenstrual('2026-11-30', false);
    expect(await repo.isMenstrual('2026-11-30'), isFalse);
  });

  test('replaceAll swaps all history and menstrual days', () async {
    await owe('fajr', ['2026-11-30']);
    await repo.setMenstrual('2026-11-29', true);
    await repo.fillLatestOwed('prayer', 'fajr');
    await repo.replaceAll(
      [const Box('prayer', 'isha', '2026-10-01', BoxState.ada)],
      {'2026-10-02'},
    );
    expect(await repo.get('prayer', 'fajr', '2026-11-30'), isNull);
    expect(await repo.get('prayer', 'isha', '2026-10-01'), BoxState.ada);
    expect(await repo.menstrualDates('2026-01-01', '2026-12-31'), {
      '2026-10-02',
    });
    expect(await repo.undoLastFill('prayer', 'fajr'), isFalse);
  });

  // FR-017.2 AC-1, US-024 AC-2, NFR-002 AC-5 (failure injection): a failing replaceAll rolls back fully.
  test(
    'R1 replaceAll with a duplicate key throws and changes nothing',
    () async {
      await owe('fajr', ['2026-11-28', '2026-11-30']);
      await repo.set('prayer', 'dhuhr', '2026-11-30', BoxState.ada);
      await repo.fillLatestOwed('prayer', 'fajr');
      await repo.setMenstrual('2026-11-29', true);
      final before = await snapshot();
      expect(before.map((t) => t.length), [3, 1, 1]);
      const dup = Box('prayer', 'isha', '2026-10-01', BoxState.ada);
      await expectLater(
        repo.replaceAll(
          [dup, const Box('prayer', 'isha', '2026-10-01', BoxState.owed)],
          {'2026-10-02'},
        ),
        throwsA(isA<DatabaseException>()),
      );
      expect(await snapshot(), before);
      expect(
        await repo.undoLastFill('prayer', 'fajr'),
        isTrue,
      ); // log still usable
    },
  );

  Future<void> fillDay(String box, String at) =>
      db.update('qada_log', {'at': at}, where: 'box_date=?', whereArgs: [box]);

  // FR-013.1 AC-1, PLAN-005 D3: +n at the box date for owed/qada, -n at the fill day (latest qada_log.at).
  test('T8 owedDeltas per item and date', () async {
    await owe('fajr', ['2026-11-28']);
    expect(await repo.fillLatestOwed('prayer', 'fajr'), isTrue);
    await fillDay('2026-11-28', '2026-12-02T10:00:00');
    await owe('fajr', ['2026-11-29']);
    await repo.set('prayer', 'fajr', '2026-11-27', BoxState.qada); // no log
    await repo.set('prayer', 'fajr', '2026-11-26', BoxState.ada);
    await owe('witr', ['2026-11-29']);
    await repo.set('fast', 'fajr', '2026-11-29', BoxState.owed);
    expect(await repo.owedDeltas('prayer'), {
      'fajr': {'2026-11-28': 1, '2026-11-29': 1, '2026-12-02': -1},
      'witr': {'2026-11-29': 1},
    });
    expect(await repo.owedDeltas('fast'), {
      'fajr': {'2026-11-29': 1},
    });
  });

  test(
    'T8 boundary: empty DB, net-zero items, fill logged before the box date',
    () async {
      expect(await repo.owedDeltas('prayer'), isEmpty);
      // A qada box without a log nets to zero (no entry for the item).
      await repo.set('prayer', 'asr', '2026-11-27', BoxState.qada);
      expect((await repo.owedDeltas('prayer'))['asr'] ?? {}, isEmpty);
      // A fill day earlier than the box date is clamped to the box date -> nets to zero.
      await owe('maghrib', ['2026-11-25']);
      await repo.fillLatestOwed('prayer', 'maghrib');
      await fillDay('2026-11-25', '2026-11-20T08:00:00');
      expect((await repo.owedDeltas('prayer'))['maghrib'] ?? {}, isEmpty);
    },
  );

  test('T8 the latest of several qada_log rows decides the fill day', () async {
    await owe('isha', ['2026-11-20']);
    await repo.fillLatestOwed('prayer', 'isha');
    await fillDay('2026-11-20', '2026-11-22T09:00:00');
    await db.insert('qada_log', {
      'module': 'prayer',
      'item': 'isha',
      'box_date': '2026-11-20',
      'at': '2026-11-24T09:00:00',
    });
    expect((await repo.owedDeltas('prayer'))['isha'], {
      '2026-11-20': 1,
      '2026-11-24': -1,
    });
  });

  // Security (plan: static SQL, module bound as a parameter): a crafted module id matches nothing.
  test('T8 failure: injected module string returns nothing', () async {
    await owe('fajr', ['2026-11-29']);
    expect(await repo.owedDeltas("prayer' OR '1'='1"), isEmpty);
    expect(await repo.owedDeltas(''), isEmpty);
  });

  // NFR-001 smoke: 20 years x 6 items owed, 1k fills; result bounded by (item, date), sums stay exact.
  test('T21 owedDeltas over 20 years of history', () async {
    const items = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha', 'witr'];
    final days = <String>[];
    for (
      var d = DateTime(2006, 12, 1, 12);
      d.year < 2026 || d.month < 12;
      d = DateTime(d.year, d.month, d.day + 1, 12)
    ) {
      days.add(
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}',
      );
    }
    final b = db.batch();
    for (final day in days) {
      for (final i in items) {
        b.insert('box', Box('prayer', i, day, BoxState.owed).toRow());
      }
    }
    // 1000 fills on the newest fajr..witr days, each logged on 2026-11-30.
    for (var k = 0; k < 1000; k++) {
      final day = days[days.length - 1 - k ~/ 6], item = items[k % 6];
      b.update(
        'box',
        {'state': 'qada'},
        where: 'module=? AND item=? AND date=?',
        whereArgs: ['prayer', item, day],
      );
      b.insert('qada_log', {
        'module': 'prayer',
        'item': item,
        'box_date': day,
        'at': '2026-11-30T12:00:00',
      });
    }
    await b.commit(noResult: true);
    final total = days.length * items.length;
    expect(total, greaterThan(43000));

    final sw = Stopwatch()..start();
    final r = await repo.owedDeltas('prayer');
    sw.stop();
    // ignore: avoid_print
    print('T21 owedDeltas over $total boxes: ${sw.elapsedMilliseconds} ms');

    expect(r.keys.toSet(), items.toSet());
    for (final e in r.entries) {
      expect(e.value.length, lessThanOrEqualTo(days.length + 1), reason: e.key);
      expect(e.value.values, everyElement(isNot(0)), reason: e.key);
    }
    final sum = r.values.expand((m) => m.values).fold<int>(0, (s, v) => s + v);
    expect(sum, total - 1000); // equals the remaining owed count
    final owed = await repo.owedCounts('prayer', items);
    expect(owed.values.fold<int>(0, (s, v) => s + v), total - 1000);
  }, timeout: const Timeout(Duration(minutes: 2)));

  // NFR-002 AC-4: fillLatestOwed rolls back the box update when the log insert fails.
  test('V8 fillLatestOwed failing at the log insert changes nothing', () async {
    await owe('fajr', ['2026-11-29', '2026-11-30']);
    await failOn('BEFORE INSERT ON qada_log');
    final before = await snapshot();
    await expectLater(
      repo.fillLatestOwed('prayer', 'fajr'),
      throwsA(isA<DatabaseException>()),
    );
    expect(await snapshot(), before);
    expect(await repo.get('prayer', 'fajr', '2026-11-30'), BoxState.owed);
  });

  // NFR-002 AC-4: undoLastFill rolls back the log delete when the box update fails.
  test('V9 undoLastFill failing at the box update changes nothing', () async {
    await owe('fajr', ['2026-11-30']);
    await repo.fillLatestOwed('prayer', 'fajr');
    await failOn('BEFORE UPDATE ON box');
    final before = await snapshot();
    await expectLater(
      repo.undoLastFill('prayer', 'fajr'),
      throwsA(isA<DatabaseException>()),
    );
    expect(await snapshot(), before);
    expect(await db.query('qada_log'), hasLength(1));
    await db.execute('DROP TRIGGER fail');
    expect(await repo.undoLastFill('prayer', 'fajr'), isTrue);
    expect(await repo.get('prayer', 'fajr', '2026-11-30'), BoxState.owed);
  });

  // NFR-002 AC-4: replaceGenerated failing at the re-log rolls back the delete and insert.
  test('V10 replaceGenerated failing at the re-log changes nothing', () async {
    const gen = [
      Box('prayer', 'fajr', '2026-11-29', BoxState.owed, generated: true),
      Box('prayer', 'fajr', '2026-11-30', BoxState.owed, generated: true),
    ];
    await repo.replaceGenerated('prayer', gen);
    await repo.fillLatestOwed('prayer', 'fajr');
    await failOn('BEFORE INSERT ON qada_log');
    final before = await snapshot();
    expect(before.map((t) => t.length), [2, 1, 0]);
    await expectLater(
      repo.replaceGenerated('prayer', gen),
      throwsA(isA<DatabaseException>()),
    );
    expect(await snapshot(), before);
  });

  // NFR-002 AC-4, ADR-018 B: setMenstrual with items rolls back the day flag when a box move fails.
  test('V11 setMenstrual with items failing at the box update changes nothing', () async {
    await repo.set('prayer', 'fajr', '2026-11-30', BoxState.open);
    await failOn('BEFORE UPDATE ON box');
    final before = await snapshot();
    await expectLater(
      repo.setMenstrual(
        '2026-11-30',
        true,
        module: 'prayer',
        items: ['fajr'],
      ),
      throwsA(isA<DatabaseException>()),
    );
    expect(await snapshot(), before);
    expect(await db.query('day'), isEmpty);
    expect(await repo.get('prayer', 'fajr', '2026-11-30'), BoxState.open);
  });
}
