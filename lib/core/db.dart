import 'package:sqflite/sqflite.dart';

const _core = [
  'CREATE TABLE IF NOT EXISTS box(module TEXT NOT NULL, item TEXT NOT NULL, date TEXT NOT NULL, '
      'state TEXT NOT NULL, generated INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(module, item, date))',
  'CREATE TABLE IF NOT EXISTS qada_log(id INTEGER PRIMARY KEY AUTOINCREMENT, module TEXT NOT NULL, '
      'item TEXT NOT NULL, box_date TEXT NOT NULL, at TEXT NOT NULL)',
  'CREATE TABLE IF NOT EXISTS day(date TEXT PRIMARY KEY, menstrual INTEGER NOT NULL DEFAULT 0)',
];

/// Schema steps after v1: kDbUpgrades[i] migrates version i+1 to i+2. Append only; never edit a shipped step.
/// A module table added after release goes here, not in moduleMigrations (which is the frozen v1 schema).
const List<List<String>> kDbUpgrades = [];

/// Opens the app database at version `upgrades.length + 1` (ADR-012). Fresh install: core, module
/// and all upgrade DDL. Existing DB: only the missing steps. Up to date: no DDL. Tests inject [upgrades].
Future<Database> openAppDb(
        {String? path, List<List<String>> moduleMigrations = const [], List<List<String>> upgrades = kDbUpgrades}) =>
    openDatabase(path ?? 'tracker.db',
        version: upgrades.length + 1,
        onCreate: (db, _) => _run(db, [..._core, for (final m in moduleMigrations) ...m, for (final s in upgrades) ...s]),
        onUpgrade: (db, from, _) => _run(db, [for (final s in upgrades.skip(from - 1)) ...s]),
        onDowngrade: (_, from, to) => throw StateError('database v$from is newer than app v$to'));

Future<void> _run(Database db, List<String> sql) async {
  for (final s in sql) {
    await db.execute(s);
  }
}
