import 'package:sqflite/sqflite.dart';

import 'core/box_repo.dart';
import 'core/module_ui.dart';
import 'core/settings.dart';
import 'modules/prayer/prayer_module.dart';
import 'modules/prayer/prayer_ui.dart';
import 'modules/prayer/times.dart';

/// Static v1 schema of every module, passed to openAppDb before any module is built (ADR-012).
const List<List<String>> moduleMigrations = [PrayerModule.migrationSql];

/// All modules the app ships, in display order. Called after openAppDb (ADR-012).
List<ModuleUi> buildModules(Database db, Settings s, TimesRepo times) =>
    [PrayerModuleUi(PrayerModule(BoxRepo(db), s, times.forDate), times)];
