import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import '../../core/box.dart';
import '../../core/dates.dart';
import '../../core/ui/l10n_dates.dart';
import '../../l10n/app_localizations.dart';
import 'prayer_module.dart';
import 'reminders.dart';
import 'today_section.dart';

const kWidgetKey = 'data';
const kWidgetNames = ['AdaWidget', 'QadaWidget', 'CombinedWidget']; // Kotlin class names (ADR-013 package)

/// Platform seam over home_widget (like Notifications); tests pass FakeWidgetHost.
class WidgetHost {
  const WidgetHost();

  Future<void> register() => HomeWidget.registerInteractivityCallback(widgetCallback);

  Future<void> push(String data) async {
    await HomeWidget.saveWidgetData<String>(kWidgetKey, data);
    for (final n in kWidgetNames) {
      await HomeWidget.updateWidget(androidName: n);
    }
  }
}

/// Background tap entry point (PLAN-009 D8).
// shortcut: no-op until Step 3 adds handleTap; registering it now is harmless.
@pragma('vm:entry-point')
Future<void> widgetCallback(Uri? uri) async {}

/// The widget JSON (PLAN-009 D1, owner OQ-4): names, times, ada ticks and qada total only (NFR-004).
Future<String> widgetData(PrayerModule m, AppLocalizations l, DateTime now) async {
  final s = m.settings, items = m.items(s);
  final day = await m.prayerDay(now), next = addDays(day, 1);
  final times = await m.timesFor(day), nextTimes = await m.timesFor(next);
  final done = {
    for (final b in await m.repo.range(m.id, day, day))
      if (b.state == BoxState.ada) b.item,
  };
  final n = parseYmd(next);
  final qadaSet = m.qadaItems(s);
  final qada = [
    for (final i in items)
      if (qadaSet.contains(i)) i,
  ];
  final owed = await m.repo.owedCounts(m.id, qada);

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
          'label': done.contains(i) ? l.cellLabel(prayerName(l, i), l.stateOnTime) : prayerName(l, i),
        },
    ],
  };

  return jsonEncode({
    ...block(day, times, done),
    'until': (nextTimes?.fajr ?? DateTime(n.year, n.month, n.day)).millisecondsSinceEpoch,
    'next': block(next, nextTimes, const {}),
    'qada': [
      for (final i in qada) {'id': i, 'name': prayerName(l, i)},
    ],
    'total': l.cellLabel(l.graphTitle, '${owed.values.fold(0, (a, b) => a + b)}'),
  });
}

/// Pushes fresh widget data; a no-op before setup (same gate as StartWork). Never throws.
Future<void> syncWidget(PrayerModule m, WidgetHost h, DateTime now, {bool register = false}) async {
  if (!m.settings.setupDone) return;
  try {
    if (register) await h.register();
    await h.push(await widgetData(m, lookupAppLocalizations(appLocale(m.settings)), now));
  } catch (e) {
    debugPrint('widget sync failed: ${e.runtimeType}'); // no message: may hold dates (NFR-004)
  }
}
