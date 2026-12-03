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

  /// Module start work, run after runDayCheck inside the serialized start chain (ADR-017).
  Future<void> onStart(DateTime now) async {}
}

class SetupStep {
  final String id;
  final WidgetBuilder build;
  final Future<bool> Function() isComplete;
  const SetupStep(this.id, this.build, this.isComplete);
}

class HistoryData {
  final List<String> items;
  final List<Box> boxes;
  final Set<String> menstrual;
  final String? closedThrough; // lastChecked: days <= this are closed
  const HistoryData(this.items, this.boxes, this.menstrual, this.closedThrough);
}
