import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prayer_tracker/core/app.dart';
import 'package:prayer_tracker/core/app_scope.dart';
import 'package:prayer_tracker/core/box_repo.dart';
import 'package:prayer_tracker/core/module_ui.dart';
import 'package:prayer_tracker/core/settings.dart';
import 'package:prayer_tracker/core/ui/theme.dart';
import 'package:prayer_tracker/modules.dart';
import 'package:prayer_tracker/modules/prayer/prayer_module.dart';
import 'package:prayer_tracker/modules/prayer/times.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../helpers/db.dart';

/// ModuleUi double whose prepare and start work throw (T12).
class _ThrowingUi extends ModuleUi {
  _ThrowingUi(this.module);
  @override
  final PrayerModule module;
  int starts = 0;
  @override
  String name(BuildContext c) => module.id;
  @override
  Widget todaySection(BuildContext c) => const SizedBox.shrink();
  @override
  Future<HistoryData> historyData(String from, String to) =>
      throw UnimplementedError();
  @override
  Future<void> prepare(DateTime now) async {
    throw StateError('secret 41.3,69.2 2026-12-01');
  }

  @override
  Future<void> onStart(DateTime now) async {
    starts++;
    throw StateError('secret 41.3,69.2 2026-12-01');
  }
}

void main() {
  late Database db;
  late Settings s;
  late BoxRepo repo;
  late List<Uri> reqs;

  /// Settings + DB + registry with a MockClient that records requests; [onReq] runs per request.
  Future<List<ModuleUi>> setUpModules(
    Map<String, Object> prefs, {
    void Function()? onReq,
  }) async {
    SharedPreferences.setMockInitialValues(prefs);
    s = Settings(await SharedPreferences.getInstance());
    db = await memDb(moduleMigrations);
    addTearDown(db.close);
    repo = BoxRepo(db);
    reqs = [];
    final client = MockClient((r) async {
      reqs.add(r.url);
      onReq?.call();
      return http.Response('', 500);
    });
    return buildModules(db, s, TimesRepo(db, client, s));
  }

  DateTime clock() => DateTime(2026, 12, 1, 10);

  group('registry and start work', () {
    setUpAll(useFfi);

    // FR-019.2 AC-2, US-027: the registry ships exactly the Prayer module.
    test('T10 buildModules returns [PrayerModule]', () async {
      final mods = await setUpModules({});
      expect(mods.length, 1);
      expect(mods.single.module, isA<PrayerModule>());
      expect(mods.single.module.id, 'prayer');
      expect(
        mods.map((m) => m.module.id).toSet().length,
        mods.length,
      ); // no duplicates
    });

    // ADR-017, FR-003.1 AC-1, PLAN-010 D1: concurrent calls coalesce into one rerun; refresh runs before the day check.
    test('T11 StartWork coalesces concurrent calls into one rerun, refresh before the day check', () async {
      final seen = <String?>[];
      final mods = await setUpModules({
        'setupDone': true,
        'method': 2,
        'lat': 41.3,
        'lng': 69.2,
      }, onReq: () => seen.add(s.lastChecked('prayer')));
      final w = StartWork(repo, s, mods, clock: clock);
      var notified = 0;
      w.addListener(() => notified++);
      final f = [w.run(), w.run(), w.run()];
      await Future.wait(f);
      expect(reqs.length, 2);
      expect(
        seen.first,
        isNull,
      ); // prepare's refresh ran before the first day check
      expect(
        seen.skip(1),
        everyElement('2026-11-30'),
      ); // the rerun refreshes after the first check
      expect(notified, 1);
      // A later single call is a fresh chain: one more request, one more notification.
      await w.run();
      expect(reqs.length, 3);
      expect(notified, 2);
    });

    // CS-010, NFR-004, NFR-002 AC-3: start work never throws, clears its in-flight flag, and logs only the error type.
    // PLAN-010 D1: a failing prepare does not block the day check.
    test('T12 StartWork swallows errors and logs no private data', () async {
      await setUpModules({'setupDone': true});
      final ui = _ThrowingUi(PrayerModule(repo, s, (_) async => null));
      final w = StartWork(repo, s, [ui], clock: clock);
      final logs = <String>[];
      final orig = debugPrint;
      debugPrint = (m, {wrapWidth}) => logs.add(m ?? '');
      addTearDown(() => debugPrint = orig);
      await expectLater(w.run(), completes);
      expect(s.lastChecked('prayer'), '2026-11-30'); // day check ran despite the failing prepare, before the failing onStart
      await expectLater(w.run(), completes);
      expect(ui.starts, 2);
      expect(logs, isNotEmpty);
      expect(logs.join('\n'), contains('StateError'));
      expect(logs.join(), contains('prepare failed'));
      for (final secret in ['secret', '41.3', '2026-12-01']) {
        expect(logs.join('\n'), isNot(contains(secret)), reason: secret);
      }
    });

    // FR-009.8, D5: without method/location the refresh sends nothing, the day check still runs.
    test('T14 no method/location -> refresh sends no request', () async {
      final mods = await setUpModules({'setupDone': true});
      await StartWork(repo, s, mods, clock: clock).run();
      expect(reqs, isEmpty);
      expect(s.lastChecked('prayer'), '2026-11-30');
    });

    test(
      'T14 boundary: method without location still sends no request',
      () async {
        final mods = await setUpModules({'setupDone': true, 'method': 2});
        await StartWork(repo, s, mods, clock: clock).run();
        expect(reqs, isEmpty);
      },
    );
  });

  group('locale', () {
    setUpAll(useFfiNoIsolate);

    Future<void> pump(WidgetTester t, Map<String, Object> prefs) async {
      final mods = await setUpModules({'setupDone': true, ...prefs});
      await t.pumpWidget(
        AppScope(
          db: db,
          repo: repo,
          settings: s,
          modules: mods,
          start: StartWork(repo, s, mods, clock: clock),
          child: const App(),
        ),
      );
      await t.pumpAndSettle();
    }

    void phone(WidgetTester t, String code) {
      t.platformDispatcher.localesTestValue = [Locale(code)];
      addTearDown(t.platformDispatcher.clearLocalesTestValue);
    }

    // FR-018.2 AC-1, US-025 AC-1: the phone language is used when Settings.locale is unset.
    testWidgets('T13 phone uz -> uz text', (t) async {
      phone(t, 'uz');
      await pump(t, {});
      expect(t.takeException(), isNull);
      expect(find.text('Bugun'), findsOneWidget);
      expect(find.text('Peşin'), findsWidgets);
      expect(find.text('Today'), findsNothing);
    });

    // FR-018.2, US-025 AC-2, D4: Settings.locale overrides the phone; ru Material localizations resolve.
    testWidgets('T13 Settings.locale ru overrides phone uz', (t) async {
      phone(t, 'uz');
      await pump(t, {'locale': 'ru'});
      expect(t.takeException(), isNull); // no "No MaterialLocalizations found"
      expect(find.text('Сегодня'), findsOneWidget);
      expect(find.text('Фаджр'), findsWidgets);
      expect(find.text('Каза'), findsOneWidget);
      expect(find.text('Bugun'), findsNothing);
    });

    // FR-018.2: an unsupported phone language falls back to en.
    testWidgets('T13 phone de -> en fallback', (t) async {
      phone(t, 'de');
      await pump(t, {});
      expect(t.takeException(), isNull);
      expect(find.text('Today'), findsOneWidget);
    });

    // Untrusted prefs value: an unsupported Settings.locale code falls back to en, no crash.
    testWidgets('T13 unsupported Settings.locale falls back to en', (t) async {
      phone(t, 'en');
      await pump(t, {'locale': 'xx'});
      expect(t.takeException(), isNull);
      expect(find.text('Today'), findsOneWidget);
    });

    // NFR-005 AC-1/AC-4, PLAN-005: three tabs, no module picker; History and Settings are real.
    testWidgets('shell has 3 tabs and switches body', (t) async {
      phone(t, 'en');
      await pump(t, {});
      expect(find.byType(NavigationDestination), findsNWidgets(3));
      await t.tap(find.byIcon(Icons.grid_view));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.text('By days'), findsOneWidget);
      expect(find.text('Coming soon'), findsNothing);
      expect(
        find.text('Prayer'),
        findsNothing,
      ); // no module picker (one module)
      await t.tap(find.byIcon(Icons.settings));
      await t.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('set-location')),
        findsOneWidget,
      ); // the real Settings screen
      expect(find.text('By days'), findsNothing);
    });
  });

  // NFR-005 AC-3, design system: approved tokens and the bundled Rubik font.
  test('T19 theme tokens and bundled font', () {
    final light = appTheme(Brightness.light), dark = appTheme(Brightness.dark);
    expect(light.colorScheme.primary, const Color(0xFF0F7A63));
    expect(light.colorScheme.surfaceContainerLowest, const Color(0xFFFFFFFF));
    expect(dark.colorScheme.primary, const Color(0xFF5ED3B5));
    expect(light.colorScheme.brightness, Brightness.light);
    expect(dark.colorScheme.brightness, Brightness.dark);
    expect(light.extension<AppColors>(), isNotNull);
    expect(dark.extension<AppColors>(), isNotNull);
    expect(dark.extension<AppColors>()!.skyFajr, const Color(0xFF8C9BDB));
    // Design critique fix 2: history colours re-toned to the app palette, same in both themes.
    for (final t in [light, dark]) {
      final c = t.extension<AppColors>()!;
      expect(c.dayOntime, const Color(0xFF0F7A63));
      expect(c.dayMadeup, const Color(0xFF5ED3B5));
      expect(c.daySome, const Color(0xFFD9A23A));
      expect(c.dayNone, const Color(0xFFC2557A));
      expect(c.dayMenstrual, const Color(0xFF8A95A0));
    }
    expect(light.textTheme.bodyLarge!.fontFamily, 'Rubik');
    expect(dark.textTheme.bodyLarge!.fontFamily, 'Rubik');
    for (final f in [
      'Rubik-Regular.ttf',
      'Rubik-Medium.ttf',
      'Rubik-SemiBold.ttf',
      'OFL.txt',
    ]) {
      expect(File('assets/fonts/$f').existsSync(), isTrue, reason: f);
    }
    expect(
      File('assets/fonts/OFL.txt').readAsStringSync(),
      contains('SIL OPEN FONT LICENSE Version 1.1'),
    );
  });
}
