import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:prayer_tracker/core/app_scope.dart';
import 'package:prayer_tracker/core/box.dart';
import 'package:prayer_tracker/core/box_repo.dart';
import 'package:prayer_tracker/core/settings.dart';
import 'package:prayer_tracker/modules.dart';
import 'package:prayer_tracker/modules/prayer/prayer_module.dart';
import 'package:prayer_tracker/modules/prayer/prayer_ui.dart';
import 'package:prayer_tracker/modules/prayer/times.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import '../../helpers/db.dart';
import '../../helpers/pump.dart';

final fixture = File('test/fixtures/aladhan_month.json').readAsStringSync();

int daysIn(int y, int m) => DateTime(y, m + 1, 0).day;

String dmy(int y, int m, int d) =>
    '${d.toString().padLeft(2, '0')}-${m.toString().padLeft(2, '0')}-${y.toString().padLeft(4, '0')}';

/// An Aladhan month body built from the fixture's day-1 timings. `patch[day]` overrides timings keys,
/// `'date'` overrides `gregorian.date`, and a null value removes the key.
String monthBody(
  int y,
  int m, {
  String fajr = '06:01 (+05)',
  int? days,
  Map<int, Map<String, dynamic>> patch = const {},
}) {
  final base = ((jsonDecode(fixture) as Map)['data'] as List).first as Map;
  final data = [
    for (var d = 1; d <= (days ?? daysIn(y, m)); d++)
      () {
        final timings = Map<String, dynamic>.from(base['timings'] as Map)..['Fajr'] = fajr;
        var date = dmy(y, m, d);
        for (final e in (patch[d] ?? const <String, dynamic>{}).entries) {
          if (e.key == 'date') {
            date = e.value as String;
          } else if (e.value == null) {
            timings.remove(e.key);
          } else {
            timings[e.key] = e.value;
          }
        }
        return {
          'timings': timings,
          'date': {
            'readable': date,
            'gregorian': {'date': date},
            'hijri': {'date': '01-01-1448'},
          },
          'meta': {'timezone': 'Asia/Tashkent'},
        };
      }(),
  ];
  return jsonEncode({'code': 200, 'status': 'OK', 'data': data});
}

http.Response Function(http.Request) ok(String body) =>
    (_) => http.Response(body, 200);

/// Serves a full month for whatever `/YYYY/M` the request path names.
http.Response byPath(http.Request r, {String fajr = '06:01 (+05)'}) {
  final seg = r.url.pathSegments;
  return http.Response(monthBody(int.parse(seg[seg.length - 2]), int.parse(seg.last), fajr: fajr), 200);
}

