import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_tracker/core/box.dart';
import 'package:prayer_tracker/core/box_repo.dart';
import 'package:prayer_tracker/core/db.dart';
import 'package:prayer_tracker/core/settings.dart';
import 'package:prayer_tracker/modules.dart';
import 'package:prayer_tracker/modules/prayer/prayer_module.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  test('creates core tables', () async {
    final db = await openAppDb(path: inMemoryDatabasePath);
    final rows = await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table'");
    final names = rows.map((r) => r['name']).toSet();
    expect(names, containsAll(['box', 'qada_log', 'day']));
    await db.close();
  });

  test('box primary key is (module, item, date)', () async {
    final db = await openAppDb(path: inMemoryDatabasePath);
    final row = {'module': 'prayer', 'item': 'fajr', 'date': '2026-12-01', 'state': 'ada', 'generated': 0};
    await db.insert('box', row);
    expect(() => db.insert('box', row, conflictAlgorithm: ConflictAlgorithm.abort), throwsA(isA<DatabaseException>()));
    await db.close();
  });

  group('versioned open (US-028)', () {
    late Directory dir;
    late String path;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('ptdb');
      path = '${dir.path}/t.db';
    });
    tearDown(() => dir.deleteSync(recursive: true));

    const s1 = ['ALTER TABLE box ADD COLUMN note TEXT'];
    const s2 = ['CREATE TABLE extra(x TEXT)'];

    Future<void> putFajr(Database db) =>
        db.insert('box', {'module': 'prayer', 'item': 'fajr', 'date': '2026-12-01', 'state': 'ada', 'generated': 0});
    Future<Set<Object?>> names(Database db, String type) async =>
        (await db.rawQuery('SELECT name FROM sqlite_master WHERE type=?', [type])).map((r) => r['name']).toSet();
    Future<Set<Object?>> boxCols(Database db) async =>
        (await db.rawQuery('PRAGMA table_info(box)')).map((r) => r['name']).toSet();
    Future<Object?> fajr(Database db) async {
      final r = await db.query('box', where: "module='prayer' AND item='fajr' AND date='2026-12-01'");
      return r.isEmpty ? null : r.first['state'];
    }

    Future<void> seedV1() async {
      final db = await openAppDb(path: path, upgrades: []);
      await putFajr(db);
      await db.close();
    }

    // US-028 AC-1 / FR-019.3 AC-2: fresh install is v1; module SQL runs after core (index on box needs core first).
    test('AC-1 fresh install is v1 with module SQL after core', () async {
      final db = await openAppDb(path: path, moduleMigrations: [
        ['CREATE INDEX box_state ON box(state)'],
        ['CREATE TABLE t(x TEXT)'],
      ]);
      expect(await db.getVersion(), 1);
      expect(await names(db, 'table'), containsAll(['box', 'qada_log', 'day', 't']));
      expect(await names(db, 'index'), contains('box_state'));
      await db.close();
    });

    // US-028 AC-1: reopening an up-to-date DB runs no DDL and keeps data.
    test('AC-1 reopen runs no DDL', () async {
      const mods = [
        ['CREATE TABLE t(x TEXT)'],
      ];
      var db = await openAppDb(path: path, moduleMigrations: mods);
      await putFajr(db);
      await db.execute('DROP TABLE day');
      await db.close();
      db = await openAppDb(path: path, moduleMigrations: mods);
      expect(await names(db, 'table'), isNot(contains('day')));
      expect(await fajr(db), 'ada');
      expect(await db.getVersion(), 1);
      await db.close();
    });

    // US-028 AC-2: an upgrade runs exactly the missing steps and keeps boxes (re-running s1 would throw).
    test('AC-2 upgrade runs exactly the missing steps and keeps boxes', () async {
      await seedV1();
      var db = await openAppDb(path: path, upgrades: [s1]);
      expect(await db.getVersion(), 2);
      expect(await boxCols(db), contains('note'));
      expect(await fajr(db), 'ada');
      await db.close();
      db = await openAppDb(path: path, upgrades: [s1, s2]);
      expect(await db.getVersion(), 3);
      expect(await names(db, 'table'), contains('extra'));
      expect(await fajr(db), 'ada');
      await db.close();
    });

    // US-028 AC-2: jumping several versions at once applies every missing step.
    test('AC-2 multi-step jump from v1 to v3', () async {
      await seedV1();
      final db = await openAppDb(path: path, upgrades: [s1, s2]);
      expect(await db.getVersion(), 3);
      expect(await boxCols(db), contains('note'));
      expect(await names(db, 'table'), contains('extra'));
      expect(await fajr(db), 'ada');
      await db.close();
    });

    // US-028 AC-2: a fresh install at vN has the same schema as an upgraded DB.
    test('AC-2 fresh install at vN equals the upgraded schema', () async {
      final db = await openAppDb(path: path, upgrades: [s1]);
      expect(await db.getVersion(), 2);
      expect(await boxCols(db), contains('note'));
      await db.close();
    });

    // NFR-002 AC-4: a failing upgrade step aborts the whole upgrade; no partial schema, data kept.
    test('failed upgrade aborts with no partial schema', () async {
      await seedV1();
      await expectLater(
          openAppDb(path: path, upgrades: [
            ['CREATE TABLE half(x)', 'ALTER TABLE nope ADD COLUMN y'],
          ]),
          throwsA(isA<DatabaseException>()));
      final db = await openAppDb(path: path, upgrades: []);
      expect(await db.getVersion(), 1);
      expect(await names(db, 'table'), isNot(contains('half')));
      expect(await fajr(db), 'ada');
      await db.close();
    });

    // NFR-002: an older app must refuse a newer DB rather than lower its version.
    test('downgrade is refused and the DB keeps its version', () async {
      var db = await openAppDb(path: path, upgrades: [s1]);
      await db.close();
      await expectLater(openAppDb(path: path, upgrades: []), throwsA(isA<StateError>()));
      db = await openAppDb(path: path, upgrades: [s1]);
      expect(await db.getVersion(), 2);
      await db.close();
    });
  });

  // US-028 AC-3 / ADR-012: the DB opens from static module SQL before any module exists.
  test('AC-3 DB opens before modules are built, then PrayerModule works on it', () async {
    SharedPreferences.setMockInitialValues({});
    final db = await openAppDb(path: inMemoryDatabasePath, moduleMigrations: moduleMigrations);
    final repo = BoxRepo(db);
    final m = PrayerModule(repo, Settings(await SharedPreferences.getInstance()), (_) async => null);
    await m.setAda('fajr', '2026-12-01', true);
    expect(await repo.get('prayer', 'fajr', '2026-12-01'), BoxState.ada);
    // PLAN-003 D5 / CS-008: the `times` cache is part of the v1 schema, with no upgrade step.
    final tables = await db.rawQuery("SELECT name FROM sqlite_master WHERE type='table' AND name='times'");
    expect(tables, hasLength(1));
    expect(await db.getVersion(), 1);
    await db.close();
  });
}
