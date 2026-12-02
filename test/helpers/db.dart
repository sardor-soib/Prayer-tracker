import 'package:prayer_tracker/core/db.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void useFfi() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
}

Future<Database> memDb([List<List<String>> moduleMigrations = const []]) =>
    openAppDb(path: inMemoryDatabasePath, moduleMigrations: moduleMigrations);
