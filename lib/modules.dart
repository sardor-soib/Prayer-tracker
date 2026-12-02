import 'core/module.dart';
import 'modules/prayer/prayer_module.dart';

/// Static v1 schema of every module, passed to openAppDb before any module is built (ADR-012).
const List<List<String>> moduleMigrations = [PrayerModule.migrationSql];

/// All modules the app ships, in display order.
List<TrackerModule> buildModules() => [];
