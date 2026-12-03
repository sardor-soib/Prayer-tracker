import '../../l10n/app_localizations.dart';
import '../dates.dart';

/// Header date from ARB only (new-alphabet uz; intl's uz data uses the old spelling).
String headerDate(AppLocalizations l, DateTime d) => l.headerDate(_weekday(l, d), d.day, _month(l, d.month));

String _weekday(AppLocalizations l, DateTime d) =>
    [l.weekday1, l.weekday2, l.weekday3, l.weekday4, l.weekday5, l.weekday6, l.weekday7][d.weekday - 1];

String _month(AppLocalizations l, int m) => [
  l.month1, l.month2, l.month3, l.month4, l.month5, l.month6, //
  l.month7, l.month8, l.month9, l.month10, l.month11, l.month12,
][m - 1];

/// Short month name, 1..12.
String monthShort(AppLocalizations l, int m) => [
  l.monthShort1, l.monthShort2, l.monthShort3, l.monthShort4, l.monthShort5, l.monthShort6, //
  l.monthShort7, l.monthShort8, l.monthShort9, l.monthShort10, l.monthShort11, l.monthShort12,
][m - 1];

/// Short month and year of a `yyyy-MM-dd` date.
String monthYear(AppLocalizations l, String date) {
  final d = parseYmd(date);
  return l.monthYear(monthShort(l, d.month), '${d.year}');
}

/// Weekday, day, month and year of a `yyyy-MM-dd` date.
String fullDate(AppLocalizations l, String date) {
  final d = parseYmd(date);
  return l.fullDate(_weekday(l, d), d.day, _month(l, d.month), '${d.year}');
}
