import 'package:flutter/widgets.dart';

import 'box.dart';
import 'module.dart';

/// UI side of a tracker (ADR-015). TrackerModule stays pure Dart; core widgets talk only to this.
abstract class ModuleUi {
  TrackerModule get module;

  /// Localized display name.
  String name(BuildContext c);

  /// Localized name of one item (history tabs, labels, edit sheet).
  String itemName(BuildContext c, String item) => item;
  Widget todaySection(BuildContext c);
  Future<HistoryData> historyData(String from, String to);
  Widget? settingsSection(BuildContext c) => null;
  List<SetupStep> setupSteps(BuildContext c) => const [];

  /// Module-specific CSV extras.
  List<List<String>> exportRows() => const [];

  /// Runs before runDayCheck in the start chain, e.g. to refresh data that prayerDay needs (PLAN-010 D1).
  /// A failure is logged and the day check still runs.
  Future<void> prepare(DateTime now) async {}

  /// Module start work, run after prepare and runDayCheck inside the serialized start chain (ADR-017).
  Future<void> onStart(DateTime now) async {}
}

/// One first-run step (CS-013, PLAN-008 D3). The step owns its Next button and calls [build]'s `next` when done.
class SetupStep {
  final String id;
  final String Function(BuildContext c) title;
  final Widget Function(BuildContext c, VoidCallback next) build;
  const SetupStep(this.id, this.title, this.build);
}

class HistoryData {
  final List<String> items;
  final List<Box> boxes;
  final Set<String> menstrual;
  final String? closedThrough; // lastChecked: days <= this are closed
  const HistoryData(this.items, this.boxes, this.menstrual, this.closedThrough);
}
