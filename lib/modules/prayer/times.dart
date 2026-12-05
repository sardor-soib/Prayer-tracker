import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:sqflite/sqflite.dart';

import '../../core/dates.dart';
import '../../core/settings.dart';
import 'prayer_rules.dart';

int _daysIn(int y, int m) => DateTime(y, m + 1, 0).day;

/// Prayer times from Aladhan, cached per month in the `times` table (CS-008, ADR-008).
// shortcut: old months are never pruned; prune in refresh if the table ever matters.
class TimesRepo {
  final Database db;
  final http.Client client;
  final Settings s;
  TimesRepo(this.db, this.client, this.s);

  static const _cols = ['fajr', 'sunrise', 'dhuhr', 'asr', 'maghrib', 'isha', 'lastthird'];

  /// Cache only, never network. Null when the date is not cached. Matches `TimesLookup`.
  Future<DayTimes?> forDate(String date) async {
    final rows = await db.query('times', where: 'date = ?', whereArgs: [date]);
    if (rows.isEmpty) return null;
    final t = [for (final c in _cols) DateTime.parse(rows.first[c] as String)];
    return DayTimes(date, t[0], t[1], t[2], t[3], t[4], t[5], t[6]);
  }

  /// Never throws. False on ANY error (no method/location, network, timeout, HTTP, JSON, format), cache untouched.
  /// True when the needed months are cached after the call (including "nothing to fetch").
  Future<bool> refresh(DateTime now, {bool force = false}) async {
    try {
      final months = [
        DateTime(now.year, now.month),
        if (now.day > _daysIn(now.year, now.month) - 7) DateTime(now.year, now.month + 1),
      ];
      if (_uri(months.first) == null) return false;
      final days = <DayTimes>[];
      for (final m in months) {
        final n = _daysIn(m.year, m.month), prefix = ymd(m).substring(0, 7);
        if (!force) {
          final c = Sqflite.firstIntValue(
              await db.rawQuery('SELECT COUNT(*) FROM times WHERE date LIKE ?', ['$prefix-%']));
          if (c == n) continue;
        }
        final res = await client.get(_uri(m)!).timeout(const Duration(seconds: 10));
        if (res.statusCode != 200) return false;
        final month = parseMonth(res.body);
        if (month.map((d) => d.date).toSet().length != n || !month.every((d) => d.date.startsWith(prefix))) {
          return false;
        }
        days.addAll(month);
      }
      if (days.isEmpty) return true;
      await db.transaction((txn) async {
        if (force) await txn.delete('times'); // only after every fetch succeeded: old location rows go
        final b = txn.batch();
        for (final d in days) {
          final t = [d.fajr, d.sunrise, d.dhuhr, d.asr, d.maghrib, d.isha, d.lastThird];
          b.insert('times', {'date': d.date, for (var i = 0; i < _cols.length; i++) _cols[i]: t[i].toIso8601String()},
              conflictAlgorithm: ConflictAlgorithm.replace);
        }
        await b.commit(noResult: true);
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  Uri? _uri(DateTime m) {
    final method = s.method, lat = s.lat, lng = s.lng, city = s.city ?? '', country = s.country ?? '';
    if (method == null) return null;
    final q = {
      'method': '$method',
      'school': '${s.school}',
      if (method == kCustomMethod) 'methodSettings': '${s.fajrAngle},null,${s.ishaAngle}', // Aladhan custom angles
    };
    if (lat != null && lng != null) {
      // Rounded to 2 decimals (~1 km) so the exact position never leaves the device (NFR-004).
      return Uri.https('api.aladhan.com', '/v1/calendar/${m.year}/${m.month}',
          {'latitude': lat.toStringAsFixed(2), 'longitude': lng.toStringAsFixed(2), ...q});
    }
    if (city.isEmpty || country.isEmpty) return null;
    return Uri.https('api.aladhan.com', '/v1/calendarByCity/${m.year}/${m.month}',
        {'city': city, 'country': country, ...q});
  }

  /// Strict: throws FormatException (or TypeError on missing keys) if any day is malformed.
  static List<DayTimes> parseMonth(String json) {
    final j = jsonDecode(json) as Map<String, dynamic>;
    if (j['code'] != 200) throw FormatException('Aladhan code ${j['code']}');
    final hm = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)');
    return [
      for (final e in j['data'] as List)
        () {
          final raw = e['date']['gregorian']['date'] as String;
          final dm = RegExp(r'^(\d{2})-(\d{2})-(\d{4})$').firstMatch(raw);
          if (dm == null) throw FormatException('bad date', raw);
          final y = int.parse(dm[3]!), mo = int.parse(dm[2]!), d = int.parse(dm[1]!);
          final date = '${dm[3]}-${dm[2]}-${dm[1]}';
          if (ymd(DateTime(y, mo, d)) != date) throw FormatException('bad date', raw);
          final timings = e['timings'] as Map<String, dynamic>;
          DateTime at(String key, {DateTime? after}) {
            final v = timings[key] as String;
            final tm = hm.firstMatch(v);
            if (tm == null) throw FormatException('bad $key', v);
            final hh = int.parse(tm[1]!), mm = int.parse(tm[2]!);
            final t = DateTime(y, mo, d, hh, mm);
            // Past midnight (Isha at high latitudes, Lastthird): belongs to the next calendar day (D4).
            return after != null && t.isBefore(after) ? DateTime(y, mo, d + 1, hh, mm) : t;
          }

          final maghrib = at('Maghrib');
          return DayTimes(date, at('Fajr'), at('Sunrise'), at('Dhuhr'), at('Asr'), maghrib,
              at('Isha', after: maghrib), at('Lastthird', after: maghrib));
        }(),
    ];
  }
}
