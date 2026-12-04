import 'package:flutter/widgets.dart';
import 'package:sqflite/sqflite.dart';

import 'box_repo.dart';
import 'csv_actions.dart';
import 'day_check.dart';
import 'module_ui.dart';
import 'settings.dart';

/// Dependencies for the widget tree. Built once in main(); never rebuilt.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.db,
    required this.repo,
    required this.settings,
    required this.modules,
    required this.start,
    this.files = const CsvFiles(),
    required super.child,
  });
  final Database db;
  final BoxRepo repo;
  final Settings settings;
  final List<ModuleUi> modules;
  final StartWork start;
  final CsvFiles files;

  static AppScope of(BuildContext c) => c.dependOnInheritedWidgetOfExactType<AppScope>()!;

  @override
  bool updateShouldNotify(AppScope old) => false;
}

/// Start/resume work as one serialized chain (ADR-017): each module's prepare (Prayer: times.refresh,
/// PLAN-010 D1), runDayCheck, then each module's onStart (Prayer: reminders, then the widget sync, PLAN-009). Notifies after each finished chain.
class StartWork extends ChangeNotifier with WidgetsBindingObserver {
  StartWork(this.repo, this.settings, this.modules, {this.clock = DateTime.now});
  final BoxRepo repo;
  final Settings settings;
  final List<ModuleUi> modules;
  final DateTime Function() clock;
  Future<void>? _inFlight;
  bool _again = false;

  /// Single in-flight: a call during a run returns that run's future and queues one rerun. Never throws.
  /// A no-op until setup is done, so firstDay and the first day close wait for Finish (PLAN-008 D2).
  Future<void> run() {
    if (!settings.setupDone) return Future.value();
    if (_inFlight != null) {
      _again = true;
      return _inFlight!;
    }
    return _inFlight = () async {
      do {
        _again = false;
        for (final m in modules) {
          try {
            await m.prepare(clock());
          } catch (e) {
            debugPrint('prepare failed: ${e.runtimeType}'); // never blocks the day check
          }
        }
        try {
          await runDayCheck(clock(), [for (final m in modules) m.module], repo, settings);
          for (final m in modules) {
            await m.onStart(clock());
          }
        } catch (e) {
          debugPrint('start work failed: ${e.runtimeType}'); // no message: may hold dates/SQL (NFR-004)
        }
      } while (_again);
      _inFlight = null;
      notifyListeners();
    }();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) run();
  }
}
