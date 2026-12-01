import 'box_repo.dart';
import 'settings.dart';

/// A tracker feature (prayer now; fasting, reading later). UI parts are added in later tasks.
abstract class TrackerModule {
  String get id;

  /// SQL run once, in order, after the core tables exist.
  List<String> get migrations;

  /// Items shown, in order, given current settings.
  List<String> items(Settings s);

  /// Items whose missed boxes become owed.
  Set<String> qadaItems(Settings s);

  /// The module's current day (`yyyy-MM-dd`) at [now].
  Future<String> prayerDay(DateTime now);

  /// Finalize a past day: unticked qada items become owed.
  Future<void> closeDay(String date, BoxRepo repo, Settings s);
}
