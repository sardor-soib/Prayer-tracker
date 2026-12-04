import 'package:flutter/widgets.dart';

import '../../core/dates.dart';
import '../../core/notifications.dart';
import '../../core/settings.dart';
import '../../l10n/app_localizations.dart';
import 'prayer_module.dart';
import 'today_section.dart';

const kReminderDays = 7; // OQ-3

/// Fard start times strictly after [now]; id = yyyyMMdd * 10 + index (below 2^31 for every year up to 9999).
List<({int id, DateTime at, String item})> reminderPlan(List<DayTimes> days, DateTime now) => [
  for (final d in days)
    for (final (i, item) in fardPrayers.indexed)
      if (d.of(item)!.isAfter(now)) (id: int.parse(d.date.replaceAll('-', '')) * 10 + i, at: d.of(item)!, item: item),
];

/// Cancels and reschedules all reminders from the times cache (ADR-008/009). Idempotent, never throws.
Future<void> scheduleReminders(Settings s, TimesLookup timesFor, Notifications n, DateTime now) async {
  try {
    await n.cancelAll();
    if (!s.reminders) return;
    final today = ymd(now);
    final days = <DayTimes>[];
    // From yesterday: a high-latitude Isha after midnight is stored on the previous date.
    for (var i = -1; i < kReminderDays; i++) {
      final d = await timesFor(addDays(today, i));
      if (d != null) days.add(d);
    }
    final plan = reminderPlan(days, now);
    if (plan.isEmpty) return;
    await askOnce(s, n);
    final exact = await n.canScheduleExact(); // read after asking, so this run uses the answer
    final l = lookupAppLocalizations(appLocale(s));
    for (final r in plan) {
      await n.schedule(r.id, r.at, prayerName(l, r.item), l.reminderBody, l.reminderChannel, exact: exact);
    }
  } catch (e) {
    debugPrint('reminders failed: ${e.runtimeType}'); // no message: may hold dates (NFR-004)
  }
}

/// Asks for notification, then exact-alarm permission, once ever (D11).
Future<void> askOnce(Settings s, Notifications n) async {
  if (s.remindersAsked) return;
  await s.setRemindersAsked(true); // set first: a kill during the request never loops
  try {
    if (await n.requestNotifications()) await n.requestExact();
  } catch (e) {
    debugPrint('permission request failed: ${e.runtimeType}');
  }
}

/// What MaterialApp resolves with `locale: null` for the app's language-only locales (D6).
/// Shared with the home widget (PLAN-009 D3).
Locale appLocale(Settings s) {
  if (s.locale != null) return Locale(s.locale!);
  const supported = {'en', 'uz', 'ru'};
  for (final l in WidgetsBinding.instance.platformDispatcher.locales) {
    if (supported.contains(l.languageCode)) return Locale(l.languageCode);
  }
  return const Locale('en');
}
