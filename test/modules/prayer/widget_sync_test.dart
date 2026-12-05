import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prayer_tracker/core/app.dart';
import 'package:prayer_tracker/core/app_scope.dart';
import 'package:prayer_tracker/core/box.dart';
import 'package:prayer_tracker/core/box_repo.dart';
import 'package:prayer_tracker/core/dates.dart';
import 'package:prayer_tracker/core/history/grid_painter.dart';
import 'package:prayer_tracker/core/settings.dart';
import 'package:prayer_tracker/core/ui/l10n_dates.dart';
import 'package:prayer_tracker/l10n/app_localizations.dart';
import 'package:prayer_tracker/modules.dart';
import 'package:prayer_tracker/modules/prayer/prayer_module.dart';
import 'package:prayer_tracker/modules/prayer/reminders.dart';
import 'package:prayer_tracker/modules/prayer/widget_sync.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/db.dart';
import '../../helpers/pump.dart';

// PLAN-009 Step 1 W1-W7: widgetData JSON (D1, owner OQ-4: qada = {id,name,owed}), syncWidget gate/seam (D4).

/// Fixture day: fajr 05:40, sunrise 07:00, dhuhr 12:10, asr 15:00, maghrib 17:00, isha 18:30, lastThird 03:00 next day.
DayTimes dt(String date) {
  final d = parseYmd(date);
  DateTime at(int h, int m, [int plus = 0]) =>
      DateTime(d.year, d.month, d.day + plus, h, m);
  return DayTimes(
    date,
    at(5, 40),
    at(7, 0),
    at(12, 10),
    at(15, 0),
    at(17, 0),
    at(18, 30),
    at(3, 0, 1),
  );
}

final day1 = dt('2026-12-01');
final day2 = dt('2026-12-02');
final at14 = DateTime(2026, 12, 1, 14);
final en = lookupAppLocalizations(const Locale('en'));

/// A module over a fresh in-memory DB; [times] is the cache-only lookup (default 12-01 and 12-02).
Future<PrayerModule> module(
  Map<String, Object> prefs, {
  List<DayTimes>? times,
}) async {
  SharedPreferences.setMockInitialValues({
    'setupDone': true,
    'locale': 'en',
    ...prefs,
  });
  final db = await memDb(moduleMigrations);
  addTearDown(db.close);
  final byDate = {
    for (final d in times ?? [day1, day2]) d.date: d,
  };
  return PrayerModule(
    BoxRepo(db),
    Settings(await SharedPreferences.getInstance()),
    (d) async => byDate[d],
  );
}

Future<Map<String, dynamic>> data(
  PrayerModule m, {
  AppLocalizations? l,
  DateTime? now,
}) async =>
    jsonDecode(await widgetData(m, l ?? en, now ?? at14))
        as Map<String, dynamic>;

List<Map<String, dynamic>> list(Object? v) =>
    (v as List).cast<Map<String, dynamic>>();
List<String> ids(Object? v) => [for (final i in list(v)) i['id'] as String];

