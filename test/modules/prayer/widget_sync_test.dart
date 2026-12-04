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

// PLAN-009 Step 1 W1-W7: widgetData JSON (D1, owner OQ-4: qada = {id,name}), syncWidget gate/seam (D4).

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

    // US-021 AC-1, D1: `at` = cached start time in epoch ms; witr has none, qiyam = lastThird.
    test('at is the cached time in ms, witr null, qiyam lastThird', () {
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
        day1.lastThird.millisecondsSinceEpoch,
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
    });

    // NFR-004 AC-7, owner OQ-4: exact key sets; qada items are {id,name} only (no count, no label).
    test('privacy: exact key sets', () {
      expect(j.keys.toSet(), {
        'day',
        'date',
        'until',
        'items',
        'next',
        'qada',
        'total',
      });
      for (final i in [...list(j['items']), ...list(j['next']['items'])]) {
        expect(i.keys.toSet(), {'id', 'name', 'at', 'done', 'label'});
      }
      expect((j['next'] as Map).keys.toSet(), {'day', 'date', 'items'});
      expect(list(j['qada']), isNotEmpty);
      for (final q in list(j['qada'])) {
        expect(q.keys.toSet(), {'id', 'name'});
      }
    });

    // NFR-004 AC-7, ADR-018: no menstruation, raw box state or owed dates in the JSON.
    test('privacy: no menstrual flag, states or owed dates', () {
      expect(raw, isNot(contains('menstrual')));
      expect(raw, isNot(contains('owed')));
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
    // FR-018: Russian names and total.
    test('ru: names and total', () async {
      final m = await module({});
      await m.repo.set('prayer', 'fajr', '2026-11-30', BoxState.owed);
      final j = await data(m, l: lookupAppLocalizations(const Locale('ru')));
      expect(byId(j['items'], 'fajr')['name'], 'Фаджр');
      expect(byId(j['qada'], 'fajr')['name'], 'Фаджр');
      expect(j['total'], 'Остаток каза: 1');
      expect(j['date'], contains('декабря'));
    });

    // FR-018, D3: uz names, label, total, and the ARB (new-alphabet) date.
    test('uz: names, label, total and date', () async {
      final m = await module({});
      await m.repo.set('prayer', 'asr', '2026-12-01', BoxState.ada);
      await m.repo.set('prayer', 'fajr', '2026-11-30', BoxState.owed);
      final l = lookupAppLocalizations(const Locale('uz'));
      final j = await data(m, l: l);
      expect(byId(j['items'], 'fajr')['name'], 'Bomdod');
      expect(byId(j['items'], 'asr')['label'], 'Asr: Vaqtida');
      expect(j['total'], 'Qolgan qazo: 1');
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
    test('Witr on, Qiyam on: fard + witr, no qiyam, total 4', () async {
      final j = await data(await seeded({'witr': true, 'qiyam': true}));
      expect(ids(j['qada']), [...fardPrayers, 'witr']);
      expect(byId(j['qada'], 'fajr')['name'], 'Fajr');
      expect(j['total'], 'Qada left: 4');
    });

    // FR-006.3, D1: Witr off -> no witr slot and its owed box is not in the total (same as Today).
    test('Witr off: no witr slot, total excludes witr', () async {
      final j = await data(await seeded({'witr': false}));
      expect(ids(j['qada']), fardPrayers);
      expect(j['total'], 'Qada left: 3');
    });

    // D1 boundary: nothing owed -> total 0, slots still listed.
    test('nothing owed: total is 0', () async {
      final j = await data(await module({}));
      expect(ids(j['qada']), [...fardPrayers, 'witr']);
      expect(j['total'], 'Qada left: 0');
    });

    // FR-005, D1: a fill (owed -> qada) lowers the total; it is not counted as owed.
    test('a fill lowers the total', () async {
      final m = await seeded({});
      await m.repo.fillLatestOwed('prayer', 'fajr');
      expect((await data(m))['total'], 'Qada left: 3');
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
    // "Qada left: N" -> N (en).
    int left(FakeWidgetHost h) =>
        int.parse((last(h)['total'] as String).replaceFirst('Qada left: ', ''));
    Future<int> owed(PrayerModule m) async => (await m.repo.owedCounts(
      m.id,
      m.qadaItems(m.settings),
    )).values.fold<int>(0, (a, b) => a + b);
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
      expect(left(h), await owed(m));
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

    // FR-015, FR-005, D5.2, owner OQ-4: qada fill/undo push a fresh `total` (no per-prayer count).
    testWidgets('S2 Today qada fill and undo push the total', (t) async {
      final h = FakeWidgetHost();
      final (m, repo) = await pumpApp(
        t,
        prefs: {'lastChecked.prayer': '2026-11-30'},
        seed: (m, r) => r.set('prayer', 'fajr', '2026-11-29', BoxState.owed),
        homeWidget: h,
      );
      await runChain(t);
      final before = left(h);
      expect(before, await owed(m));
      expect(before, greaterThanOrEqualTo(1));
      await tap(t, key('qada-fajr'));
      expect((await repo.owedCounts('prayer', ['fajr']))['fajr'], 0);
      expect(left(h), before - 1);
      expect(left(h), await owed(m));
      await t.longPress(key('qada-fajr'));
      await t.pumpAndSettle();
      expect((await repo.owedCounts('prayer', ['fajr']))['fajr'], 1);
      expect(left(h), before);
    });

    // FR-015, D5.2 boundary: a qada tap with 0 owed writes nothing; the pushed total stays 0.
    testWidgets('S2 qada tap with 0 owed: total stays 0', (t) async {
      final h = FakeWidgetHost();
      final (_, repo) = await pumpApp(t, homeWidget: h);
      await runChain(t);
      expect(last(h)['total'], 'Qada left: 0');
      await tap(t, key('qada-dhuhr'));
      expect(last(h)['total'], 'Qada left: 0');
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
      expect(last(h)['total'], startsWith('Остаток каза: '));
    });

    // FR-012.4, D5.4, owner OQ-4: closing the History edit sheet re-syncs with a lower total.
    testWidgets('S5 History edit owed Fajr -> on time: lower total', (t) async {
      final h = FakeWidgetHost();
      final (m, repo) = await pumpApp(
        t,
        prefs: {'lastChecked.prayer': '2026-11-30'},
        seed: (m, r) => r.set('prayer', 'fajr', '2026-11-30', BoxState.owed),
        homeWidget: h,
      );
      await runChain(t);
      final before = left(h);
      expect(before, greaterThanOrEqualTo(1));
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
      await tap(t, key('state-ada'));
      expect(await repo.get('prayer', 'fajr', '2026-11-30'), BoxState.ada);
      final n = h.pushes.length;
      Navigator.of(t.element(find.byType(BottomSheet))).pop();
      await t.pumpAndSettle();
      expect(h.pushes.length, greaterThan(n));
      expect(left(h), before - 1);
      expect(left(h), await owed(m));
    });
  });
}
