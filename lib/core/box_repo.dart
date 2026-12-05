import 'package:sqflite/sqflite.dart';

import 'box.dart';

/// All reads and writes of history boxes. Qada counts are derived here, never stored.
class BoxRepo {
  final Database db;
  BoxRepo(this.db);

  Future<void> set(String module, String item, String date, BoxState s, {bool generated = false}) =>
      db.insert('box', Box(module, item, date, s, generated: generated).toRow(),
          conflictAlgorithm: ConflictAlgorithm.replace);

  /// Manual edit (History sheet, PLAN-005 D7): writes [s] and drops the box's qada_log rows,
  /// so undoLastFill never reverts it and owedDeltas dates it by the box date.
  Future<void> setManual(String module, String item, String date, BoxState s) => db.transaction((tx) async {
        await tx.delete('qada_log', where: 'module=? AND item=? AND box_date=?', whereArgs: [module, item, date]);
        await tx.insert('box', Box(module, item, date, s).toRow(), conflictAlgorithm: ConflictAlgorithm.replace);
      });

  Future<BoxState?> get(String module, String item, String date) async {
    final r = await db.query('box',
        columns: ['state'], where: 'module=? AND item=? AND date=?', whereArgs: [module, item, date]);
    return r.isEmpty ? null : BoxState.values.byName(r.first['state'] as String);
  }

  Future<Map<String, int>> owedCounts(String module, Iterable<String> items) async {
    final rows = await db.rawQuery(
        "SELECT item, COUNT(*) c FROM box WHERE module=? AND state='owed' GROUP BY item", [module]);
    final counts = {for (final r in rows) r['item'] as String: r['c'] as int};
    return {for (final i in items) i: counts[i] ?? 0};
  }

  Future<bool> fillLatestOwed(String module, String item) => db.transaction((tx) async {
        final r = await tx.query('box',
            columns: ['date'],
            where: "module=? AND item=? AND state='owed'",
            whereArgs: [module, item],
            orderBy: 'date DESC',
            limit: 1);
        if (r.isEmpty) return false;
        final date = r.first['date'] as String;
        await tx.update('box', {'state': BoxState.qada.name},
            where: 'module=? AND item=? AND date=?', whereArgs: [module, item, date]);
        await tx.insert('qada_log',
            {'module': module, 'item': item, 'box_date': date, 'at': DateTime.now().toIso8601String()});
        return true;
      });

  // ADR-018: a flagged day never holds owed, so the toggle ignores flagged dates.
  // A generated qada box with no qada_log row was never made up by the user (Custom starting counts): not missed.
  static const _missed = "(state='owed' OR (state='qada' AND (generated=0 OR EXISTS (SELECT 1 FROM qada_log l "
      'WHERE l.module=box.module AND l.item=box.item AND l.box_date=box.date)))) '
      'AND date NOT IN (SELECT date FROM day WHERE menstrual=1)';

  /// Widget qada toggle: the newest owed-or-qada box of [item] flips owed <-> qada; older boxes are untouched.
  Future<bool> toggleLatestMissed(String module, String item) => db.transaction((tx) async {
        final r = await tx.query('box',
            columns: ['date', 'state'],
            where: 'module=? AND item=? AND $_missed',
            whereArgs: [module, item],
            orderBy: 'date DESC',
            limit: 1);
        if (r.isEmpty) return false;
        final date = r.first['date'] as String, made = r.first['state'] == BoxState.qada.name;
        await tx.update('box', {'state': (made ? BoxState.owed : BoxState.qada).name},
            where: 'module=? AND item=? AND date=?', whereArgs: [module, item, date]);
        if (made) {
          await tx.delete('qada_log', where: 'module=? AND item=? AND box_date=?', whereArgs: [module, item, date]);
        } else {
          await tx.insert('qada_log',
              {'module': module, 'item': item, 'box_date': date, 'at': DateTime.now().toIso8601String()});
        }
        return true;
      });

  /// Per item: true when its newest owed-or-qada box is qada (made up); false when owed or none.
  Future<Map<String, bool>> latestMissedMade(String module, Iterable<String> items) async => {
        for (final i in items)
          i: (await db.query('box',
                  columns: ['state'],
                  where: 'module=? AND item=? AND $_missed',
                  whereArgs: [module, i],
                  orderBy: 'date DESC',
                  limit: 1))
              .any((r) => r['state'] == BoxState.qada.name),
      };

  /// Reverts the newest qada fill whose box is still qada (boxes edited since are skipped).
  Future<bool> undoLastFill(String module, String item) => db.transaction((tx) async {
        final logs = await tx.query('qada_log',
            where: 'module=? AND item=?', whereArgs: [module, item], orderBy: 'id DESC');
        for (final l in logs) {
          await tx.delete('qada_log', where: 'id=?', whereArgs: [l['id']]);
          final n = await tx.update('box', {'state': BoxState.owed.name},
              where: "module=? AND item=? AND date=? AND state='qada'",
              whereArgs: [module, item, l['box_date']]);
          if (n == 1) return true;
        }
        return false;
      });

  Future<List<Box>> range(String module, String from, String to) async => (await db.query('box',
          where: 'module=? AND date>=? AND date<=?', whereArgs: [module, from, to], orderBy: 'date, item'))
      .map(Box.fromRow)
      .toList();