/// Qada ids the widget shows green (newest missed one made up), in display order.
List<String> madeIds(Object? j) => [
  for (final q in list((j as Map)['qada']))
    if (q['made'] == true) q['id'] as String,
];
Map<String, dynamic> byId(Object? v, String id) =>
    list(v).firstWhere((i) => i['id'] == id);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized(); // appLocale reads the platform locales
  setUpAll(useFfi);

  group('W1 widgetData content and privacy', () {
    late PrayerModule m;
    late Map<String, dynamic> j;
    late String raw;
    setUp(() async {
      m = await module({});
      await m.repo.set('prayer', 'asr', '2026-12-01', BoxState.ada);
      await m.repo.set('prayer', 'dhuhr', '2026-12-01', BoxState.menstrual);
      await m.repo.set('prayer', 'fajr', '2026-11-30', BoxState.owed);
      raw = await widgetData(m, en, at14);
      j = jsonDecode(raw) as Map<String, dynamic>;
    });

    // FR-015.1 AC-1, US-021 AC-3: all 7 enabled prayers in allPrayers order; done only for the ada box.
    test('items are the 7 prayers in order, done only for asr', () {
      expect(ids(j['items']), allPrayers);
      expect(
        [
          for (final i in list(j['items']))
            if (i['done'] == true) i['id'],
        ],
        ['asr'],
      );
      expect(
        byId(j['items'], 'dhuhr')['done'],
        isFalse,
      ); // menstrual is not done
    });

    // US-021 AC-1, D1: `at` = cached start time in epoch ms; witr has none, qiyam = next Fajr - 1 h (owner).
    test('at is the cached time in ms, witr null, qiyam an hour before Fajr', () {
      for (final p in fardPrayers) {
        expect(
          byId(j['items'], p)['at'],
          day1.of(p)!.millisecondsSinceEpoch,
          reason: p,
        );
      }
      expect(byId(j['items'], 'witr')['at'], isNull);
      expect(
        byId(j['items'], 'qiyam')['at'],
        DateTime(2026, 12, 2, 4, 40).millisecondsSinceEpoch,
      );
    });

    // NFR-006, D1: en names; label = "Asr: On time" when done, else the name.
    test('names are en and label is the TalkBack text', () {
      expect(byId(j['items'], 'fajr')['name'], 'Fajr');
      expect(byId(j['items'], 'asr')['label'], 'Asr: On time');
      for (final i in list(j['items'])) {
        if (i['id'] != 'asr') expect(i['label'], i['name'], reason: i['id']);
      }
    });

    // FR-003, D1, D6: day/date/until of the current block, `next` = following day all unticked.
    test('day, date, until and the next block', () {
      expect(j['day'], '2026-12-01');
      expect(j['date'], headerDate(en, parseYmd('2026-12-01')));
      expect(j['date'], 'Tuesday, 1 December');
      expect(j['until'], day2.fajr.millisecondsSinceEpoch);
      final next = j['next'] as Map<String, dynamic>;
      expect(next['day'], '2026-12-02');
      expect(next['date'], headerDate(en, parseYmd('2026-12-02')));
      expect(ids(next['items']), allPrayers);
      for (final i in list(next['items'])) {
        expect(i['done'], isFalse, reason: i['id']);
        expect(i['label'], i['name'], reason: i['id']);
      }
      expect(byId(next['items'], 'asr')['at'], day2.asr.millisecondsSinceEpoch);
      expect(j['nextUntil'], DateTime(2026, 12, 3).millisecondsSinceEpoch); // 12-03 times not cached: midnight
    });

    // Audit 2: nextUntil is the Fajr after the next day when cached.
    test('nextUntil uses the cached Fajr of the day after next', () async {
      final day3 = dt('2026-12-03');
      final j = await data(await module({}, times: [day1, day2, day3]));
      expect(j['nextUntil'], day3.fajr.millisecondsSinceEpoch);
    });

    // NFR-004 AC-7, owner OQ-4 + widget redesign: exact key sets; qada items are {id,name,made} (no count, no total).
    test('privacy: exact key sets', () {
      expect(j.keys.toSet(), {
        'day',
        'date',
        'until',
        'items',
        'next',
        'nextUntil',
        'qada',
        'qadaTitle',
      });
      for (final i in [...list(j['items']), ...list(j['next']['items'])]) {
        expect(i.keys.toSet(), {'id', 'name', 'at', 'done', 'label'});
      }
      expect((j['next'] as Map).keys.toSet(), {'day', 'date', 'items'});
      expect(list(j['qada']), isNotEmpty);
      for (final q in list(j['qada'])) {
        expect(q.keys.toSet(), {'id', 'name', 'made'});
        expect(q['made'], isA<bool>());
      }
    });

    // NFR-004 AC-7, ADR-018: no menstruation, raw box state or owed dates in the JSON.
    test('privacy: no menstrual flag, states or owed dates', () {
      expect(raw, isNot(contains('menstrual')));
      expect(raw, isNot(contains('owed'))); // never a box state value
      expect(raw, isNot(contains('2026-11-30')));
      expect(raw, isNot(contains('"ada"')));
    });
  });

  group('W2 enabled prayers only', () {
    // FR-006.3 AC-1, FR-015.1 AC-1: Witr and Qiyam off -> exactly the 5 fard.
    test('Witr and Qiyam off: items are the fard only', () async {
      final j = await data(await module({'witr': false, 'qiyam': false}));
      expect(ids(j['items']), fardPrayers);
      expect(ids(j['next']['items']), fardPrayers);
    });

    // US-021 AC-3, FR-006.3: Witr on, Qiyam off -> fard + witr, no qiyam.
    test('Witr on, Qiyam off: no qiyam', () async {
      final j = await data(await module({'witr': true, 'qiyam': false}));
      expect(ids(j['items']), [...fardPrayers, 'witr']);
    });

    // D1: Kotlin relies on items[0..4] being the fard in every combination.
    test('first five ids are always the fard', () async {
      for (final w in [true, false]) {
        for (final q in [true, false]) {
          final j = await data(await module({'witr': w, 'qiyam': q}));
          expect(
            ids(j['items']).take(5),
            fardPrayers,
            reason: 'witr=$w qiyam=$q',
          );
        }
      }
    });
  });

  group('W3 prayer-day boundary', () {
    // FR-003, ADR-005: before Fajr the prayer day is still yesterday; until = today's Fajr.
    test('before Fajr: day is yesterday, until is the 12-02 Fajr', () async {
      final j = await data(await module({}), now: DateTime(2026, 12, 2, 4));
      expect(j['day'], '2026-12-01');
      expect(j['until'], day2.fajr.millisecondsSinceEpoch);
      expect(j['next']['day'], '2026-12-02');
    });

    // FR-003, D1: just at Fajr the new day starts (off-by-one at the boundary).
    test('at Fajr exactly: day is today', () async {
      final j = await data(await module({}), now: day2.fajr);
      expect(j['day'], '2026-12-02');
    });

    // D1: no times cached -> calendar day, until = next local midnight, every at null.
    test('no times: calendar day, midnight until, null at', () async {
      final j = await data(await module({}, times: []));
      expect(j['day'], '2026-12-01');
      expect(j['until'], DateTime(2026, 12, 2).millisecondsSinceEpoch);
      for (final i in [...list(j['items']), ...list(j['next']['items'])]) {
        expect(i['at'], isNull, reason: i['id']);
      }
    });
  });

  group('W4 locale', () {
    // FR-018: Russian names, owed flag and qada title.
    test('ru: names, made flag and title', () async {
      final m = await module({});
      await m.repo.set('prayer', 'fajr', '2026-11-30', BoxState.owed);
      final j = await data(m, l: lookupAppLocalizations(const Locale('ru')));
      expect(byId(j['items'], 'fajr')['name'], 'Фаджр');
      expect(byId(j['qada'], 'fajr')['name'], 'Фаджр');
      expect(madeIds(j), isEmpty);
      expect(j['qadaTitle'], 'Намазы каза');
      expect(j['date'], contains('декабря'));
    });

    // FR-018, D3: uz names, label, owed flag, title and the ARB (new-alphabet) date.
    test('uz: names, label, made flag, title and date', () async {
      final m = await module({});
      await m.repo.set('prayer', 'asr', '2026-12-01', BoxState.ada);
      await m.repo.set('prayer', 'fajr', '2026-11-30', BoxState.owed);
      final l = lookupAppLocalizations(const Locale('uz'));
      final j = await data(m, l: l);
      expect(byId(j['items'], 'fajr')['name'], 'Bomdod');
      expect(byId(j['items'], 'asr')['label'], 'Asr: Vaqtida');
      expect(madeIds(j), isEmpty);
      expect(j['qadaTitle'], 'Qazo namozlari');
      expect(j['date'], headerDate(l, parseYmd('2026-12-01')));
      expect(j['date'], contains('dekabr'));
    });

    // D3: syncWidget builds the strings in the app locale (Settings.locale) via appLocale.
    test('syncWidget uses Settings.locale', () async {
      final m = await module({'locale': 'ru'});
      expect(appLocale(m.settings), const Locale('ru'));
      final h = FakeWidgetHost();
      await syncWidget(m, h, at14);
      final j = jsonDecode(h.pushes.single) as Map<String, dynamic>;
      expect(byId(j['items'], 'fajr')['name'], 'Фаджр');
    });
  });

  group('W5 syncWidget', () {
    // PLAN-008 D2, D4: before setup nothing is registered or pushed.
    test('before setup: nothing pushed', () async {
      final m = await module({'setupDone': false});
      final h = FakeWidgetHost();
      await syncWidget(m, h, at14, register: true);
      expect(h.calls, isEmpty);
      expect(h.pushes, isEmpty);
    });

    // D4: after setup one push equal to widgetData under the key's JSON.
    test('after setup: one push equal to widgetData', () async {
      final m = await module({});
      await m.repo.set('prayer', 'asr', '2026-12-01', BoxState.ada);
      final h = FakeWidgetHost();
      await syncWidget(m, h, at14);
      expect(h.calls, ['push']);
      expect(h.pushes.single, await widgetData(m, en, at14));
    });

    // D4, D5.1: register: true registers before the push.
    test('register: true records register before push', () async {
      final h = FakeWidgetHost();
      await syncWidget(await module({}), h, at14, register: true);
      expect(h.calls, ['register', 'push']);
    });

    // D4, NFR-004: a failing host never throws out of syncWidget and logs the type only.
    test('host throws: no throw, type-only log', () async {
      final logs = <String>[];
      final orig = debugPrint;
      debugPrint = (msg, {wrapWidth}) => logs.add(msg ?? '');
      addTearDown(() => debugPrint = orig);
      final h = FakeWidgetHost(error: StateError('fajr 2026-11-30 secret'));
      await expectLater(
        syncWidget(await module({}), h, at14, register: true),
        completes,
      );
      expect(h.pushes, isEmpty);
      expect(logs.join('\n'), contains('StateError'));
      expect(logs.join('\n'), isNot(contains('2026-11-30')));
      expect(logs.join('\n'), isNot(contains('secret')));
    });
  });

  group('W6 qada', () {
    Future<PrayerModule> seeded(Map<String, Object> prefs) async {
      final m = await module(prefs);
      for (final (item, date) in [
        ('fajr', '2026-11-29'),
        ('fajr', '2026-11-30'),
        ('asr', '2026-11-30'),
        ('witr', '2026-11-30'),
      ]) {
        await m.repo.set('prayer', item, date, BoxState.owed);
      }
      return m;
    }

    // FR-015.1, owner OQ-4: qada = fard + witr in items order, never qiyam; names only.
    test('Witr on, Qiyam on: fard + witr, no qiyam, all still owed so grey', () async {
      final j = await data(await seeded({'witr': true, 'qiyam': true}));
      expect(ids(j['qada']), [...fardPrayers, 'witr']);
      expect(byId(j['qada'], 'fajr')['name'], 'Fajr');
      expect(madeIds(j), isEmpty);
      expect(j['qadaTitle'], 'Qada prayers');
    });

    // FR-006.3, D1: Witr off -> no witr slot, so its owed box shows nowhere (same as Today).
    test('Witr off: no witr slot', () async {
      final j = await data(await seeded({'witr': false}));
      expect(ids(j['qada']), fardPrayers);
      expect(madeIds(j), isEmpty);
    });

    // D1 boundary: nothing missed -> every slot grey, slots still listed.
    test('nothing missed: every slot grey', () async {
      final j = await data(await module({}));
      expect(ids(j['qada']), [...fardPrayers, 'witr']);
      expect(madeIds(j), isEmpty);
    });

    // Owner (widget toggle): green only while the NEWEST missed box is made up; older owed boxes don't matter.
    test('green follows the newest missed box only', () async {
      final m = await seeded({});
      await m.repo.set('prayer', 'fajr', '2026-11-29', BoxState.qada); // older made up: still grey
      expect(madeIds(await data(m)), isEmpty);
      await m.repo.set('prayer', 'fajr', '2026-11-30', BoxState.qada);
      await m.repo.set('prayer', 'fajr', '2026-11-29', BoxState.owed); // older owed: newest wins
      expect(madeIds(await data(m)), ['fajr']);
    });

    // Audit 1: Custom starting counts (Fajr 0, Dhuhr 2) generate Fajr boxes as qada the user never made up.
    test('generated qada never made up by the user is not missed', () async {
      final m = await module({});
      await m.repo.replaceGenerated('prayer', [
        for (final d in ['2026-11-29', '2026-11-30']) ...[
          Box('prayer', 'fajr', d, BoxState.qada, generated: true),
          Box('prayer', 'dhuhr', d, BoxState.owed, generated: true),
        ],
      ]);
      expect(madeIds(await data(m)), isEmpty);
      expect(await m.repo.toggleLatestMissed('prayer', 'fajr'), isFalse);
      expect(await m.repo.owedCounts('prayer', ['fajr']), {'fajr': 0});
      expect(await m.repo.toggleLatestMissed('prayer', 'dhuhr'), isTrue); // a generated owed box made up counts
      expect(madeIds(await data(m)), ['dhuhr']);
    });
  });

  group('W7 wire format', () {
    // D1, D4: the pushed string round-trips through jsonDecode as a map.
    test('JSON round-trips', () async {
      final raw = await widgetData(await module({}), en, at14);
      final j = jsonDecode(raw);
      expect(j, isA<Map<String, dynamic>>());
      expect(jsonEncode(j), raw);
    });

    // D4, D9, ADR-013: key and provider class names must match the Kotlin side.
    test('kWidgetKey and kWidgetNames', () {
      expect(kWidgetKey, 'data');
      expect(kWidgetNames, ['AdaWidget', 'QadaWidget', 'CombinedWidget']);
    });
  });

  group('S widget sync triggers (Step 2, pumpApp)', () {
    setUpAll(useFfiNoIsolate); // sqlite in the test isolate for testWidgets

    Map<String, dynamic> last(FakeWidgetHost h) =>
        jsonDecode(h.pushes.last) as Map<String, dynamic>;
    // Items whose newest missed box is made up, in display order: what the widget must show green.
    Future<List<String>> made(PrayerModule m) async {
      final c = await m.repo.latestMissedMade(m.id, m.qadaItems(m.settings));
      return [
        for (final i in m.items(m.settings))
          if (c[i] == true) i,
      ];
    }

    // As main()'s first frame / a resume would: pumpApp itself never runs the chain.
    Future<void> runChain(WidgetTester t) async {
      await AppScope.of(t.element(find.byType(App))).start.run();
      await t.pumpAndSettle();
    }

    Finder nav(IconData i) => find.descendant(
      of: find.byType(NavigationBar),
      matching: find.byIcon(i),
    );

    // D5.1, D4, ADR-017: the start chain registers the callback, then pushes.
    testWidgets('S1 start chain: register first, then a push', (t) async {
      final h = FakeWidgetHost();
      final (m, _) = await pumpApp(t, homeWidget: h);
      await runChain(t);
      expect(h.calls.first, 'register');
      expect(h.calls, contains('push'));
      expect(h.calls.indexOf('register'), lessThan(h.calls.indexOf('push')));
      expect(last(h)['day'], '2026-12-01');
      expect(madeIds(last(h)), await made(m));
    });

    // PLAN-008 D2, D4: before setup the chain is a no-op, so nothing is registered or pushed.
    testWidgets('S1 before setup: nothing registered or pushed', (t) async {
      final h = FakeWidgetHost();
      await pumpApp(t, prefs: {'setupDone': false}, homeWidget: h);
      await runChain(t);
      expect(h.calls, isEmpty);
      expect(h.pushes, isEmpty);
    });

    // FR-015, D5.2: Today ada tick/untick pushes fresh `done`.
    testWidgets('S2 Today tick and untick push asr done', (t) async {
      final h = FakeWidgetHost();
      await pumpApp(t, homeWidget: h);
      await runChain(t);
      expect(byId(last(h)['items'], 'asr')['done'], isFalse);
      var n = h.pushes.length;
      await tap(
        t,
        find.descendant(of: key('ada-asr'), matching: find.byType(InkResponse)),
      );
      expect(h.pushes.length, greaterThan(n));
      expect(byId(last(h)['items'], 'asr')['done'], isTrue);
      n = h.pushes.length;
      await tap(
        t,
        find.descendant(of: key('ada-asr'), matching: find.byType(InkResponse)),
      );
      expect(h.pushes.length, greaterThan(n));
      expect(byId(last(h)['items'], 'asr')['done'], isFalse);
    });

    // FR-015, FR-005, D5.2: qada fill/undo push fresh made flags (no counts).
    testWidgets('S2 Today qada fill and undo push the made flag', (t) async {
      final h = FakeWidgetHost();
      final (m, repo) = await pumpApp(
        t,
        prefs: {'lastChecked.prayer': '2026-11-30'},
        seed: (m, r) => r.set('prayer', 'fajr', '2026-11-29', BoxState.owed),
        homeWidget: h,
      );
      await runChain(t);
      expect(madeIds(last(h)), isNot(contains('fajr')));
      expect(madeIds(last(h)), await made(m));
      await tap(t, key('qada-fajr'));
      expect((await repo.owedCounts('prayer', ['fajr']))['fajr'], 0);
      expect(madeIds(last(h)), contains('fajr'));
      expect(madeIds(last(h)), await made(m));
      await t.longPress(key('qada-fajr'));
      await t.pumpAndSettle();
      expect((await repo.owedCounts('prayer', ['fajr']))['fajr'], 1);
      expect(madeIds(last(h)), isNot(contains('fajr')));
    });

    // FR-015, D5.2 boundary: a qada tap with 0 owed writes nothing; every slot stays grey.
    testWidgets('S2 qada tap with 0 owed: every slot grey', (t) async {
      final h = FakeWidgetHost();
      final (_, repo) = await pumpApp(t, homeWidget: h);
      await runChain(t);
      expect(madeIds(last(h)), isEmpty);
      await tap(t, key('qada-dhuhr'));
      expect(madeIds(last(h)), isEmpty);
      expect(await repo.db.query('qada_log'), isEmpty);
    });

    // FR-006.3, D5.3: Settings Witr off pushes data without witr in items or qada.
    testWidgets('S3 Settings Witr off: no witr pushed', (t) async {
      final h = FakeWidgetHost();
      final (m, _) = await pumpApp(t, homeWidget: h);
      await runChain(t);
      expect(ids(last(h)['items']), contains('witr'));
      await tap(t, nav(Icons.settings));
      final n = h.pushes.length;
      await tap(t, key('set-witr'));
      expect(m.settings.witr, isFalse);
      expect(h.pushes.length, greaterThan(n));
      expect(ids(last(h)['items']), isNot(contains('witr')));
      expect(ids(last(h)['qada']), isNot(contains('witr')));
      expect(ids(last(h)['qada']), fardPrayers);
    });

    // FR-006.3, D5.3: Settings Qiyam off pushes items without qiyam (qada never had it).
    testWidgets('S3 Settings Qiyam off: no qiyam pushed', (t) async {
      final h = FakeWidgetHost();
      final (m, _) = await pumpApp(t, homeWidget: h);
      await runChain(t);
      expect(ids(last(h)['items']), contains('qiyam'));
      await tap(t, nav(Icons.settings));
      final n = h.pushes.length;
      await tap(t, key('set-qiyam'));
      expect(m.settings.qiyam, isFalse);
      expect(h.pushes.length, greaterThan(n));
      expect(ids(last(h)['items']), isNot(contains('qiyam')));
    });

    // FR-018, D3, D5.1: Settings language Russian re-runs the chain; the push is in Russian.
    testWidgets('S4 Settings language Russian: Russian push', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(800, 2400); // the Settings list is lazy
      addTearDown(t.view.reset);
      final h = FakeWidgetHost();
      final (m, _) = await pumpApp(t, homeWidget: h);
      await runChain(t);
      expect(byId(last(h)['items'], 'fajr')['name'], 'Fajr');
      await tap(t, nav(Icons.settings));
      final n = h.pushes.length;
      await tap(t, key('set-language'));
      await tap(t, key('lang-ru'));
      expect(m.settings.locale, 'ru');
      expect(h.pushes.length, greaterThan(n));
      expect(byId(last(h)['items'], 'fajr')['name'], 'Фаджр');
      expect(byId(last(h)['qada'], 'fajr')['name'], 'Фаджр');
      expect(last(h)['qadaTitle'], 'Намазы каза');
    });

    // FR-012.4, D5.4: closing the History edit sheet re-syncs; Fajr made up turns green.
    testWidgets('S5 History edit owed Fajr -> made up: Fajr green', (
      t,
    ) async {
      final h = FakeWidgetHost();
      final (m, repo) = await pumpApp(
        t,
        prefs: {'lastChecked.prayer': '2026-11-30'},
        seed: (m, r) => r.set('prayer', 'fajr', '2026-11-30', BoxState.owed),
        homeWidget: h,
      );
      await runChain(t);
      expect(madeIds(last(h)), isNot(contains('fajr')));
      await tap(t, nav(Icons.grid_view));
      final grid = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is GridPainter,
      );
      final i = DateTime.utc(
        2026,
        11,
        30,
      ).difference(DateTime.utc(2025, 12, 1)).inDays;
      await t.tapAt(
        t.getTopLeft(grid) + Offset((i ~/ 7) * 20.0 + 8, (i % 7) * 20.0 + 8),
      );
      await t.pumpAndSettle();
      expect(find.byType(BottomSheet), findsOneWidget);
      await tap(t, key('edit-fajr'));
      await tap(t, key('state-qada'));
      expect(await repo.get('prayer', 'fajr', '2026-11-30'), BoxState.qada);
      final n = h.pushes.length;
      Navigator.of(t.element(find.byType(BottomSheet))).pop();
      await t.pumpAndSettle();
      expect(h.pushes.length, greaterThan(n));
      expect(madeIds(last(h)), contains('fajr'));
      expect(madeIds(last(h)), await made(m));
    });
  });

  group('T widget tap and fill callback (Step 3, handleTap)', () {
    Uri tick(String item, [String day = '2026-12-01']) =>
        Uri.parse('prayertracker://tick?item=$item&day=$day');
    Uri fill(String item, [String day = '2026-12-01']) =>
        Uri.parse('prayertracker://fill?item=$item&day=$day');

    /// Every row of every history table, to prove a tap wrote nothing.
    Future<List<Object>> snap(PrayerModule m) async => [
      for (final t in ['box', 'qada_log', 'day'])
        await m.repo.db.query(t, orderBy: 'rowid'),
    ];
    Map<String, dynamic> last(FakeWidgetHost h) =>
        jsonDecode(h.pushes.last) as Map<String, dynamic>;
    Future<int> owedFajr(PrayerModule m) async =>
        (await m.repo.owedCounts('prayer', ['fajr']))['fajr'] ?? 0;

    // FR-015.2, US-021 AC-2, D7: tick toggles ada for the current prayer day, then pushes the new state.
    test('T1 tick asr: ada, pushed done; again: open', () async {
      final m = await module({});
      final h = FakeWidgetHost();
      await handleTap(tick('asr'), m, h, at14);
      expect(await m.repo.get('prayer', 'asr', '2026-12-01'), BoxState.ada);
      expect(h.calls, ['push']);
      expect(byId(last(h)['items'], 'asr')['done'], isTrue);
      await handleTap(tick('asr'), m, h, at14);
      expect(
        await m.repo.get('prayer', 'asr', '2026-12-01'),
        BoxState.open,
      ); // today is not closed (ADR-014)
      expect(h.pushes, hasLength(2));
      expect(byId(last(h)['items'], 'asr')['done'], isFalse);
    });

    // FR-015, US-021 (PLAN-010 V5, W-4): two quick taps apply one after the other, so the box toggles twice.
    test('V5 double tick is serialized', () async {
      final m = await module({});
      final h = FakeWidgetHost();
      await Future.wait([
        handleTap(tick('asr'), m, h, at14),
        handleTap(tick('asr'), m, h, at14),
      ]);
      expect(await m.repo.get('prayer', 'asr', '2026-12-01'), BoxState.open);
      expect(h.pushes, hasLength(2));
      expect(
        [
          for (final p in h.pushes)
            byId((jsonDecode(p) as Map)['items'], 'asr')['done'],
        ],
        [true, false],
      );
    });

    // ADR-018, D7: a menstrual box that is ticked becomes ada (same as Today).
    test('T1 tick on a menstrual box: ada', () async {
      final m = await module({});
      await m.repo.set('prayer', 'dhuhr', '2026-12-01', BoxState.menstrual);
      await handleTap(tick('dhuhr'), m, FakeWidgetHost(), at14);
      expect(await m.repo.get('prayer', 'dhuhr', '2026-12-01'), BoxState.ada);
    });

    // FR-006.3, D7 boundary: qiyam (on) and witr (on) can be ticked; only that box is written.
    test('T1 tick qiyam and witr when enabled', () async {
      final m = await module({'witr': true, 'qiyam': true});
      await handleTap(tick('qiyam'), m, FakeWidgetHost(), at14);
      await handleTap(tick('witr'), m, FakeWidgetHost(), at14);
      expect(await m.repo.get('prayer', 'qiyam', '2026-12-01'), BoxState.ada);
      expect(await m.repo.get('prayer', 'witr', '2026-12-01'), BoxState.ada);
      expect(await m.repo.db.query('box'), hasLength(2));
    });

    // NFR-002, FR-015.4, D7: a stale day writes nothing for either date but still pushes.
    test('T2 stale day: no write, still pushes', () async {
      final m = await module({});
      final h = FakeWidgetHost();
      await handleTap(tick('asr', '2026-11-30'), m, h, at14);
      expect(await m.repo.get('prayer', 'asr', '2026-11-30'), isNull);
      expect(await m.repo.get('prayer', 'asr', '2026-12-01'), isNull);
      expect(h.pushes, hasLength(1));
    });

    // NFR-002, D7 boundary: a future day (tomorrow) is not the current prayer day either.
    test('T2 future day: no write, still pushes', () async {
      final m = await module({});
      final h = FakeWidgetHost();
      await handleTap(tick('asr', '2026-12-02'), m, h, at14);
      expect(await m.repo.db.query('box'), isEmpty);
      expect(h.pushes, hasLength(1));
    });

    // FR-003, D7 boundary: before Fajr the prayer day is still yesterday, so day=12-01 toggles 12-01.
    test('T2 before Fajr: day=12-01 toggles 12-01', () async {
      final m = await module({});
      final h = FakeWidgetHost();
      final early = DateTime(2026, 12, 2, 4);
      await handleTap(tick('isha'), m, h, early);
      expect(await m.repo.get('prayer', 'isha', '2026-12-01'), BoxState.ada);
      expect(await m.repo.get('prayer', 'isha', '2026-12-02'), isNull);
      expect(last(h)['day'], '2026-12-01');
      // and the 12-02 tap at 04:00 is stale
      await handleTap(tick('fajr', '2026-12-02'), m, h, early);
      expect(await m.repo.get('prayer', 'fajr', '2026-12-02'), isNull);
    });

    // ADR-011, NFR-002, Security Considerations: invalid or hostile URIs write nothing, never throw, still push.
    group('T3 trust checks', () {
      final bad = <String, Uri?>{
        'null uri': null,
        'wrong scheme': Uri.parse('https://tick?item=asr&day=2026-12-01'),
        'no scheme': Uri.parse('tick?item=asr&day=2026-12-01'),
        'wrong host': Uri.parse(
          'prayertracker://undo?item=fajr&day=2026-12-01',
        ),
        'empty host': Uri.parse('prayertracker:///?item=asr&day=2026-12-01'),
        'tick unknown item': tick('foo'),
        'fill unknown item': fill('foo'),
        'tick witr while off': tick('witr'),
        'tick qiyam while off': tick('qiyam'),
        'fill witr while off': fill('witr'),
        'fill qiyam (never a qada item)': fill('qiyam'),
        'missing item': Uri.parse('prayertracker://tick?day=2026-12-01'),
        'empty item': tick(''),
        'missing day': Uri.parse('prayertracker://tick?item=asr'),
        'fill missing day': Uri.parse('prayertracker://fill?item=fajr'),
        'empty day': tick('asr', ''),
        'garbage day': tick('asr', 'not-a-date'),
        'day with time': tick('asr', '2026-12-01T14:00'),
        'item case differs': tick('ASR'),
        'sql in item (tick)': Uri(
          scheme: 'prayertracker',
          host: 'tick',
          queryParameters: {'item': "asr'--", 'day': '2026-12-01'},
        ),
        'sql in item (fill)': Uri(
          scheme: 'prayertracker',
          host: 'fill',
          queryParameters: {'item': "fajr' OR 1=1", 'day': '2026-12-01'},
        ),
        'sql in day': Uri(
          scheme: 'prayertracker',
          host: 'tick',
          queryParameters: {'item': 'asr', 'day': "2026-12-01' OR '1'='1"},
        ),
        'very long item': tick('a' * 100000),
        'very long day': tick('asr', '2026-12-01${'9' * 100000}'),
        'unicode item': tick('فجر'),
      };
      for (final MapEntry(key: name, value: uri) in bad.entries) {
        test(name, () async {
          // witr owed + qiyam "owed" seeded so a missing item check would fill something.
          final m = await module({
            'witr': false,
            'qiyam': name.contains('qiyam (never'),
          });
          for (final i in ['fajr', 'witr', 'qiyam']) {
            await m.repo.set('prayer', i, '2026-11-30', BoxState.owed);
          }
          final before = await snap(m);
          final h = FakeWidgetHost();
          await expectLater(handleTap(uri, m, h, at14), completes);
          expect(await snap(m), before);
          expect(h.pushes, hasLength(1)); // D7: every post-setup tap re-syncs
        });
      }
    });

    // T4, PLAN-008 D2, D7: before setup neither tick nor fill writes and nothing is pushed.
    test('T4 before setup: no write, no push', () async {
      final m = await module({'setupDone': false});
      await m.repo.set('prayer', 'fajr', '2026-11-30', BoxState.owed);
      final before = await snap(m);
      final h = FakeWidgetHost();
      for (final u in [tick('asr'), fill('fajr'), null]) {
        await expectLater(handleTap(u, m, h, at14), completes);
      }
      expect(await snap(m), before);
      expect(h.calls, isEmpty);
    });

    // Owner (widget toggle): a tap makes the newest missed box qada (logged); older days are untouched.
    test('T5 fill: newest owed -> qada, qada_log row, older owed untouched', () async {
      final m = await module({});
      await m.repo.set('prayer', 'fajr', '2026-11-29', BoxState.owed);
      await m.repo.set('prayer', 'fajr', '2026-11-30', BoxState.owed);
      final h = FakeWidgetHost();
      await handleTap(fill('fajr'), m, h, at14);
      expect(await m.repo.get('prayer', 'fajr', '2026-11-30'), BoxState.qada);
      expect(await m.repo.get('prayer', 'fajr', '2026-11-29'), BoxState.owed);
      final log = await m.repo.db.query('qada_log');
      expect(log, hasLength(1));
      expect(log.single['box_date'], '2026-11-30');
      expect(await owedFajr(m), 1);
      expect(h.pushes, hasLength(1));
      expect(madeIds(last(h)), ['fajr']);
      expect(await m.repo.get('prayer', 'fajr', '2026-12-01'), isNull); // today untouched
    });

    // Owner (widget toggle): the second tap reverts the same box to owed and drops its log; it never walks back.
    test('T5 fill twice toggles back; a third tap fills the same box again', () async {
      final m = await module({});
      await m.repo.set('prayer', 'fajr', '2026-11-29', BoxState.owed);
      await m.repo.set('prayer', 'fajr', '2026-11-30', BoxState.owed);
      final h = FakeWidgetHost();
      await handleTap(fill('fajr'), m, h, at14);
      await handleTap(fill('fajr'), m, h, at14);
      expect(await m.repo.get('prayer', 'fajr', '2026-11-30'), BoxState.owed);
      expect(await m.repo.get('prayer', 'fajr', '2026-11-29'), BoxState.owed);
      expect(await m.repo.db.query('qada_log'), isEmpty);
      expect(await owedFajr(m), 2);
      expect(madeIds(last(h)), isEmpty);
      await handleTap(fill('fajr'), m, h, at14);
      expect(await m.repo.get('prayer', 'fajr', '2026-11-30'), BoxState.qada);
      expect(await m.repo.get('prayer', 'fajr', '2026-11-29'), BoxState.owed);
      expect(h.pushes, hasLength(3));
    });

    // Owner (widget toggle): a box made up in the app (no log) is the newest missed one; a tap reverts it.
    test('T5 tap on a box made up without a log reverts it to owed', () async {
      final m = await module({});
      await m.repo.set('prayer', 'fajr', '2026-11-30', BoxState.qada);
      await handleTap(fill('fajr'), m, FakeWidgetHost(), at14);
      expect(await m.repo.get('prayer', 'fajr', '2026-11-30'), BoxState.owed);
    });

    // Review W-2, ADR-018: a flagged day never turns owed; the toggle skips it and works on the newest unflagged box.
    test('T5 toggle skips menstrual-flagged days', () async {
      final m = await module({});
      await m.repo.set('prayer', 'fajr', '2026-11-29', BoxState.owed);
      await m.repo.set('prayer', 'fajr', '2026-11-30', BoxState.qada);
      await m.repo.setMenstrual('2026-11-30', true);
      final h = FakeWidgetHost();
      await handleTap(fill('fajr'), m, h, at14);
      expect(await m.repo.get('prayer', 'fajr', '2026-11-30'), BoxState.qada);
      expect(await m.repo.get('prayer', 'fajr', '2026-11-29'), BoxState.qada);
      expect(madeIds(last(h)), ['fajr']);
    });

    // FR-005, US-006, D7: Today's long-press undo (undoLastFill) reverses a widget fill.
    test('T5 undoLastFill reverses a widget fill', () async {
      final m = await module({});
      await m.repo.set('prayer', 'fajr', '2026-11-29', BoxState.owed);
      await m.repo.set('prayer', 'fajr', '2026-11-30', BoxState.owed);
      await handleTap(fill('fajr'), m, FakeWidgetHost(), at14);
      expect(await m.repo.undoLastFill('prayer', 'fajr'), isTrue);
      expect(await m.repo.get('prayer', 'fajr', '2026-11-30'), BoxState.owed);
      expect(await m.repo.db.query('qada_log'), isEmpty);
      expect(await owedFajr(m), 2);
    });

    // FR-005, D7: fill with nothing missed at all writes nothing and still pushes.
    test('T5 fill with nothing missed: no write, still pushes', () async {
      final m = await module({});
      final h = FakeWidgetHost();
      await handleTap(fill('fajr'), m, h, at14);
      expect(await snap(m), [[], [], []]);
      expect(h.pushes, hasLength(1));
      expect(madeIds(last(h)), isEmpty);
    });

    // FR-006.3, D7: witr can be filled while Witr is on.
    test('T5 fill witr when on', () async {
      final m = await module({'witr': true});
      await m.repo.set('prayer', 'witr', '2026-11-30', BoxState.owed);
      await handleTap(fill('witr'), m, FakeWidgetHost(), at14);
      expect(await m.repo.get('prayer', 'witr', '2026-11-30'), BoxState.qada);
    });

    // NFR-002, D7: a stale-day fill writes nothing and still pushes.
    test('T5 stale-day fill: no write, still pushes', () async {
      final m = await module({});
      await m.repo.set('prayer', 'fajr', '2026-11-30', BoxState.owed);
      final before = await snap(m);
      final h = FakeWidgetHost();
      await handleTap(fill('fajr', '2026-11-30'), m, h, at14);
      expect(await snap(m), before);
      expect(h.pushes, hasLength(1));
      expect(madeIds(last(h)), isEmpty);
    });

    // OQ-3 A, ADR-006: no runDayCheck in the tap; lastChecked and an unclosed past day stay as they were.
    test('no day check: lastChecked unchanged, 11-30 stays unclosed', () async {
      final m = await module({'lastChecked.prayer': '2026-11-29'});
      await m.repo.set('prayer', 'fajr', '2026-11-28', BoxState.owed);
      final h = FakeWidgetHost();
      await handleTap(tick('asr'), m, h, at14);
      await handleTap(fill('fajr'), m, h, at14);
      expect(m.settings.lastChecked('prayer'), '2026-11-29');
      expect(await m.repo.range('prayer', '2026-11-30', '2026-11-30'), isEmpty);
      expect(await m.repo.get('prayer', 'fajr', '2026-11-28'), BoxState.qada);
      expect(await m.repo.get('prayer', 'asr', '2026-12-01'), BoxState.ada);
      expect(madeIds(last(h)), ['fajr']); // 11-30 not closed until app open, so 11-28 is the newest missed
    });

    // D7, NFR-004: a failing host does not make handleTap throw, and the write still lands.
    test('host throws: write kept, no throw', () async {
      final m = await module({});
      final h = FakeWidgetHost(error: StateError('x'));
      await expectLater(handleTap(tick('asr'), m, h, at14), completes);
      expect(await m.repo.get('prayer', 'asr', '2026-12-01'), BoxState.ada);
    });
  });
}
