import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prayer_tracker/core/app_scope.dart';
import 'package:prayer_tracker/core/box_repo.dart';
import 'package:prayer_tracker/core/dates.dart';
import 'package:prayer_tracker/core/settings.dart';
import 'package:prayer_tracker/modules.dart';
import 'package:prayer_tracker/modules/prayer/prayer_module.dart';
import 'package:prayer_tracker/modules/prayer/prayer_ui.dart';
import 'package:prayer_tracker/modules/prayer/reminders.dart';
import 'package:prayer_tracker/modules/prayer/times.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/db.dart';
import '../../helpers/pump.dart';

// PLAN-007 R1-R3, S1-S8, P1-P6, W1: reminderPlan, scheduleReminders, askOnce over FakeNotifications.

/// Fixture day: fajr 05:40, sunrise 07:00, dhuhr 12:10, asr 15:00, maghrib 17:00, isha 18:30, lastThird 03:00 next day.
DayTimes dt(String date, {DateTime? isha}) {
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
    isha ?? at(18, 30),
    at(3, 0, 1),
  );
}

/// A cache-only TimesLookup over [days].
TimesLookup lookup(List<DayTimes> days) {
  final m = {for (final d in days) d.date: d};
  return (date) async => m[date];
}

Future<DayTimes?> noTimes(String _) async => null;

/// Reminder id per PLAN-007 D4: yyyyMMdd * 10 + index (12-01 fajr -> 202612010).
const kIdScale = 10;
int rid(String date, int index) =>
    int.parse(date.replaceAll('-', '')) * kIdScale + index;
int dateOf(int id) => id ~/ kIdScale;

final twoDays = lookup([dt('2026-12-01'), dt('2026-12-02')]);
final at13 = DateTime(2026, 12, 1, 13);
const afterNoonItems = [
  'asr',
  'maghrib',
  'isha',
  'fajr',
  'dhuhr',
  'asr',
  'maghrib',
  'isha',
];
final afterNoonIds = [
  for (final i in [2, 3, 4]) rid('2026-12-01', i),
  for (var i = 0; i < 5; i++) rid('2026-12-02', i),
];

/// The asked-flag is preset so call lists hold only cancel/schedule (asking is P1-P6).
const asked = <String, Object>{'locale': 'en', 'remindersAsked': true};

Future<Settings> settings(Map<String, Object> prefs) async {
  SharedPreferences.setMockInitialValues(prefs);
  return Settings(await SharedPreferences.getInstance());
}

List<String> captureLogs() {
  final logs = <String>[];
  final orig = debugPrint;
  debugPrint = (m, {wrapWidth}) => logs.add(m ?? '');
  addTearDown(() => debugPrint = orig);
  return logs;
}

