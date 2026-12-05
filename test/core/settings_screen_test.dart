import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prayer_tracker/core/app.dart';
import 'package:prayer_tracker/core/app_scope.dart';
import 'package:prayer_tracker/core/box.dart';
import 'package:prayer_tracker/core/box_repo.dart';
import 'package:prayer_tracker/core/csv.dart';
import 'package:prayer_tracker/core/csv_actions.dart';
import 'package:prayer_tracker/core/ui/theme.dart';
import 'package:prayer_tracker/modules/prayer/prayer_module.dart';
import 'package:prayer_tracker/modules/prayer/prayer_settings.dart';
import 'package:prayer_tracker/modules/prayer/starting_qada_form.dart';
import 'package:prayer_tracker/modules/prayer/times.dart';
import 'package:sqflite/sqflite.dart';

import '../helpers/db.dart';
import '../helpers/pump.dart';
import 'csv_flow_test.dart'
    show FakeFiles, bytes, fileBoxes, invalidMsg, known, validCsv;

/// PLAN-008 Step 3: Settings screen (D11), Prayer section (D13), language menu (D12), About (D14),
/// forced times refresh (D9, OQ-5 B), notification notes (D13, D15, OQ-6 A).
/// Tiles are found by their `set-*` keys and the language items by `lang-*`; sheets and notes by
/// their approved en ARB text (OQ-1). A sheet is closed with the system Back when it has no Save.
const _located = <String, Object>{'method': 3, 'lat': 41.3111, 'lng': 69.2797};
const _timesFailed =
    "Couldn't load prayer times. Check the city name and your internet.";
const _inexact = 'Reminders may be late. Allow exact alarms.';
const _notifOff = 'Notifications are off for this app.';
const _standard = "Standard (Shafi'i, Maliki, Hanbali)";
const _isna = 'Islamic Society of North America (ISNA)';

final _fixture = File('test/fixtures/aladhan_month.json').readAsStringSync();

/// A valid Aladhan December 2026: the fixture's day-1 timings for all 31 days.
String december() {
  final j = jsonDecode(_fixture) as Map<String, dynamic>;
  final day = (j['data'] as List).first as Map<String, dynamic>;
  j['data'] = [
    for (var d = 1; d <= 31; d++)
      {
        ...day,
        'date': {
          'gregorian': {'date': '${d.toString().padLeft(2, '0')}-12-2026'},
        },
      },
  ];
  return jsonEncode(j);
}

/// Records every request URL; answers December (200) or an empty [status] body.
MockClient recorder(List<Uri> reqs, {int status = 200}) =>
    MockClient((r) async {
      reqs.add(r.url);
      return http.Response(status == 200 ? december() : '', status);
    });

/// Seed: a full December in the times cache (needs method + location prefs).
Future<void> cacheDecember(PrayerModule m, BoxRepo r) async {
  final ok = await TimesRepo(
    r.db,
    MockClient((_) async => http.Response(december(), 200)),
    m.settings,
  ).refresh(DateTime(2026, 12, 1, 14));
  expect(ok, isTrue);
}

Future<int> cacheCount(BoxRepo r) async =>
    Sqflite.firstIntValue(await r.db.rawQuery('SELECT COUNT(*) FROM times'))!;

StartWork startOf(WidgetTester t) =>
    AppScope.of(t.element(find.byType(App))).start;

Finder navIcon(IconData i) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.byIcon(i));
Finder navText(String s) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(s));
Finder inTile(String k, String text) =>
    find.descendant(of: key(k), matching: find.text(text));

/// A tall view so the whole Settings list is built (ListView is lazy).
Future<(PrayerModule, BoxRepo)> pumpSettings(
  WidgetTester t, {
  Map<String, Object> prefs = const {},
  FakeNotifications? notifications,
  http.Client? client,
  CsvFiles files = const CsvFiles(),
  Future<void> Function(PrayerModule m, BoxRepo repo)? seed,
}) async {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(800, 2400);
  addTearDown(t.view.reset);
  final r = await pumpApp(
    t,
    prefs: prefs,
    notifications: notifications,
    client: client,
    files: files,
    seed: seed,
  );
  await tap(t, navIcon(Icons.settings));
  return r;
}

