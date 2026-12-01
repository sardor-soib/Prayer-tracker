import 'package:prayer_tracker/core/db.dart';
import 'package:prayer_tracker/core/module.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void useFfi() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
}

Future<Database> memDb([List<TrackerModule> modules = const []]) =>
    openAppDb(path: inMemoryDatabasePath, modules: modules);
