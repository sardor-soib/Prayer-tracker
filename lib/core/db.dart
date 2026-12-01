import 'package:sqflite/sqflite.dart';

import 'module.dart';

const _core = [
  'CREATE TABLE IF NOT EXISTS box(module TEXT NOT NULL, item TEXT NOT NULL, date TEXT NOT NULL, '
      'state TEXT NOT NULL, generated INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(module, item, date))',
  'CREATE TABLE IF NOT EXISTS qada_log(id INTEGER PRIMARY KEY AUTOINCREMENT, module TEXT NOT NULL, '
      'item TEXT NOT NULL, box_date TEXT NOT NULL, at TEXT NOT NULL)',
  'CREATE TABLE IF NOT EXISTS day(date TEXT PRIMARY KEY, menstrual INTEGER NOT NULL DEFAULT 0)',
];

/// Opens the app database. shortcut: migrations use IF NOT EXISTS on every open, no versioning;
/// upgrade to onUpgrade with versions once a schema change must alter an existing table.
Future<Database> openAppDb({String? path, List<TrackerModule> modules = const []}) async {
  final db = await openDatabase(path ?? 'tracker.db');
  for (final sql in [..._core, for (final m in modules) ...m.migrations]) {
    await db.execute(sql);
  }
  return db;
}
