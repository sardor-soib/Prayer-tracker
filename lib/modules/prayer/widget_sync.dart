import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:home_widget/home_widget.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/box.dart';
import '../../core/box_repo.dart';
import '../../core/dates.dart';
import '../../core/db.dart';
import '../../core/settings.dart';
import '../../core/ui/l10n_dates.dart';
import '../../l10n/app_localizations.dart';
import '../../modules.dart';
import 'prayer_module.dart';
import 'reminders.dart';
import 'times.dart';
import 'today_section.dart';

const kWidgetKey = 'data';
const kWidgetNames = [
  'AdaWidget',
  'QadaWidget',
  'CombinedWidget',
]; // Kotlin class names (ADR-013 package)

/// Platform seam over home_widget (like Notifications); tests pass FakeWidgetHost.
class WidgetHost {
  const WidgetHost();

  Future<void> register() =>
      HomeWidget.registerInteractivityCallback(widgetCallback);

  Future<void> push(String data) async {
    await HomeWidget.saveWidgetData<String>(kWidgetKey, data);
    for (final n in kWidgetNames) {
      await HomeWidget.updateWidget(androidName: n);
    }
  }
}

/// Background tap entry point (PLAN-009 D8): cache-only times, no network, no day check (OQ-3 A).
@pragma('vm:entry-point')
Future<void> widgetCallback(Uri? uri) async {
  try {
    WidgetsFlutterBinding.ensureInitialized(); // appLocale reads WidgetsBinding.instance
    final s = Settings(await SharedPreferences.getInstance());
    await s.p.reload(); // the app may have changed prefs since this engine cached them (ADR-017)
    // Never close: sqflite_android shares this native handle with the running app.
    final db = await openAppDb(moduleMigrations: moduleMigrations);
    final m = PrayerModule(
      BoxRepo(db),
      s,
      TimesRepo(db, http.Client(), s).forDate,
    );
    await handleTap(uri, m, const WidgetHost(), DateTime.now());
  } catch (e) {
    debugPrint(
      'widget callback failed: ${e.runtimeType}',
    ); // no message: may hold dates (NFR-004)
  }
}

Future<void> _taps =
    Future.value(); // one background isolate: taps apply one at a time (W-4)

/// Applies a widget tap (PLAN-009 D7): only `prayertracker://tick|fill?item=..&day=<current prayer day>` writes.
/// Then re-syncs (no-op before setup). Never throws. Taps are chained, so a double tap toggles twice (PLAN-010 D4).
Future<void> handleTap(Uri? uri, PrayerModule m, WidgetHost h, DateTime now) =>
    _taps = _taps
        .catchError((_) {})
        .then(
          (_) => _applyTap(uri, m, h, now),
        ); // one failed tap never blocks the next

Future<void> _applyTap(
  Uri? uri,
  PrayerModule m,
  WidgetHost h,
  DateTime now,
) async {
  final s = m.settings;
  if (!s.setupDone) return;
  try {
    final item = uri?.queryParameters['item'],
        day = uri?.queryParameters['day'];
    if (uri != null &&
        uri.scheme == 'prayertracker' &&
        item != null &&
        day == await m.prayerDay(now)) {
      if (uri.host == 'tick' && m.items(s).contains(item)) {
        await m.setAda(
          item,
          day!,
          await m.repo.get(m.id, item, day) != BoxState.ada,
        );
      } else if (uri.host == 'fill' && m.qadaItems(s).contains(item)) {
        await m.repo.toggleLatestMissed(m.id, item); // owner: a toggle on the newest missed box only
      }
    }
  } catch (e) {
    debugPrint(
      'widget tap failed: ${e.runtimeType}',
    ); // no message: may hold dates (NFR-004)
  }
  await syncWidget(m, h, now);
}

/// The widget JSON (PLAN-009 D1, owner OQ-4, widget redesign): names, times, ada ticks and a made-up flag per qada
/// slot (its newest missed box), no counts (NFR-004).
Future<String> widgetData(
  PrayerModule m,
  AppLocalizations l,
  DateTime now,
) async {
  final s = m.settings, items = m.items(s);
  final day = await m.prayerDay(now), next = addDays(day, 1);
  final times = await m.timesFor(day), nextTimes = await m.timesFor(next);
  final done = {
    for (final b in await m.repo.range(m.id, day, day))
      if (b.state == BoxState.ada) b.item,
  };
  // A prayer day ends at the next day's Fajr, or at its midnight without cached times.
  Future<int> endOf(String d, [DayTimes? t]) async {
    final n = parseYmd(addDays(d, 1));
    return ((t ?? await m.timesFor(addDays(d, 1)))?.fajr ?? DateTime(n.year, n.month, n.day)).millisecondsSinceEpoch;
  }

  final qadaSet = m.qadaItems(s);
  final qada = [
    for (final i in items)
      if (qadaSet.contains(i)) i,
  ];
  final made = await m.repo.latestMissedMade(m.id, qada);

  Map<String, Object?> block(String d, DayTimes? t, Set<String> done) => {
    'day': d,
    'date': headerDate(l, parseYmd(d)),
    'items': [
      for (final i in items)
        {
          'id': i,
          'name': prayerName(l, i),
          'at': t?.of(i)?.millisecondsSinceEpoch,
          'done': done.contains(i),
          'label': done.contains(i)
              ? l.cellLabel(prayerName(l, i), l.stateOnTime)
              : prayerName(l, i),
        },
    ],
  };

  return jsonEncode({
    ...block(day, times, done),
    'until': await endOf(day, nextTimes),
    'next': block(next, nextTimes, const {}),
    'nextUntil': await endOf(next), // past it the data is stale: the widget shows its empty state (opens the app)
    'qada': [
      for (final i in qada)
        {'id': i, 'name': prayerName(l, i), 'made': made[i] ?? false},
    ],
    'qadaTitle': l.widgetQadaTitle,
  });
}

/// Pushes fresh widget data; a no-op before setup (same gate as StartWork). Never throws.
Future<void> syncWidget(
  PrayerModule m,
  WidgetHost h,
  DateTime now, {
  bool register = false,
}) async {
  if (!m.settings.setupDone) return;
  try {
    if (register) await h.register();
    await h.push(
      await widgetData(m, lookupAppLocalizations(appLocale(m.settings)), now),
    );
  } catch (e) {
    debugPrint(
      'widget sync failed: ${e.runtimeType}',
    ); // no message: may hold dates (NFR-004)
  }
}
