import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'core/app.dart';
import 'core/app_scope.dart';
import 'core/box_repo.dart';
import 'core/db.dart';
import 'core/settings.dart';
import 'core/ui/theme.dart';
import 'modules.dart';
import 'modules/prayer/times.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  addFontLicense();
  final settings = Settings(await SharedPreferences.getInstance());
  final db = await openAppDb(moduleMigrations: moduleMigrations); // ADR-012: DB first
  final repo = BoxRepo(db);
  final modules = buildModules(db, settings, TimesRepo(db, http.Client(), settings));
  final start = StartWork(repo, settings, modules);
  WidgetsBinding.instance.addObserver(start); // resume -> run (ADR-006)
  runApp(AppScope(db: db, repo: repo, settings: settings, modules: modules, start: start, child: const App()));
  WidgetsBinding.instance.addPostFrameCallback((_) => start.run()); // never before first paint (NFR-001 AC-3)
}
