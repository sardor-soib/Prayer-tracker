import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_tracker/core/db.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('creates core tables', () async {
    final db = await openAppDb(path: inMemoryDatabasePath, modules: []);
    final rows = await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table'");
    final names = rows.map((r) => r['name']).toSet();
    expect(names, containsAll(['box', 'qada_log', 'day']));
    await db.close();
  });

  test('box primary key is (module, item, date)', () async {
    final db = await openAppDb(path: inMemoryDatabasePath, modules: []);
    final row = {'module': 'prayer', 'item': 'fajr', 'date': '2026-12-01', 'state': 'ada', 'generated': 0};
    await db.insert('box', row);
    expect(() => db.insert('box', row, conflictAlgorithm: ConflictAlgorithm.abort), throwsA(isA<DatabaseException>()));
    await db.close();
  });
}
