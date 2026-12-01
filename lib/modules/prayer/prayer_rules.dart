import '../../core/dates.dart';

const allPrayers = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha', 'witr', 'tahajjud'];
const fardPrayers = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'];

class DayTimes {
  final String date;
  final DateTime fajr, sunrise, dhuhr, asr, maghrib, isha, lastThird;
  const DayTimes(this.date, this.fajr, this.sunrise, this.dhuhr, this.asr, this.maghrib, this.isha, this.lastThird);

  /// Start time shown for an item; Witr has none of its own.
  DateTime? of(String item) => switch (item) {
        'fajr' => fajr,
        'dhuhr' => dhuhr,
        'asr' => asr,
        'maghrib' => maghrib,
        'isha' => isha,
        'tahajjud' => lastThird,
        _ => null,
      };
}

/// The prayer day runs Fajr to Fajr: before today's Fajr it is still yesterday.
/// [today] are the times for `now`'s calendar date; without them the boundary is midnight.
String prayerDayOf(DateTime now, DayTimes? today) {
  final cal = ymd(now);
  return today != null && now.isBefore(today.fajr) ? addDays(cal, -1) : cal;
}