  /// Per item and date: +n boxes that are or were owed (owed or qada, at the box date),
  /// -n qada boxes at the day they were filled (latest qada_log.at, else the box date).
  Future<Map<String, Map<String, int>>> owedDeltas(String module) async {
    final out = <String, Map<String, int>>{};
    void add(List<Map<String, Object?>> rows, int sign) {
      for (final r in rows) {
        final m = out.putIfAbsent(r['item'] as String, () => {});
        m.update(r['d'] as String, (v) => v + sign * (r['n'] as int), ifAbsent: () => sign * (r['n'] as int));
      }
    }

    add(
        await db.rawQuery(
            "SELECT item, date d, COUNT(*) n FROM box WHERE module=? AND state IN ('owed','qada') GROUP BY item, date",
            [module]),
        1);
    add(
        await db.rawQuery(
            'SELECT item, d, COUNT(*) n FROM (SELECT b.item, MAX(b.date, COALESCE(MAX(substr(l.at,1,10)), b.date)) d '
            'FROM box b LEFT JOIN qada_log l ON l.module=b.module AND l.item=b.item AND l.box_date=b.date '
            "WHERE b.module=? AND b.state='qada' GROUP BY b.item, b.date) GROUP BY item, d",
            [module]),
        -1);
    for (final m in out.values) {
      m.removeWhere((_, v) => v == 0);
    }
    out.removeWhere((_, m) => m.isEmpty);
    return out;
  }

  /// Flags or unflags [date]. With [items], also moves those [module] boxes in the same transaction
  /// (ADR-018 B): on -> missing/open/owed become menstrual (ada/qada kept); off -> menstrual become [restore].
  Future<void> setMenstrual(String date, bool on,
          {String module = '', Iterable<String> items = const [], BoxState restore = BoxState.open}) =>
      db.transaction((tx) async {
        if (on) {
          await tx.insert('day', {'date': date, 'menstrual': 1}, conflictAlgorithm: ConflictAlgorithm.replace);
        } else {
          await tx.delete('day', where: 'date=?', whereArgs: [date]);
        }
        for (final item in items) {
          final where = 'module=? AND item=? AND date=? AND state ';
          final args = [module, item, date];
          if (on) {
            await tx.insert('box', Box(module, item, date, BoxState.menstrual).toRow(),
                conflictAlgorithm: ConflictAlgorithm.ignore);
            await tx.update('box', {'state': BoxState.menstrual.name},
                where: "$where IN ('open','owed')", whereArgs: args);
          } else {
            await tx.update('box', {'state': restore.name}, where: "$where='menstrual'", whereArgs: args);
          }
        }
      });

  Future<bool> isMenstrual(String date) async =>
      (await db.query('day', where: 'date=? AND menstrual=1', whereArgs: [date])).isNotEmpty;

  Future<Set<String>> menstrualDates(String from, String to) async => (await db.query('day',
          columns: ['date'], where: 'menstrual=1 AND date>=? AND date<=?', whereArgs: [from, to]))
      .map((r) => r['date'] as String)
      .toSet();

  /// Redo keeps made-up progress as a count and menstrual flags (ADR-019).
  /// [items] limits the redo to those items (e.g. Witr left alone while switched off); null = all items.
  Future<void> replaceGenerated(String module, List<Box> boxes, {Iterable<String>? items}) =>
      db.transaction((tx) async {
        final its = items?.toList();
        String only(String col) => its == null ? '' : ' AND $col IN (${List.filled(its.length, '?').join(',')})';
        final args = [module, ...?its];
        final made = await tx.rawQuery(
            'SELECT b.item, COUNT(DISTINCT b.date) c FROM box b JOIN qada_log l '
            'ON l.module=b.module AND l.item=b.item AND l.box_date=b.date '
            "WHERE b.module=? AND b.generated=1 AND b.state='qada'${only('b.item')} GROUP BY b.item",
            args);
        await tx.rawDelete(
            'DELETE FROM qada_log WHERE module=? AND EXISTS (SELECT 1 FROM box b WHERE b.module=qada_log.module '
            'AND b.item=qada_log.item AND b.date=qada_log.box_date AND b.generated=1)${only('item')}',
            args);
        await tx.delete('box', where: 'module=? AND generated=1${only('item')}', whereArgs: args);
        final b = tx.batch();
        for (final x in boxes) {
          b.insert('box', x.toRow(), conflictAlgorithm: ConflictAlgorithm.ignore);
        }
        await b.commit(noResult: true);
        await tx.rawUpdate(
            "UPDATE box SET state='menstrual' WHERE module=? AND generated=1 AND state='owed' "
            'AND date IN (SELECT date FROM day WHERE menstrual=1)${only('item')}',
            args);
        for (final r in made) {
          final item = r['item'] as String;
          final owed = await tx.query('box',
              columns: ['date'],
              where: "module=? AND item=? AND generated=1 AND state='owed'",
              whereArgs: [module, item],
              orderBy: 'date DESC',
              limit: r['c'] as int);
          // Newest first, as fillLatestOwed would have logged them, so undoLastFill keeps working.
          for (final o in owed) {
            await tx.update('box', {'state': BoxState.qada.name},
                where: 'module=? AND item=? AND date=?', whereArgs: [module, item, o['date']]);
            await tx.insert('qada_log',
                {'module': module, 'item': item, 'box_date': o['date'], 'at': DateTime.now().toIso8601String()});
          }
        }
      });

  Future<void> replaceAll(List<Box> boxes, Set<String> menstrual) => db.transaction((tx) async {
        await tx.delete('box');
        await tx.delete('qada_log');
        await tx.delete('day');
        final b = tx.batch();
        for (final x in boxes) {
          b.insert('box', x.toRow());
        }
        for (final d in menstrual) {
          b.insert('day', {'date': d, 'menstrual': 1});
        }
        await b.commit(noResult: true);
      });
}