void main() {
  setUpAll(useFfi);

  late Database db;
  late Settings s;
  late List<Uri> reqs;

  Future<void> prefs(Map<String, Object> v) async {
    SharedPreferences.setMockInitialValues(v);
    s = Settings(await SharedPreferences.getInstance());
  }

  setUp(() async {
    db = await memDb([PrayerModule.migrationSql]);
    await prefs({'lat': 41.2995, 'lng': 69.2401, 'method': 3});
    reqs = <Uri>[];
  });
  tearDown(() => db.close());

  TimesRepo repo(http.Response Function(http.Request) h) => TimesRepo(
    db,
    MockClient((r) async {
      reqs.add(r.url);
      return h(r);
    }),
    s,
  );

  Future<void> sentinel() => db.insert('times', {
    for (final k in ['fajr', 'sunrise', 'dhuhr', 'asr', 'maghrib', 'isha', 'lastthird'])
      k: DateTime(2026, 11, 30, 6).toIso8601String(),
    'date': '2026-11-30',
  });

  Future<List<Object?>> cachedDates() async =>
      (await db.query('times', columns: ['date'], orderBy: 'date')).map((r) => r['date']).toList();

  group('parseMonth', () {
    // FR-009.1 / FR-009.3: an Aladhan month parses into DayTimes; the " (+05)" suffix is dropped.
    test('T1 parses the fixture into local DateTimes', () {
      final days = TimesRepo.parseMonth(fixture);
      expect(days.map((d) => d.date), ['2026-12-01', '2026-12-02']);
      final d = days.first;
      expect(d.fajr, DateTime(2026, 12, 1, 6, 1));
      expect(d.sunrise, DateTime(2026, 12, 1, 7, 30));
      expect(d.dhuhr, DateTime(2026, 12, 1, 12, 21));
      expect(d.asr, DateTime(2026, 12, 1, 14, 57));
      expect(d.maghrib, DateTime(2026, 12, 1, 17, 11));
      expect(d.isha, DateTime(2026, 12, 1, 18, 35));
      expect(days[1].fajr, DateTime(2026, 12, 2, 6, 2));
    });

    // FR-009.5 AC-1: Lastthird before Maghrib is the next morning. Owner: Qiyam = next Fajr - 1 h.
    test('T2 last third wraps to the next day; Qiyam is one hour before the next Fajr', () {
      final d = TimesRepo.parseMonth(fixture).first;
      expect(d.lastThird, DateTime(2026, 12, 2, 2, 52));
      expect(d.of('qiyam'), DateTime(2026, 12, 2, 5, 1)); // fajr 06:01 + 1 day - 1 h
    });

    // PLAN-003 D4: Isha and Lastthird after midnight (high latitude summer) both wrap relative to Maghrib.
    test('T3 Isha and Lastthird past midnight wrap to the next day', () {
      final d = TimesRepo.parseMonth(
        monthBody(
          2026,
          12,
          days: 1,
          patch: {
            1: {'Maghrib': '22:10 (+05)', 'Isha': '00:20 (+01)', 'Lastthird': '01:30'},
          },
        ),
      ).single;
      expect(d.date, '2026-12-01');
      expect(d.maghrib, DateTime(2026, 12, 1, 22, 10));
      expect(d.isha, DateTime(2026, 12, 2, 0, 20));
      expect(d.lastThird, DateTime(2026, 12, 2, 1, 30));
    });

    // PLAN-003 D4 boundary: a time equal to Maghrib does not wrap.
    test('T3b Isha equal to Maghrib stays on the same day', () {
      final d = TimesRepo.parseMonth(
        monthBody(
          2026,
          12,
          days: 1,
          patch: {
            1: {'Maghrib': '17:11', 'Isha': '17:11'},
          },
        ),
      ).single;
      expect(d.isha, DateTime(2026, 12, 1, 17, 11));
    });

    // ADR-008 strict parse / FR-009.7: any malformed value rejects the month with FormatException.
    group('T4 rejects malformed input', () {
      final cases = <String, String>{
        'Fajr 6:01 (+05)': monthBody(2026, 12, days: 1, fajr: '6:01 (+05)'),
        'Fajr 25:00': monthBody(2026, 12, days: 1, fajr: '25:00'),
        'Fajr ab:cd': monthBody(2026, 12, days: 1, fajr: 'ab:cd'),
        'date 32-12-2026': monthBody(
          2026,
          12,
          days: 1,
          patch: {
            1: {'date': '32-12-2026'},
          },
        ),
        'date 2026-12-01 (wrong order)': monthBody(
          2026,
          12,
          days: 1,
          patch: {
            1: {'date': '2026-12-01'},
          },
        ),
        'code 400': jsonEncode({...jsonDecode(fixture) as Map<String, dynamic>, 'code': 400}),
      };
      for (final c in cases.entries) {
        test(c.key, () => expect(() => TimesRepo.parseMonth(c.value), throwsFormatException));
      }
    });
  });

  group('refresh', () {
    // FR-009.1 AC-1/AC-2, FR-009.3 AC-1, US-012 AC-1, NFR-004 AC-1/AC-2: one HTTPS month request with
    // only location, method and school; the whole month is cached. Coordinates are rounded to 2 decimals.
    test('T5 coordinates fetch the current month over HTTPS', () async {
      final r = repo(byPath);
      expect(await r.refresh(DateTime(2026, 12, 10, 9)), isTrue);
      expect(reqs, hasLength(1));
      final u = reqs.single;
      expect(u.scheme, 'https');
      expect(u.host, 'api.aladhan.com');
      expect(u.path, '/v1/calendar/2026/12');
      // 41.2995 / 69.2401 rounded with toStringAsFixed(2) (owner decision, coordinator note).
      expect(u.queryParameters, {'latitude': '41.30', 'longitude': '69.24', 'method': '3', 'school': '1'});
      expect(await r.forDate('2026-12-01'), isNotNull);
      expect(await r.forDate('2026-12-31'), isNotNull);
      expect((await r.forDate('2026-12-01'))!.fajr, DateTime(2026, 12, 1, 6, 1));
      expect(await cachedDates(), hasLength(31));
    });

    // FR-009.1 AC-1 + security: city fallback; text is percent-encoded and cannot inject parameters.
    test('T6 city fallback encodes city and country safely', () async {
      await prefs({'city': 'São Paulo & Co', 'country': 'Brazil', 'method': 2, 'school': 0});
      expect(await repo(byPath).refresh(DateTime(2026, 12, 10, 9)), isTrue);
      final u = reqs.single;
      expect(u.scheme, 'https');
      expect(u.path, '/v1/calendarByCity/2026/12');
      expect(u.queryParameters, {'city': 'São Paulo & Co', 'country': 'Brazil', 'method': '2', 'school': '0'});
      expect(u.queryParameters, hasLength(4));
    });

    // Owner: the custom method sends its Fajr/Isha angles; other methods never send methodSettings (T5).
    test('T5b custom method sends methodSettings', () async {
      await prefs({'lat': 41.2995, 'lng': 69.2401, 'method': 99, 'fajrAngle': 15.0, 'ishaAngle': 15.0});
      expect(await repo(byPath).refresh(DateTime(2026, 12, 10, 9)), isTrue);
      expect(reqs.single.queryParameters['methodSettings'], '15.0,null,15.0');
    });

    // FR-009.1 AC-1: coordinates win over city/country when both are set.
    test('T7 coordinates take precedence over city', () async {
      await prefs({'lat': 41.2995, 'lng': 69.2401, 'city': 'Tashkent', 'country': 'Uzbekistan', 'method': 3});
      expect(await repo(byPath).refresh(DateTime(2026, 12, 10, 9)), isTrue);
      expect(reqs.single.path, '/v1/calendar/2026/12');
      expect(reqs.single.queryParameters.keys, isNot(contains('city')));
    });

    // FR-009.8 / D1: without a method or a usable location no request is sent and refresh fails.
    group('T8 missing preconditions send no request', () {
      final cases = <String, Map<String, Object>>{
        'no method': {'lat': 41.2995, 'lng': 69.2401},
        'method but no location': {'method': 3},
        'city without country': {'method': 3, 'city': 'Tashkent', 'country': ''},
        'lat without lng': {'method': 3, 'lat': 41.2995},
      };
      for (final c in cases.entries) {
        test(c.key, () async {
          await prefs(c.value);
          expect(await repo(byPath).refresh(DateTime(2026, 12, 10, 9)), isFalse);
          expect(reqs, isEmpty);
          expect(await cachedDates(), isEmpty);
        });
      }
    });

    // FR-009.3 AC-2 / US-012 AC-2 / D2: next month is prefetched in the last 7 days of the month.
    group('T9 prefetch window', () {
      final cases = <DateTime, List<String>>{
        DateTime(2026, 12, 25, 9): ['/v1/calendar/2026/12', '/v1/calendar/2027/1'],
        DateTime(2026, 12, 24, 9): ['/v1/calendar/2026/12'],
        DateTime(2026, 2, 22, 9): ['/v1/calendar/2026/2', '/v1/calendar/2026/3'],
        DateTime(2026, 2, 21, 9): ['/v1/calendar/2026/2'],
      };
      for (final c in cases.entries) {
        test('${c.key}', () async {
          expect(await repo(byPath).refresh(c.key), isTrue);
          expect(reqs.map((u) => u.path).toList(), c.value);
        });
      }
      test('year rollover caches January of the next year', () async {
        final r = repo(byPath);
        expect(await r.refresh(DateTime(2026, 12, 25, 9)), isTrue);
        expect(await r.forDate('2027-01-31'), isNotNull);
      });
    });

    // FR-009.3 AC-1: a complete cached month is not fetched again.
    test('T10 read-through skips complete months', () async {
      final r = repo(byPath);
      expect(await r.refresh(DateTime(2026, 12, 10, 9)), isTrue);
      expect(await r.refresh(DateTime(2026, 12, 10, 9)), isTrue);
      expect(reqs, hasLength(1));
      expect(await r.refresh(DateTime(2026, 12, 26, 9)), isTrue);
      expect(reqs.skip(1).map((u) => u.path).toList(), ['/v1/calendar/2027/1']);
    });

    // NFR-003 AC-4 / US-013 AC-1 (logic): failure with an empty cache returns false and forDate gives null.
    test('T11 failure with an empty cache completes false and leaves no times', () async {
      final r = repo((_) => http.Response('err', 500));
      await expectLater(r.refresh(DateTime(2026, 12, 10, 9)), completion(isFalse));
      expect(await r.forDate('2026-12-10'), isNull);
    });

    // NFR-003 AC-4 / ADR-008 / FR-009.7: any error returns false, never throws, and leaves the cache untouched.
    group('T11 fail-soft keeps the cache unchanged', () {
      final cases = <String, http.Response Function(http.Request)>{
        'HTTP 500': (_) => http.Response(monthBody(2026, 12), 500),
        'HTTP 429': (_) => http.Response(monthBody(2026, 12), 429),
        'client exception': (_) => throw http.ClientException('offline'),
        'not json': ok('not json'),
        'API code 400': ok('{"code":400,"status":"Bad Request","data":"Unable to find city"}'),
        'day 5 bad Fajr': ok(
          monthBody(
            2026,
            12,
            patch: {
              5: {'Fajr': '6:01 (+05)'},
            },
          ),
        ),
        'day 5 missing Lastthird': ok(
          monthBody(
            2026,
            12,
            patch: {
              5: {'Lastthird': null},
            },
          ),
        ),
        'day 5 wrong month': ok(
          monthBody(
            2026,
            12,
            patch: {
              5: {'date': '01-11-2026'},
            },
          ),
        ),
        'incomplete month (30 days)': ok(monthBody(2026, 12, days: 30)),
        'empty data': ok('{"code":200,"status":"OK","data":[]}'),
      };
      for (final c in cases.entries) {
        test(c.key, () async {
          await sentinel();
          await expectLater(repo(c.value).refresh(DateTime(2026, 12, 10, 9)), completion(isFalse));
          expect(await cachedDates(), ['2026-11-30']);
        });
      }
    });

    // ADR-008: months are written all-or-nothing; a failed prefetch also discards the current month.
    test('T12 failed prefetch writes nothing', () async {
      final r = repo((req) => req.url.path.endsWith('/2027/1') ? http.Response('err', 500) : byPath(req));
      expect(await r.refresh(DateTime(2026, 12, 25, 9)), isFalse);
      expect(await r.forDate('2026-12-01'), isNull);
      expect(await cachedDates(), isEmpty);
    });

    // FR-009.4 AC-1 / US-012 AC-3: a forced refetch uses the new settings and replaces old-location rows.
    test('T13 forced refetch replaces the cache with new settings', () async {
      expect(await repo(byPath).refresh(DateTime(2026, 12, 10, 9)), isTrue);
      await sentinel();
      await s.setSchool(0);
      final r = repo((req) => byPath(req, fajr: '06:10 (+05)'));
      expect(await r.refresh(DateTime(2026, 12, 10, 9), force: true), isTrue);
      expect(reqs.last.queryParameters['school'], '0');
      expect((await r.forDate('2026-12-01'))!.fajr, DateTime(2026, 12, 1, 6, 10));
      expect(await r.forDate('2026-11-30'), isNull);
    });

    // US-013 AC-2 / NFR-003 AC-2: a failed forced refetch keeps the previous cache intact.
    test('T14 failed forced refetch keeps the old cache', () async {
      expect(await repo(byPath).refresh(DateTime(2026, 12, 10, 9)), isTrue);
      await sentinel();
      await s.setSchool(0);
      final r = repo((_) => http.Response('err', 500));
      expect(await r.refresh(DateTime(2026, 12, 10, 9), force: true), isFalse);
      expect((await r.forDate('2026-12-01'))!.fajr, DateTime(2026, 12, 1, 6, 1));
      expect(await r.forDate('2026-11-30'), isNotNull);
      expect(await cachedDates(), hasLength(32));
    });

    // FR-009.4 AC-1: force ignores the completeness check.
    test('T15 force refetches a complete month', () async {
      final r = repo(byPath);
      expect(await r.refresh(DateTime(2026, 12, 10, 9)), isTrue);
      expect(await r.refresh(DateTime(2026, 12, 10, 9), force: true), isTrue);
      expect(reqs, hasLength(2));
    });

    // Owner decision (NFR-004 privacy): coordinates are rounded to 2 decimals (~1 km) before sending.
    test('T20 coordinates are rounded to 2 decimals in the URL', () async {
      await prefs({'lat': 41.311081, 'lng': 69.240562, 'method': 3});
      expect(await repo(byPath).refresh(DateTime(2026, 12, 10, 9)), isTrue);
      final u = reqs.single;
      expect(u.queryParameters['latitude'], '41.31');
      expect(u.queryParameters['longitude'], '69.24');
      expect(u.toString(), contains('latitude=41.31'));
      expect(u.toString(), contains('longitude=69.24'));
      expect(u.toString(), isNot(contains('41.311081')));
      expect(u.toString(), isNot(contains('69.240562')));
    });
  });

  group('forDate', () {
    // US-013 AC-4 / FR-009.6 AC-2: lookups are served from the cache only and never hit the network.
    test('T16 forDate never touches the network', () async {
      expect(await repo(byPath).refresh(DateTime(2026, 12, 10, 9)), isTrue);
      final before = reqs.length;
      final offline = repo((_) => throw http.ClientException('offline'));
      final d = await offline.forDate('2026-12-01');
      expect(d, isNotNull);
      expect(d!.fajr, DateTime(2026, 12, 1, 6, 1));
      expect(d.lastThird, DateTime(2026, 12, 2, 2, 52));
      expect(await offline.forDate('2027-03-01'), isNull);
      expect(reqs, hasLength(before));
    });

    // FR-003 / ADR-005 / US-013 AC-3: PrayerModule uses cached Fajr as the day boundary, midnight without it.
    test('T17 prayer day boundary comes from the cache', () async {
      final r = repo(byPath);
      final m = PrayerModule(BoxRepo(db), s, r.forDate);
      expect(await m.prayerDay(DateTime(2026, 12, 2, 5, 0)), '2026-12-02');
      expect(await r.refresh(DateTime(2026, 12, 10, 9)), isTrue);
      expect(await m.prayerDay(DateTime(2026, 12, 2, 5, 0)), '2026-12-01');
    });
  });

  group('start chain before Fajr (PLAN-010 W-3)', () {
    setUp(() async {
      await db.close(); // the core tables are needed too (box, day), as in app_test
      db = await memDb(moduleMigrations);
      await prefs({
        'setupDone': true,
        'method': 3,
        'lat': 41.2995,
        'lng': 69.2401,
        'lastChecked.prayer': '2026-11-30',
      });
    });

    /// Runs one start chain at 2026-12-02 03:00 (before Fajr 06:01) with the real PrayerModuleUi.
    Future<BoxRepo> runAt3(http.Response Function(http.Request) h) async {
      final boxes = BoxRepo(db);
      final times = repo(h);
      final ui = PrayerModuleUi(
        PrayerModule(boxes, s, times.forDate),
        times,
        clock: () => DateTime(2026, 12, 2, 3),
        notifications: FakeNotifications(),
        homeWidget: FakeWidgetHost(),
      );
      await StartWork(boxes, s, [ui], clock: () => DateTime(2026, 12, 2, 3)).run();
      return boxes;
    }

    // FR-003.1 AC-1, FR-002, PLAN-010 D1: with an empty cache, the refresh lands before the day check,
    // so 03:00 is still prayer day 2026-12-01 and that day is not closed early.
    test('V1 before Fajr with an empty cache closes nothing early when refresh succeeds', () async {
      expect(await cachedDates(), isEmpty);
      final boxes = await runAt3(byPath);
      expect(s.lastChecked('prayer'), '2026-11-30');
      for (final p in ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha']) {
        expect(await boxes.get('prayer', p, '2026-12-01'), isNull, reason: p); // not owed
      }
      final owed = await boxes.owedCounts('prayer', ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha', 'witr']);
      expect(owed.values, everyElement(0));
      expect(await cachedDates(), contains('2026-12-02'));
    });

    // NFR-002 AC-3, ADR-005: offline the check is not blocked and falls back to midnight (known limit).
    test('V2 offline before Fajr falls back to midnight and still runs the check', () async {
      final boxes = await runAt3((_) => http.Response('', 500));
      expect(s.lastChecked('prayer'), '2026-12-01');
      expect(await boxes.get('prayer', 'isha', '2026-12-01'), BoxState.owed); // the residual W-3 case
      expect(await cachedDates(), isEmpty);
    });
  });
}
