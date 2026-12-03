import 'box.dart';
import 'dates.dart';

/// ADR-010 history file format (PLAN-006 D3).
const csvHeader = 'module,date,item,state,menstrual,generated';

/// About twice the worst realistic file (50 years x 7 items, PLAN-006 D10).
const kMaxCsvBytes = 10 * 1024 * 1024;

/// One row per box in the given order; `menstrual` is 1 on every row of a flagged date. Ends with `\n`.
String exportCsv(List<Box> boxes, Set<String> menstrual) {
  final b = StringBuffer('$csvHeader\n');
  for (final x in boxes) {
    b.write(
      '${x.module},${x.date},${x.item},${x.state.name},'
      '${menstrual.contains(x.date) ? 1 : 0},${x.generated ? 1 : 0}\n',
    );
  }
  return b.toString();
}

final _date = RegExp(r'^\d{4}-\d{2}-\d{2}$');
final _states = BoxState.values.asNameMap();

/// null = invalid (any rule in PLAN-006 D4). [known]: module id -> all item ids.
({List<Box> boxes, Set<String> menstrual})? parseCsv(String text, Map<String, Set<String>> known) {
  if (text.startsWith(String.fromCharCode(0xFEFF))) text = text.substring(1);
  final lines = text
      .split('\n')
      .map((l) => l.endsWith('\r') ? l.substring(0, l.length - 1) : l)
      .where((l) => l.isNotEmpty)
      .toList();
  if (lines.isEmpty || lines.first != csvHeader) return null;
  final boxes = <Box>[];
  final flags = <String, bool>{}; // date -> menstrual
  final keys = <String>{};
  for (final l in lines.skip(1)) {
    final c = l.split(',');
    if (c.length != 6) return null;
    final [module, date, item, s, m, g] = c;
    if (!(known[module]?.contains(item) ?? false)) return null;
    if (!_date.hasMatch(date) || ymd(parseYmd(date)) != date) return null;
    final state = _states[s];
    if (state == null || (m != '0' && m != '1') || (g != '0' && g != '1')) return null;
    if (!keys.add('$module/$item/$date')) return null;
    if (flags.putIfAbsent(date, () => m == '1') != (m == '1')) return null;
    boxes.add(Box(module, item, date, state, generated: g == '1'));
  }
  return (
    boxes: boxes,
    menstrual: {
      for (final e in flags.entries)
        if (e.value) e.key,
    },
  );
}
