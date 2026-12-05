import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prayer_tracker/core/app.dart';
import 'package:prayer_tracker/core/app_scope.dart';
import 'package:prayer_tracker/core/box_repo.dart';
import 'package:prayer_tracker/core/csv_actions.dart';
import 'package:prayer_tracker/core/notifications.dart';
import 'package:prayer_tracker/core/settings.dart';
import 'package:prayer_tracker/modules.dart';
import 'package:prayer_tracker/modules/prayer/locator.dart';
import 'package:prayer_tracker/modules/prayer/prayer_module.dart';
import 'package:prayer_tracker/modules/prayer/prayer_ui.dart';
import 'package:prayer_tracker/modules/prayer/times.dart';
import 'package:prayer_tracker/modules/prayer/widget_sync.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'db.dart';

/// Pumps the real App with one Prayer module over an in-memory DB. [seed] runs before the first pump.
/// Default clock 2026-12-01 14:00 (a Tuesday) without times: today = 2026-12-01, yesterday = 2026-11-30.
/// The same clock feeds StartWork, so History's "today" is deterministic (PLAN-005 D4).
/// [files] replaces the share sheet / file picker seam (PLAN-006 D2).
/// [notifications] replaces the plugin seam; default a fresh [FakeNotifications] (PLAN-007 D2).
/// [prefs] are merged over `setupDone: true, introSeen: true`; pass `{'setupDone': false}` for the setup flow (PLAN-008).
/// [locator] defaults to a [FakeLocator] with no fix; [client] defaults to a MockClient answering 500.
/// [clock] overrides [now] so a test can move time (PLAN-010 V4).
/// [homeWidget] replaces the home_widget seam; default a fresh [FakeWidgetHost] (PLAN-009).
Future<(PrayerModule, BoxRepo)> pumpApp(
  WidgetTester t, {
  Map<String, Object> prefs = const {},
  DayTimes? times,
  DateTime? now,
  DateTime Function()? clock,
  CsvFiles files = const CsvFiles(),
  Notifications? notifications,
  Locator? locator,
  http.Client? client,
  WidgetHost? homeWidget,
  Future<void> Function(PrayerModule m, BoxRepo repo)? seed,
}) async {
  SharedPreferences.setMockInitialValues({'setupDone': true, 'introSeen': true, ...prefs});
  final db = await memDb(moduleMigrations);
  addTearDown(db.close);
  final settings = Settings(await SharedPreferences.getInstance());
  final repo = BoxRepo(db);
  final timesRepo = TimesRepo(
    db,
    client ?? MockClient((_) async => http.Response('', 500)),
    settings,
  );
  final module = PrayerModule(
    repo,
    settings,
    (d) async => times?.date == d ? times : null,
  );
  DateTime clockNow() => clock?.call() ?? now ?? DateTime(2026, 12, 1, 14);
  final ui = PrayerModuleUi(
    module,
    timesRepo,
    clock: clockNow,
    notifications: notifications ?? FakeNotifications(),
    locator: locator ?? FakeLocator(),
    homeWidget: homeWidget ?? FakeWidgetHost(),
  );
  if (seed != null) await seed(module, repo);
  await t.pumpWidget(
    AppScope(
      db: db,
      repo: repo,
      settings: settings,
      modules: [ui],
      start: StartWork(repo, settings, [ui], clock: clockNow),
      files: files,
      child: const App(),
    ),
  );
  await t.pumpAndSettle();
  return (module, repo);
}

/// Records seam calls in order: 'cancel' | 'schedule' | 'askNotif' | 'askExact' | 'openSettings' (PLAN-007 D2, D11; PLAN-008 D15).
/// [exact] = canScheduleExact; requestExact sets it to [grantExact] when not yet allowed.
/// [enabled] = notificationsEnabled.
class FakeNotifications extends Notifications {
  FakeNotifications({
    this.exact = true,
    this.error,
    this.grantNotif = true,
    this.grantExact = true,
    this.askError,
    this.enabled = true,
  });
  bool exact, enabled;
  final bool grantNotif, grantExact;
  final Object? error, askError;
  final calls = <String>[];
  final scheduled =
      <
        ({
          int id,
          DateTime at,
          String title,
          String body,
          String channel,
          bool exact,
        })
      >[];

  @override
  Future<bool> canScheduleExact() async => exact;

  @override
  Future<void> cancelAll() async {
    if (error != null) throw error!;
    calls.add('cancel');
    scheduled.clear();
  }

  @override
  Future<void> schedule(
    int id,
    DateTime at,
    String title,
    String body,
    String channel, {
    required bool exact,
  }) async {
    calls.add('schedule');
    scheduled.add((
      id: id,
      at: at,
      title: title,
      body: body,
      channel: channel,
      exact: exact,
    ));
  }

  @override
  Future<bool> requestNotifications() async {
    calls.add('askNotif');
    if (askError != null) throw askError!;
    return grantNotif;
  }

  @override
  Future<bool> requestExact() async {
    calls.add('askExact');
    if (!exact) exact = grantExact;
    return exact;
  }

  @override
  Future<bool> notificationsEnabled() async => enabled;

  @override
  Future<bool> openSettings() async {
    calls.add('openSettings');
    return true;
  }
}

/// Records 'register' / 'push' in order and the pushed JSON; throws [error] if set (PLAN-009 D4).
class FakeWidgetHost extends WidgetHost {
  FakeWidgetHost({this.error});
  final Object? error;
  final calls = <String>[];
  final pushes = <String>[];

  @override
  Future<void> register() async {
    if (error != null) throw error!;
    calls.add('register');
  }

  @override
  Future<void> push(String data) async {
    if (error != null) throw error!;
    calls.add('push');
    pushes.add(data);
  }
}

/// Returns [fix] (null = no location), names it [place] and suggests [places]; records calls (PLAN-008 D6).
class FakeLocator extends Locator {
  FakeLocator([this.fix, this.place, this.places = const []]);
  ({double lat, double lng})? fix;
  Place? place;
  List<Place> places;
  int calls = 0;
  final queries = <String>[];

  @override
  Future<({double lat, double lng})?> locate() async {
    calls++;
    return fix;
  }

  @override
  Future<Place?> name(double lat, double lng, String lang) async => place;

  @override
  Future<List<Place>> search(String query, String lang) async {
    queries.add(query);
    return places;
  }
}

Finder key(String k) => find.byKey(ValueKey(k));
String textOf(WidgetTester t, String k) => t.widget<Text>(key(k)).data!;

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(
    f,
  ); // the default 800x600 test view can put the switch below the fold
  await t.tap(f);
  await t.pumpAndSettle();
}

/// Real Rubik metrics for fit tests (the default test font is about twice as wide). Use in setUpAll.
Future<void> loadRubik() async {
  final l = FontLoader('Rubik');
  for (final w in ['Regular', 'Medium', 'SemiBold']) {
    l.addFont(
      Future.value(
        ByteData.sublistView(
          File('assets/fonts/Rubik-$w.ttf').readAsBytesSync(),
        ),
      ),
    );
  }
  await l.load();
}