/// Closes a bottom sheet with the system Back (the change is applied on close or on change).
Future<void> closeSheet(WidgetTester t) async {
  if (find.byType(BottomSheet).evaluate().isNotEmpty) {
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
  }
}

Future<void> pickMethod(WidgetTester t, String name) async {
  await tap(t, key('set-method'));
  await tap(t, find.byType(DropdownButton<int>));
  await tap(t, find.text(name).last);
  await closeSheet(t);
}

Future<void> pickSchool(WidgetTester t, String label) async {
  await tap(t, key('set-method'));
  await tap(t, find.text(label).last);
  await closeSheet(t);
}

/// Gender is either inline in the section or behind the `set-gender` tile.
Future<void> pickGender(WidgetTester t, String label) async {
  if (find.text(label).evaluate().isEmpty) await tap(t, key('set-gender'));
  await tap(t, find.text(label).last);
  await closeSheet(t);
}

void main() {
  setUpAll(useFfiNoIsolate);

  // FR-014.2 AC-1, US-020 AC-1, D11: every Settings entry is there; the placeholder is gone.
  testWidgets('G1 Settings tab shows every entry', (t) async {
    await pumpSettings(t);
    for (final k in [
      'set-location',
      'set-method',
      'set-witr',
      'set-qiyam',
      'set-gender',
      'set-reminders',
      'set-redo',
      'set-language',
      'set-export',
      'set-import',
      'set-about',
    ]) {
      expect(key(k), findsOneWidget, reason: k);
    }
    expect(find.text('Coming soon'), findsNothing);
    expect(t.widget<SwitchListTile>(key('set-qiyam')).value, isTrue);
    expect(t.widget<SwitchListTile>(key('set-reminders')).value, isTrue);
    expect(inTile('set-reminders', 'Prayer reminders'), findsOneWidget);
    // Boundary (D7): no location yet -> "Not set".
    expect(inTile('set-location', 'Not set'), findsOneWidget);
  });

  // D7: coordinates show with 2 decimals.
  testWidgets('G1 location subtitle shows rounded coordinates', (t) async {
    await pumpSettings(t, prefs: _located);
    expect(inTile('set-location', '41.31, 69.28'), findsOneWidget);
  });

  // FR-009.4 AC-1, US-020 AC-2, D9: method and school changes force a refetch despite a full cache.
  testWidgets('G2 method and school changes force a times refetch', (t) async {
    final reqs = <Uri>[];
    final (m, repo) = await pumpSettings(
      t,
      prefs: _located,
      client: recorder(reqs),
      seed: cacheDecember,
    );
    expect(await cacheCount(repo), 31);
    await startOf(t).run();
    await t.pumpAndSettle();
    expect(reqs, isEmpty); // a full cache and no change -> no request

    await tap(t, key('set-method'));
    await closeSheet(t);
    expect(
      reqs,
      isEmpty,
    ); // boundary: opening the sheet without a change fetches nothing

    await pickMethod(t, _isna);
    expect(m.settings.method, 2);
    expect(reqs, hasLength(1));
    expect(reqs.last.path, '/v1/calendar/2026/12');
    expect(reqs.last.queryParameters['method'], '2');
    expect(reqs.last.queryParameters['latitude'], '41.31');
    expect(find.text(_timesFailed), findsNothing);
    expect(inTile('set-method', _isna), findsOneWidget);

    await pickSchool(t, _standard);
    expect(m.settings.school, 0);
    expect(reqs, hasLength(2));
    expect(reqs.last.queryParameters['school'], '0');
    expect(reqs.last.queryParameters['method'], '2');
    expect(await cacheCount(repo), 31);
  });

  // Owner: Custom method (99) shows angle fields; a valid angle saves and refetches with methodSettings,
  // an out-of-range value is ignored.
  testWidgets('G2b custom method angles refetch with methodSettings', (t) async {
    final reqs = <Uri>[];
    final (m, _) = await pumpSettings(
      t,
      prefs: {..._located, 'method': 99},
      client: recorder(reqs),
      seed: cacheDecember,
    );
    await startOf(t).run();
    await t.pumpAndSettle();
    await tap(t, key('set-method'));
    expect(key('angle-isha'), findsOneWidget);
    await t.enterText(key('angle-fajr'), '99');
    expect(m.settings.fajrAngle, 18);
    await t.enterText(key('angle-fajr'), '15,5');
    await closeSheet(t);
    expect(m.settings.fajrAngle, 15.5);
    expect(reqs.last.queryParameters['method'], '99');
    expect(reqs.last.queryParameters['methodSettings'], '15.5,null,17.0');
  });

  // OQ-5 B, FR-009.4, ADR-008: a failed forced refresh shows the snackbar and keeps the old cache.
  testWidgets('G3 failed refetch shows timesFailed and keeps the cache', (
    t,
  ) async {
    final reqs = <Uri>[];
    final (m, repo) = await pumpSettings(
      t,
      prefs: _located,
      client: recorder(reqs, status: 500),
      seed: cacheDecember,
    );
    await pickMethod(t, _isna);
    expect(reqs, hasLength(1));
    expect(find.text(_timesFailed), findsOneWidget);
    expect(m.settings.method, 2); // the choice is kept
    expect(await cacheCount(repo), 31);
    expect(
      await repo.db.query(
        'times',
        where: 'date = ?',
        whereArgs: ['2026-12-15'],
      ),
      hasLength(1),
    );
  });

  // OQ-5 B (D9): without a location nothing is fetched, so "check the city name" is not shown.
  testWidgets('G3 boundary: no location -> no request, no snackbar', (t) async {
    final reqs = <Uri>[];
    final (m, _) = await pumpSettings(
      t,
      prefs: {'method': 3},
      client: recorder(reqs, status: 500),
    );
    await pickMethod(t, _isna);
    expect(m.settings.method, 2);
    expect(reqs, isEmpty);
    expect(find.text(_timesFailed), findsNothing);
  });

  // I-3 (review W-2): location set but no method -> the fetch cannot run, so no snackbar.
  testWidgets('G3 boundary: no method -> no snackbar', (t) async {
    final reqs = <Uri>[];
    final (m, _) = await pumpSettings(
      t,
      prefs: {'lat': 41.3111, 'lng': 69.2797},
      client: recorder(reqs, status: 500),
    );
    await pickSchool(t, _standard);
    expect(m.settings.school, 0);
    expect(m.settings.method, isNull);
    expect(find.text(_timesFailed), findsNothing);
  });

  // FR-010.3 AC-1, US-020, D13: switch off cancels everything; back on schedules again.
  testWidgets('G4 reminders switch off cancels, on reschedules', (t) async {
    final n = FakeNotifications();
    final (m, _) = await pumpSettings(
      t,
      prefs: _located,
      notifications: n,
      seed: cacheDecember,
    );
    await tap(t, key('set-reminders'));
    expect(m.settings.reminders, isFalse);
    expect(t.widget<SwitchListTile>(key('set-reminders')).value, isFalse);
    expect(n.calls.last, 'cancel'); // no later schedule
    expect(n.scheduled, isEmpty);

    final before = n.calls.length;
    await tap(t, key('set-reminders'));
    expect(m.settings.reminders, isTrue);
    final after = n.calls.sublist(before);
    expect(after.first, 'cancel'); // a new chain ran
    expect(after, contains('schedule'));
    expect(n.scheduled, isNotEmpty);
  });

  // NFR-010 AC-2, US-014 AC-4, D13: no exact alarms -> note; Open settings asks, then the chain re-reads.
  testWidgets('G5 inexact note; Open settings grants and hides it', (t) async {
    final n = FakeNotifications(exact: false);
    await pumpSettings(t, notifications: n);
    expect(find.text(_inexact), findsOneWidget);
    expect(find.text(_notifOff), findsNothing);

    final before = n.calls.length;
    await tap(t, find.text('Open settings'));
    expect(n.calls.sublist(before), contains('askExact'));
    expect(n.calls.sublist(n.calls.indexOf('askExact')), contains('cancel'));
    expect(find.text(_inexact), findsNothing);
    expect(find.text('Open settings'), findsNothing);
  });

  // NFR-010 AC-2 (failure path): the user does not grant -> the note stays.
  testWidgets('G5 failure: not granted -> note stays', (t) async {
    final n = FakeNotifications(exact: false, grantExact: false);
    await pumpSettings(t, notifications: n);
    await tap(t, find.text('Open settings'));
    expect(n.calls, contains('askExact'));
    expect(find.text(_inexact), findsOneWidget);
  });

  // NFR-010 AC-2 (boundary): exact alarms allowed -> no note.
  testWidgets('G5 boundary: exact allowed -> no note', (t) async {
    await pumpSettings(t, notifications: FakeNotifications());
    expect(find.text(_inexact), findsNothing);
    expect(find.text(_notifOff), findsNothing);
    expect(find.text('Open settings'), findsNothing);
  });

  // OQ-6 A, FR-010.6, D15: notifications off -> its own note (not the exact one) and the way back.
  testWidgets('G6 notifications off note opens app settings', (t) async {
    final n = FakeNotifications(enabled: false, exact: false);
    await pumpSettings(t, notifications: n);
    expect(find.text(_notifOff), findsOneWidget);
    expect(find.text(_inexact), findsNothing);
    expect(find.text('Open settings'), findsOneWidget);
    await tap(t, find.text('Open settings'));
    expect(n.calls, contains('openSettings'));
    expect(n.calls, isNot(contains('askNotif'))); // never asks again by itself
  });

  // OQ-6 A, D13 (boundary): reminders off -> neither note.
  testWidgets('G6 boundary: reminders off -> no notes', (t) async {
    final n = FakeNotifications(enabled: false, exact: false);
    await pumpSettings(t, prefs: {'reminders': false}, notifications: n);
    expect(find.text(_notifOff), findsNothing);
    expect(find.text(_inexact), findsNothing);
    expect(find.text('Open settings'), findsNothing);
  });

  // FR-018.2 AC-1/AC-2, US-025 AC-2, D12: language override, then the chain reschedules in it.
  testWidgets('G7 language menu: Özbekça, then Phone language', (t) async {
    final n = FakeNotifications();
    final (m, _) = await pumpSettings(t, notifications: n);
    await tap(t, key('set-language'));
    for (final k in ['lang-phone', 'lang-en', 'lang-uz', 'lang-ru']) {
      expect(key(k), findsOneWidget, reason: k);
    }
    var before = n.calls.length;
    await tap(t, key('lang-uz'));
    expect(m.settings.locale, 'uz');
    expect(navText('Sozlamalar'), findsOneWidget);
    expect(n.calls.sublist(before), contains('cancel'));

    await tap(t, key('set-language'));
    before = n.calls.length;
    await tap(t, key('lang-phone'));
    expect(m.settings.locale, isNull);
    expect(navText('Settings'), findsOneWidget); // test phone = en
    expect(n.calls.sublist(before), contains('cancel'));
  });

  // FR-016, US-022, D11: Export reuses exportHistory through the CsvFiles seam.
  testWidgets('G8 Export tile shares the history CSV', (t) async {
    final f = FakeFiles();
    final (_, repo) = await pumpSettings(
      t,
      files: f,
      seed: (m, r) => r.set('prayer', 'fajr', '2026-11-30', BoxState.ada),
    );
    expect(f.csv, isNull);
    await tap(t, key('set-export'));
    expect(f.name, 'prayer-history-2026-12-01.csv');
    expect(
      parseCsv(f.csv!, known)!.boxes,
      await repo.range('prayer', '0000-01-01', '9999-12-31'),
    );
  });

  // FR-017, US-023, ADR-010: Import reuses importHistory (confirm, then replace).
  testWidgets('G8 Import tile replaces history after confirmation', (t) async {
    final f = FakeFiles()..toPick = bytes(validCsv);
    final (_, repo) = await pumpSettings(t, files: f);
    await tap(t, key('set-import'));
    expect(find.text('Replace history?'), findsOneWidget);
    await tap(t, key('import-replace'));
    expect(await repo.range('prayer', '0000-01-01', '9999-12-31'), fileBoxes);
  });

  // FR-017 (failure path, untrusted file): an invalid file changes nothing.
  testWidgets('G8 failure: invalid import file is rejected', (t) async {
    final f = FakeFiles()..toPick = bytes('not,a,csv\n');
    final (_, repo) = await pumpSettings(
      t,
      files: f,
      seed: (m, r) => r.set('prayer', 'fajr', '2026-11-30', BoxState.ada),
    );
    await tap(t, key('set-import'));
    expect(find.text(invalidMsg), findsOneWidget);
    expect(await repo.range('prayer', '0000-01-01', '9999-12-31'), [
      const Box('prayer', 'fajr', '2026-11-30', BoxState.ada),
    ]);
  });

  // D14 (open follow-up "Rubik OFL About/licences"): the font licence is registered.
  testWidgets('G9 addFontLicense registers Rubik OFL', (t) async {
    addFontLicense();
    final all = await t.runAsync(() => LicenseRegistry.licenses.toList());
    final rubik = all!.where((e) => e.packages.contains('Rubik')).toList();
    expect(rubik, isNotEmpty);
    expect(
      rubik.first.paragraphs.map((p) => p.text).join('\n'),
      contains('SIL OPEN FONT LICENSE'),
    );
  });

  // FR-014.5 (proposed), D14: About opens Flutter's licence page.
  testWidgets('G9 About opens the licence page', (t) async {
    await pumpSettings(t);
    expect(find.byType(LicensePage), findsNothing);
    await t.ensureVisible(key('set-about'));
    await t.tap(key('set-about'));
    await t.pump();
    await t.pump(
      const Duration(seconds: 1),
    ); // the page loads licences; no settle
    expect(find.byType(LicensePage), findsOneWidget);
  });

  // FR-006.3 AC-1: Witr off in Settings -> Today has no Witr row; back on restores it.
  testWidgets('G10 Witr switch off removes the Witr row', (t) async {
    final (m, _) = await pumpSettings(t);
    await tap(t, key('set-witr'));
    expect(m.settings.witr, isFalse);
    expect(t.widget<SwitchListTile>(key('set-witr')).value, isFalse);
    await tap(t, navIcon(Icons.today));
    expect(key('ada-witr'), findsNothing);
    expect(key('qada-witr'), findsNothing);
    expect(key('ada-qiyam'), findsOneWidget);

    await tap(t, navIcon(Icons.settings));
    await tap(t, key('set-witr'));
    await tap(t, navIcon(Icons.today));
    expect(key('ada-witr'), findsOneWidget);
  });

  // FR-006.3: Qiyam off -> no Qiyam row.
  testWidgets('G10 Qiyam switch off removes the Qiyam row', (t) async {
    final (m, _) = await pumpSettings(t);
    await tap(t, key('set-qiyam'));
    expect(m.settings.qiyam, isFalse);
    await tap(t, navIcon(Icons.today));
    expect(key('ada-qiyam'), findsNothing);
    expect(key('ada-witr'), findsOneWidget);
  });

  // FR-007, D5/D13: Woman -> the menstruation switch on Today; Man hides it again.
  testWidgets('G11 Gender Woman shows the menstruation switch', (t) async {
    final (m, _) = await pumpSettings(t);
    await tap(t, navIcon(Icons.today));
    expect(key('menstrual-today'), findsNothing);
    await tap(t, navIcon(Icons.settings));

    await pickGender(t, 'Woman');
    expect(m.settings.female, isTrue);
    await tap(t, navIcon(Icons.today));
    expect(key('menstrual-today'), findsOneWidget);

    await tap(t, navIcon(Icons.settings));
    await pickGender(t, 'Man');
    expect(m.settings.female, isFalse);
    await tap(t, navIcon(Icons.today));
    expect(key('menstrual-today'), findsNothing);
  });

  // FR-014.2, FR-009.1, D7, D9: a typed city replaces coordinates and forces a calendarByCity fetch.
  testWidgets('G12 Location sheet: city save -> subtitle and calendarByCity', (
    t,
  ) async {
    final reqs = <Uri>[];
    final (m, _) = await pumpSettings(
      t,
      prefs: _located,
      client: recorder(reqs),
      seed: cacheDecember,
    );
    expect(inTile('set-location', '41.31, 69.28'), findsOneWidget);
    await tap(t, key('set-location'));
    expect(find.byType(LocationEditor), findsOneWidget);
    expect(find.text('Use my location'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'City'), ' Tashkent ');
    await t.enterText(find.widgetWithText(TextField, 'Country'), 'Uzbekistan');
    await t.pumpAndSettle();
    await tap(t, find.text('Save'));

    expect(m.settings.city, 'Tashkent');
    expect(m.settings.country, 'Uzbekistan');
    expect(m.settings.lat, isNull);
    expect(inTile('set-location', 'Tashkent, Uzbekistan'), findsOneWidget);
    expect(reqs, hasLength(1));
    expect(reqs.single.path, '/v1/calendarByCity/2026/12');
    expect(reqs.single.queryParameters['city'], 'Tashkent');
    expect(reqs.single.queryParameters['country'], 'Uzbekistan');
    expect(reqs.single.queryParameters['method'], '3');
    expect(find.text(_timesFailed), findsNothing);
  });

  // Security (typed city is untrusted URL input): it stays a query value, never path or extra params.
  testWidgets('G12 security: city text is only a query value', (t) async {
    final reqs = <Uri>[];
    await pumpSettings(t, prefs: _located, client: recorder(reqs));
    await tap(t, key('set-location'));
    const evil = 'a/../b?x=1&method=99#f';
    await t.enterText(find.widgetWithText(TextField, 'City'), evil);
    await t.enterText(find.widgetWithText(TextField, 'Country'), 'Uzbekistan');
    await t.pumpAndSettle();
    await tap(t, find.text('Save'));
    expect(reqs, hasLength(1));
    expect(reqs.single.host, 'api.aladhan.com');
    expect(reqs.single.path, '/v1/calendarByCity/2026/12');
    expect(reqs.single.queryParameters['city'], evil);
    expect(reqs.single.queryParameters['method'], '3');
    expect(reqs.single.fragment, isEmpty);
  });

  // D7 (failure path): one empty field saves nothing, keeps coordinates and fetches nothing.
  testWidgets('G12 failure: empty country saves nothing', (t) async {
    final reqs = <Uri>[];
    final (m, _) = await pumpSettings(
      t,
      prefs: _located,
      client: recorder(reqs),
      seed: cacheDecember,
    );
    await tap(t, key('set-location'));
    await t.enterText(find.widgetWithText(TextField, 'City'), 'Tashkent');
    await t.pumpAndSettle();
    await tap(t, find.text('Save'));
    await closeSheet(t);
    expect(m.settings.city, isNull);
    expect(m.settings.lat, 41.3111);
    expect(inTile('set-location', '41.31, 69.28'), findsOneWidget);
    expect(reqs, isEmpty);
  });

  // FR-014.4 AC-1, NFR-005 AC-1: 3 tabs; Settings opens only sheets, menus and the licence page.
  testWidgets('G13 no new screens from Settings', (t) async {
    await pumpSettings(t);
    expect(find.byType(NavigationDestination), findsNWidgets(3));

    Future<void> opensPopup(String tile, Finder inside) async {
      await tap(t, key(tile));
      expect(inside, findsWidgets, reason: tile);
      expect(
        ModalRoute.of(t.element(inside.first)),
        isA<PopupRoute<dynamic>>(),
        reason: tile,
      );
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(inside, findsNothing, reason: tile);
    }

    await opensPopup('set-location', find.byType(LocationEditor));
    await opensPopup('set-method', find.byType(MethodSchoolFields));
    await opensPopup('set-redo', find.byType(StartingQadaForm));
    await opensPopup('set-language', key('lang-en'));
    expect(find.byType(NavigationDestination), findsNWidgets(3));
    expect(key('set-location'), findsOneWidget); // still on the Settings tab
  });
}
