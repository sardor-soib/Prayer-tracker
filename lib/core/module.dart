import 'box_repo.dart';
import 'settings.dart';

/// A tracker feature (prayer now; fasting, reading later). UI parts are added in later tasks.
abstract class TrackerModule {
  String get id;

  /// Items shown, in order, given current settings.
  List<String> items(Settings s);

  /// Every item id this module can store, regardless of settings (CSV import validation).
  Set<String> get allItems;

  /// Items whose missed boxes become owed.
  Set<String> qadaItems(Settings s);

  /// The module's current day (`yyyy-MM-dd`) at [now].
  Future<String> prayerDay(DateTime now);

  /// Finalize a past day: unticked qada items become owed.
  Future<void> closeDay(String date, BoxRepo repo, Settings s);

  /// Mark or unmark [date] as menstrual and apply the module's box rule (ADR-018).
  Future<void> setMenstrual(String date, bool on);
}
