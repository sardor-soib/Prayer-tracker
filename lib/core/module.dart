/// A tracker feature (prayer now; fasting, reading later). Grows with later tasks.
abstract class TrackerModule {
  String get id;

  /// SQL run once, in order, after the core tables exist.
  List<String> get migrations;
}
