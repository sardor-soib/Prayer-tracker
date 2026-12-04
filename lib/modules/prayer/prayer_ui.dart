import 'package:flutter/widgets.dart';

import '../../core/module_ui.dart';
import '../../core/notifications.dart';
import '../../l10n/app_localizations.dart';
import 'locator.dart';
import 'prayer_module.dart';
import 'prayer_settings.dart';
import 'reminders.dart';
import 'times.dart';
import 'today_section.dart';
import 'widget_sync.dart' as widget_sync;

class PrayerModuleUi extends ModuleUi {
  PrayerModuleUi(
    this.module,
    this.times, {
    this.clock = DateTime.now,
    this.notifications = const Notifications(),
    this.locator = const Locator(),
    this.homeWidget = const widget_sync.WidgetHost(),
  });
  @override
  final PrayerModule module;
  final TimesRepo times;
  final DateTime Function() clock;
  final Notifications notifications;
  final Locator locator;
  final widget_sync.WidgetHost homeWidget;

  /// Set by location/method/school changes; the next chain refetches times (PLAN-008 D9, ADR-008).
  bool _force = false;

  /// Result of the last chain's times refresh.
  bool timesOk = true;
  void timesChanged() => _force = true;

  /// Pushes fresh data to the home widgets (PLAN-009 D5); never throws.
  Future<void> syncWidget() => widget_sync.syncWidget(module, homeWidget, clock());

  @override
  String name(BuildContext c) => AppLocalizations.of(c).modulePrayer;

  @override
  String itemName(BuildContext c, String item) => prayerName(AppLocalizations.of(c), item);

  @override
  Widget todaySection(BuildContext c) => PrayerTodaySection(module: module, clock: clock, onWrite: syncWidget);

  @override
  Widget settingsSection(BuildContext c) => PrayerSettingsSection(ui: this);

  @override
  List<SetupStep> setupSteps(BuildContext c) => prayerSetupSteps(this);

  @override
  Future<HistoryData> historyData(String from, String to) async => HistoryData(
    module.items(module.settings),
    await module.repo.range(module.id, from, to),
    await module.repo.menstrualDates(from, to),
    module.settings.lastChecked(module.id),
  );

  @override
  Future<void> prepare(DateTime now) async {
    final ok = await times.refresh(now, force: _force); // never throws; no-op without method/location (FR-009.8)
    if (ok) _force = false; // a failed forced refresh keeps the old cache and retries next chain
    timesOk = ok;
  }

  @override
  Future<void> onStart(DateTime now) async {
    await scheduleReminders(module.settings, times.forDate, notifications, now); // never throws
    await widget_sync.syncWidget(module, homeWidget, now, register: true); // last chain step (ADR-017); never throws
  }
}
