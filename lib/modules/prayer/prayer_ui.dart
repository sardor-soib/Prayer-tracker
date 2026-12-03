import 'package:flutter/widgets.dart';

import '../../core/module_ui.dart';
import '../../l10n/app_localizations.dart';
import 'prayer_module.dart';
import 'times.dart';
import 'today_section.dart';

class PrayerModuleUi extends ModuleUi {
  PrayerModuleUi(this.module, this.times, {this.clock = DateTime.now});
  @override
  final PrayerModule module;
  final TimesRepo times;
  final DateTime Function() clock;

  @override
  String name(BuildContext c) => AppLocalizations.of(c).modulePrayer;

  @override
  String itemName(BuildContext c, String item) => prayerName(AppLocalizations.of(c), item);

  @override
  Widget todaySection(BuildContext c) => PrayerTodaySection(module: module, clock: clock);

  @override
  Future<HistoryData> historyData(String from, String to) async => HistoryData(
      module.items(module.settings),
      await module.repo.range(module.id, from, to),
      await module.repo.menstrualDates(from, to),
      module.settings.lastChecked(module.id));

  @override
  Future<void> onStart(DateTime now) => times.refresh(now); // never throws; no-op without method/location (FR-009.8)
}