void main() {
  setUpAll(useFfi);

  group('reminderPlan', () {
    // FR-010.1 AC-1, FR-010.2 AC-1, US-014 AC-1: the five fard per day from the cache, future only, no witr/qiyam.
    test('R1 five fard per day, in order, only after now', () {
      final days = [dt('2026-12-01'), dt('2026-12-02')];
      final plan = reminderPlan(days, at13);
      expect(plan.map((e) => e.item).toList(), afterNoonItems);
      final byDate = {for (final d in days) d.date: d};
      for (final e in plan) {
        final n = '${dateOf(e.id)}';
        final date =
            '${n.substring(0, 4)}-${n.substring(4, 6)}-${n.substring(6)}';
        expect(e.at, byDate[date]!.of(e.item), reason: '${e.id}');
      }
      expect(
        plan.map((e) => e.item),
        everyElement(isIn(fardPrayers)),
      ); // never witr or qiyam
      // Boundary: now before every time -> all 10.
      expect(reminderPlan(days, DateTime(2026, 11, 30, 12)).length, 10);
    });

    // CS-009 / PLAN-007 D4: id = yyyyMMdd * 10 + fard index; unique and within 32 bits.
    test('R2 ids', () {
      final plan = reminderPlan([
        dt('2026-12-01'),
        dt('2026-12-02'),
      ], DateTime(2026, 11, 30, 12));
      final ids = plan.map((e) => e.id).toList();
      expect(ids.first, 202612010);
      expect(ids[4], 202612014);
      expect(ids[5], 202612020);
      expect(ids.toSet().length, ids.length);
      expect(ids, everyElement(lessThan(1 << 31)));
      // Boundary: the largest date still fits 32 bits.
      final far = reminderPlan([dt('9999-12-31')], DateTime(9999, 12, 30));
      expect(far.last.id, 999912314);
      expect(far.last.id, lessThan(1 << 31));
    });

    // FR-010.4 AC-1: no cached days -> nothing; a time equal to now is not in the future.
    test('R3 empty input and strictly-after boundary', () {
      expect(reminderPlan([], at13), isEmpty);
      final plan = reminderPlan([dt('2026-12-01')], DateTime(2026, 12, 1, 15));
      expect(plan.map((e) => e.item).toList(), ['maghrib', 'isha']);
      expect(
        reminderPlan([dt('2026-12-01')], DateTime(2026, 12, 1, 18, 30)),
        isEmpty,
      );
    });
  });

  group('scheduleReminders', () {
    // US-014 AC-1, US-014 AC-4 / NFR-010 AC-1 (exact), NFR-004 (prayer name only on the lock screen); idempotent.
    test('S1 schedules 8 exact reminders with en text, idempotent', () async {
      final s = await settings(asked);
      final n = FakeNotifications();
      await scheduleReminders(s, twoDays, n, at13);
      expect(n.calls.first, 'cancel');
      expect(n.calls, ['cancel', for (var i = 0; i < 8; i++) 'schedule']);
      expect(n.scheduled.length, 8);
      expect(n.scheduled.map((e) => e.id).toList(), afterNoonIds);
      expect(n.scheduled.map((e) => e.exact), everyElement(isTrue));
      expect(n.scheduled.map((e) => e.title).toList(), [
        'Asr',
        'Maghrib',
        'Isha',
        'Fajr',
        'Dhuhr',
        'Asr',
        'Maghrib',
        'Isha',
      ]);
      expect(n.scheduled.first.at, DateTime(2026, 12, 1, 15));
      expect(n.scheduled.last.at, DateTime(2026, 12, 2, 18, 30));
      expect(
        n.scheduled.map((e) => e.body),
        everyElement('Prayer time has started'),
      );
      expect(
        n.scheduled.map((e) => e.channel),
        everyElement('Prayer reminders'),
      );
      for (final e in n.scheduled) {
        expect(e.title, isNot(matches(RegExp(r'\d'))), reason: e.title);
        expect(e.body, isNot(matches(RegExp(r'\d'))), reason: e.body);
      }
      // Second run: cancel first, then the same 8 ids (no duplicates).
      await scheduleReminders(s, twoDays, n, at13);
      expect(n.calls.sublist(9).first, 'cancel');
      expect(n.scheduled.map((e) => e.id).toList(), afterNoonIds);
    });

    // FR-010.3 AC-1, US-014 AC-2, NFR-010 AC-5: reminders off -> everything cancelled, nothing scheduled.
    test('S2 reminders off cancels and schedules nothing', () async {
      final s = await settings({...asked, 'reminders': false});
      final n = FakeNotifications();
      await scheduleReminders(s, twoDays, n, at13);
      expect(n.calls, ['cancel']);
      expect(n.scheduled, isEmpty);
    });

    // FR-010.4 AC-1, US-014 AC-5, NFR-003 AC-3: no cached times -> zero reminders, no crash.
    test('S3 empty cache schedules nothing', () async {
      final s = await settings(asked);
      final n = FakeNotifications();
      await expectLater(scheduleReminders(s, noTimes, n, at13), completes);
      expect(n.calls, ['cancel']);
      expect(n.scheduled, isEmpty);
      // Boundary: cached times all in the past -> also nothing.
      await scheduleReminders(
        s,
        lookup([dt('2026-12-01')]),
        n,
        DateTime(2026, 12, 1, 23),
      );
      expect(n.calls, ['cancel', 'cancel']);
      expect(n.scheduled, isEmpty);
    });

    // NFR-010 AC-2, US-014 AC-4: exact alarms not allowed -> inexact fallback, still scheduled.
    test('S4 inexact fallback', () async {
      final s = await settings(asked);
      final n = FakeNotifications(exact: false);
      await scheduleReminders(s, twoDays, n, at13);
      expect(n.scheduled.length, 8);
      expect(n.scheduled.map((e) => e.exact), everyElement(isFalse));
    });

    // FR-018: notification text follows Settings.locale.
    test('S5 uz and ru text from Settings.locale', () async {
      final uz = await settings({...asked, 'locale': 'uz'});
      final n = FakeNotifications();
      await scheduleReminders(uz, twoDays, n, at13);
      final fajr = n.scheduled.firstWhere((e) => e.id == rid('2026-12-02', 0));
      expect(fajr.title, 'Bomdod');
      expect(fajr.body, 'Namoz vaqti kirdi');
      expect(fajr.channel, 'Namoz eslatmalari');
      final ru = await settings({...asked, 'locale': 'ru'});
      await scheduleReminders(ru, twoDays, n, at13);
      final r = n.scheduled.firstWhere((e) => e.id == rid('2026-12-02', 0));
      expect(r.title, 'Фаджр');
      expect(r.body, 'Наступило время намаза');
      expect(r.channel, 'Напоминания о намазе');
    });

    // FR-018, PLAN-007 D6: without Settings.locale the first supported phone language is used, else en.
    testWidgets('S6 phone language fallback', (t) async {
      addTearDown(t.platformDispatcher.clearLocalesTestValue);
      Future<String> fajrTitle(List<Locale> phone) async {
        t.platformDispatcher.localesTestValue = phone;
        final s = await settings({'remindersAsked': true});
        final n = FakeNotifications();
        await scheduleReminders(s, twoDays, n, at13);
        return n.scheduled
            .firstWhere((e) => e.id == rid('2026-12-02', 0))
            .title;
      }

      expect(await fajrTitle([const Locale('ru')]), 'Фаджр');
      expect(
        await fajrTitle([const Locale('de'), const Locale('uz')]),
        'Bomdod',
      );
      expect(await fajrTitle([const Locale('de')]), 'Fajr');
    });

    // CS-009 errors, NFR-004: a plugin failure never throws and logs only the error type.
    test('S7 failure is swallowed and logs no private data', () async {
      final logs = captureLogs();
      final s = await settings(asked);
      final n = FakeNotifications(error: StateError('secret 2026-12-01'));
      await expectLater(scheduleReminders(s, twoDays, n, at13), completes);
      expect(n.scheduled, isEmpty);
      expect(logs.join('\n'), contains('StateError'));
      for (final secret in ['secret', '2026-12-01']) {
        expect(logs.join('\n'), isNot(contains(secret)), reason: secret);
      }
    });

    // NFR-010 AC-3 (kReminderDays horizon), PLAN-003 D4 (after-midnight Isha stored on the previous date).
    test('S8 7-day horizon and yesterday\'s after-midnight Isha', () async {
      expect(kReminderDays, 7);
      final s = await settings(asked);
      final n = FakeNotifications();
      final days = [
        dt('2026-12-01', isha: DateTime(2026, 12, 2, 0, 30)),
        for (var i = 2; i <= 10; i++) dt('2026-12-${'$i'.padLeft(2, '0')}'),
      ];
      await scheduleReminders(s, lookup(days), n, DateTime(2026, 12, 2, 0, 10));
      final isha = n.scheduled
          .where((e) => e.id == rid('2026-12-01', 4))
          .toList();
      expect(isha.length, 1);
      expect(isha.single.at, DateTime(2026, 12, 2, 0, 30));
      expect(isha.single.title, 'Isha');
      expect(n.scheduled.length, 36); // 1 + 7 * 5
      final dates = n.scheduled.map((e) => dateOf(e.id)).toSet();
      expect(dates.reduce((a, b) => a > b ? a : b), 20261208);
      expect(dates, isNot(contains(20261209)));
      expect(dates, isNot(contains(20261210)));
    });

    // FR-010.4, NFR-003 AC-3: the horizon schedules what exists when fewer days are cached.
    test('S8 boundary: fewer cached days schedule what exists', () async {
      final s = await settings(asked);
      final n = FakeNotifications();
      await scheduleReminders(
        s,
        lookup([dt('2026-12-03')]),
        n,
        DateTime(2026, 12, 2, 0, 10),
      );
      expect(n.scheduled.map((e) => dateOf(e.id)).toSet(), {20261203});
      expect(n.scheduled.length, 5);
    });
  });

  group('askOnce', () {
    // Owner OQ-2 / D11, NFR-010 AC-1, US-014 AC-4: first run with reminders on and times asks once, before scheduling.
    test('P1 asks once on the first run with times', () async {
      final s = await settings({'locale': 'en'});
      final n = FakeNotifications();
      await scheduleReminders(s, twoDays, n, at13);
      expect(n.calls.take(4).toList(), [
        'cancel',
        'askNotif',
        'askExact',
        'schedule',
      ]);
      expect(n.scheduled.length, 8);
      expect(s.remindersAsked, isTrue);
      final first = n.calls.length;
      await scheduleReminders(s, twoDays, n, at13);
      final second = n.calls.sublist(first);
      expect(second, isNot(contains('askNotif')));
      expect(second, isNot(contains('askExact')));
      expect(n.scheduled.length, 8);
    });

    // NFR-003 AC-3, D11: no times -> no ask, flag untouched; a later run with times asks.
    test('P2 not asked without times', () async {
      final s = await settings({'locale': 'en'});
      final n = FakeNotifications();
      await scheduleReminders(s, noTimes, n, at13);
      expect(n.calls, ['cancel']);
      expect(s.remindersAsked, isFalse);
      // Boundary: times cached but all past -> still not asked.
      await scheduleReminders(
        s,
        lookup([dt('2026-12-01')]),
        n,
        DateTime(2026, 12, 1, 23),
      );
      expect(n.calls, ['cancel', 'cancel']);
      expect(s.remindersAsked, isFalse);
      await scheduleReminders(s, twoDays, n, at13);
      expect(n.calls, contains('askNotif'));
      expect(s.remindersAsked, isTrue);
    });

    // FR-010.3 AC-1, D11: reminders off -> never asked.
    test('P3 not asked when reminders are off', () async {
      final s = await settings({'locale': 'en', 'reminders': false});
      final n = FakeNotifications();
      await scheduleReminders(s, twoDays, n, at13);
      expect(n.calls, ['cancel']);
      expect(s.remindersAsked, isFalse);
    });

    // D11, NFR-010 AC-2: denial never blocks scheduling; exact asked only after notifications granted; answer used now.
    test('P4 denial and the answer used in the same run', () async {
      final s1 = await settings({'locale': 'en'});
      final denied = FakeNotifications(grantNotif: false);
      await expectLater(
        scheduleReminders(s1, twoDays, denied, at13),
        completes,
      );
      expect(denied.calls, contains('askNotif'));
      expect(denied.calls, isNot(contains('askExact')));
      expect(denied.scheduled.length, 8);
      expect(s1.remindersAsked, isTrue);

      final s2 = await settings({'locale': 'en'});
      final noExact = FakeNotifications(exact: false, grantExact: false);
      await scheduleReminders(s2, twoDays, noExact, at13);
      expect(noExact.calls, containsAllInOrder(['askNotif', 'askExact']));
      expect(noExact.scheduled.length, 8);
      expect(noExact.scheduled.map((e) => e.exact), everyElement(isFalse));

      final s3 = await settings({'locale': 'en'});
      final granted = FakeNotifications(exact: false, grantExact: true);
      await scheduleReminders(s3, twoDays, granted, at13);
      expect(granted.calls, containsAllInOrder(['askNotif', 'askExact']));
      expect(granted.scheduled.length, 8);
      expect(granted.scheduled.map((e) => e.exact), everyElement(isTrue));
    });

    // D11, NFR-004: a failing request (e.g. one already in progress) is absorbed; scheduling continues; type-only log.
    test('P5 request failure is absorbed', () async {
      final logs = captureLogs();
      final s = await settings({'locale': 'en'});
      final n = FakeNotifications(
        askError: PlatformException(code: 'permissionRequestInProgress'),
      );
      await expectLater(scheduleReminders(s, twoDays, n, at13), completes);
      expect(n.scheduled.length, 8);
      expect(n.calls, isNot(contains('askExact')));
      expect(s.remindersAsked, isTrue);
      expect(logs.join('\n'), contains('PlatformException'));
      expect(logs.join('\n'), isNot(contains('permissionRequestInProgress')));
    });

    // CS-004 / FR-014: remindersAsked persists under its key; a preset flag means nothing is asked.
    test('P6 the asked flag is persisted', () async {
      final s = await settings({'locale': 'en'});
      expect(s.remindersAsked, isFalse); // default
      await scheduleReminders(s, twoDays, FakeNotifications(), at13);
      final p = await SharedPreferences.getInstance();
      expect(p.getBool('remindersAsked'), isTrue);
      expect(Settings(p).remindersAsked, isTrue);

      final again = await settings({'locale': 'en', 'remindersAsked': true});
      final n = FakeNotifications();
      await scheduleReminders(again, twoDays, n, at13);
      expect(n.calls, isNot(contains('askNotif')));
      expect(n.calls, isNot(contains('askExact')));
      expect(n.scheduled.length, 8);
    });

    // D11 (public for Task 9): askOnce alone asks once, sets the flag, and never throws.
    test('P6 askOnce directly', () async {
      final s = await settings({});
      final n = FakeNotifications();
      await askOnce(s, n);
      expect(n.calls, ['askNotif', 'askExact']);
      expect(s.remindersAsked, isTrue);
      await askOnce(s, n);
      expect(n.calls, ['askNotif', 'askExact']);

      final logs = captureLogs();
      final s2 = await settings({});
      final failing = FakeNotifications(askError: StateError('secret'));
      await expectLater(askOnce(s2, failing), completes);
      expect(
        s2.remindersAsked,
        isTrue,
      ); // set before the request: a failure never loops
      expect(logs.join('\n'), isNot(contains('secret')));
    });
  });

  // US-014 AC-3, NFR-010 AC-4, ADR-017: the start chain reschedules on start and on resume, after times.refresh.
  test('W1 start and resume reschedule from the times cache', () async {
    final s = await settings({...asked, 'setupDone': true});
    final db = await memDb(moduleMigrations);
    addTearDown(db.close);
    final d = dt('2026-12-01');
    await db.insert('times', {
      'date': d.date,
      'fajr': d.fajr.toIso8601String(),
      'sunrise': d.sunrise.toIso8601String(),
      'dhuhr': d.dhuhr.toIso8601String(),
      'asr': d.asr.toIso8601String(),
      'maghrib': d.maghrib.toIso8601String(),
      'isha': d.isha.toIso8601String(),
      'lastthird': d.lastThird.toIso8601String(),
    });
    final repo = BoxRepo(db);
    final times = TimesRepo(
      db,
      MockClient((_) async => http.Response('', 500)),
      s,
    );
    DateTime clock() => DateTime(2026, 12, 1, 14);
    final n = FakeNotifications();
    final ui = PrayerModuleUi(
      PrayerModule(repo, s, times.forDate),
      times,
      clock: clock,
      notifications: n,
    );
    final w = StartWork(repo, s, [ui], clock: clock);
    await w.run();
    expect(n.calls, ['cancel', 'schedule', 'schedule', 'schedule']);
    expect(n.scheduled.map((e) => e.id).toList(), [
      for (final i in [2, 3, 4]) rid('2026-12-01', i),
    ]);
    expect(n.scheduled.map((e) => e.at).toList(), [d.asr, d.maghrib, d.isha]);

    final done = Completer<void>();
    w.addListener(() {
      if (!done.isCompleted) done.complete();
    });
    w.didChangeAppLifecycleState(AppLifecycleState.resumed);
    await done.future;
    expect(n.calls.sublist(4), ['cancel', 'schedule', 'schedule', 'schedule']);
    expect(n.scheduled.map((e) => e.id).toList(), [
      for (final i in [2, 3, 4]) rid('2026-12-01', i),
    ]);
  });

  // D11 / review W-3: the asked flag is saved before the system prompt opens, so a kill mid-prompt never re-asks.
  test('P7 flag is saved before asking', () async {
    final s = await settings({'locale': 'en'});
    bool? seen;
    await askOnce(s, _SpyAsk(() => seen = s.remindersAsked));
    expect(seen, isTrue);
  });
}

class _SpyAsk extends FakeNotifications {
  _SpyAsk(this.onAsk);
  final void Function() onAsk;

  @override
  Future<bool> requestNotifications() {
    onAsk();
    return super.requestNotifications();
  }
}
