/// Dates are `yyyy-MM-dd` strings in local time everywhere in storage.
String ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Noon avoids DST edges when stepping whole days.
DateTime parseYmd(String s) {
  final d = DateTime.parse(s);
  return DateTime(d.year, d.month, d.day, 12);
}

String addDays(String date, int n) {
  final d = parseYmd(date);
  return ymd(DateTime(d.year, d.month, d.day + n, 12));
}
