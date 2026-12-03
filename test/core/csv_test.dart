import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_tracker/core/box.dart';
import 'package:prayer_tracker/core/csv.dart';
import 'package:prayer_tracker/core/dates.dart';
import 'package:prayer_tracker/modules/prayer/prayer_module.dart';

// PLAN-006 C1-C11: pure exportCsv / parseCsv (ADR-010 six-column format, D3/D4).
final known = {'prayer': allPrayers.toSet()};

String csvOf(List<String> rows) => '${[csvHeader, ...rows].join('\n')}\n';
const ok = 'prayer,2026-11-30,fajr,ada,0,0';
final bom = String.fromCharCode(0xFEFF);

/// [years] x 7 items ending 2026-11-30, states cycling, every 10th day flagged.
({List<Box> boxes, Set<String> menstrual}) big(int years) {
  final boxes = <Box>[], m = <String>{};
  final items = [...allPrayers]..sort();
  var k = 0;
  for (
    var d = addDays('2026-11-30', -365 * years);
    d.compareTo('2026-11-30') <= 0;
    d = addDays(d, 1)
  ) {
    if (k % 10 == 0) m.add(d);
    for (final i in items) {
      boxes.add(
        Box(
          'prayer',
          i,
          d,
          BoxState.values[k % BoxState.values.length],
          generated: k.isEven,
        ),
      );
      k++;
    }
  }
  return (boxes: boxes, menstrual: m);
}

void main() {
  // C1 round trip, range order (date, item).
  final b = [
    const Box('prayer', 'asr', '2026-11-28', BoxState.ada),
    const Box('prayer', 'fajr', '2026-11-28', BoxState.owed, generated: true),
    const Box('prayer', 'asr', '2026-11-29', BoxState.menstrual),
    const Box('prayer', 'fajr', '2026-11-29', BoxState.qada, generated: true),
    const Box('prayer', 'asr', '2026-11-30', BoxState.open),
    const Box('prayer', 'fajr', '2026-11-30', BoxState.qada),
  ];
  final m = {'2026-11-29'};

  // FR-016.1 AC-2, FR-016.2 AC-1, US-022 AC-1: every BoxState and generated flag survive a round trip.
  test('C1 round trip equals the input', () {
    expect(b.map((x) => x.state).toSet(), BoxState.values.toSet());
    final p = parseCsv(exportCsv(b, m), known);
    expect(p, isNotNull);
    expect(p!.boxes, b);
    expect(p.menstrual, m);
  });

  // FR-016.1 AC-1/AC-2, FR-016.4 AC-1, US-022 AC-3: six columns, 0/1 flags, no settings, no formula cells.
  test('C2 format: header, one line per box, allow-listed cells only', () {
    final csv = exportCsv(b, m);
    expect(csvHeader, 'module,date,item,state,menstrual,generated');
    expect(csv, endsWith('\n'));
    final lines = csv.split('\n')..removeLast();
    expect(lines.first, csvHeader);
    expect(lines.length, b.length + 1);
    for (final l in lines.skip(1)) {
      final c = l.split(',');
      expect(c.length, 6, reason: l);
      expect(c[4], anyOf('0', '1'), reason: l);
      expect(c[5], anyOf('0', '1'), reason: l);
      for (final cell in c) {
        expect(cell, isNot(matches(RegExp(r'^[=+\-@]'))), reason: l);
      }
    }
    for (final s in ['lastChecked', 'firstDay', 'female', 'locale', 'method']) {
      expect(csv, isNot(contains(s)), reason: s);
    }
    expect(lines[2], 'prayer,2026-11-28,fajr,owed,0,1');
  });

  // C2 boundary: no boxes -> header line only.
  test('C2 empty export is the header line', () {
    expect(exportCsv([], {}), '$csvHeader\n');
  });

  // US-024 AC-1, Review Focus 4: the header must match exactly.
  test('C3 wrong header -> null', () {
    expect(parseCsv(csvOf([ok]), known), isNotNull); // control
    for (final h in [
      'module,date,item,state,menstrual',
      'module,date,item,state,generated,menstrual',
      'date,module,item,state,menstrual,generated',
      'MODULE,DATE,ITEM,STATE,MENSTRUAL,GENERATED',
      'module,date,item,state,menstrual,generated,extra',
      ' module,date,item,state,menstrual,generated',
    ]) {
      expect(parseCsv('$h\n$ok\n', known), isNull, reason: h);
    }
    expect(parseCsv('$ok\n', known), isNull); // no header at all
  });

  // FR-017.3 AC-1, US-024 AC-1, security: only allow-listed module/item/state values; no trimming/quoting.
  test('C4 unknown or tampered values -> null', () {
    for (final r in [
      'prayer,2026-11-30,fajr,foo,0,0',
      'prayer,2026-11-30,fajr,ADA,0,0',
      'fasting,2026-11-30,fajr,ada,0,0',
      'prayer,2026-11-30,tahajjud,ada,0,0',
      'prayer,2026-11-30,fаjr,ada,0,0', // Cyrillic а
      'prayer,2026-11-30, fajr,ada,0,0',
      'prayer,2026-11-30,"fajr",ada,0,0',
      '=cmd|calc,2026-11-30,fajr,ada,0,0',
      "prayer',2026-11-30,fajr,ada,0,0",
      'prayer,2026-11-30,fajr,,0,0',
    ]) {
      expect(parseCsv(csvOf([r]), known), isNull, reason: r);
    }
    // An item of a module not in `known` is rejected even if another module has it.
    expect(
      parseCsv(csvOf(['fast,2026-11-30,fajr,ada,0,0']), {
        'prayer': {'fajr'},
        'fast': {'ramadan'},
      }),
      isNull,
    );
  });

  // FR-017.3 AC-1, ADR-003: dates must round-trip through yyyy-MM-dd.
  test('C5 bad dates -> null; real leap day accepted', () {
    for (final d in [
      '2026-13-01',
      '2026-02-30',
      '2026-02-29',
      '2026-1-01',
      '2026-01-1',
      '01.12.2026',
      '2026/12/01',
      '2026-12-01T00:00',
      '',
    ]) {
      expect(
        parseCsv(csvOf(['prayer,$d,fajr,ada,0,0']), known),
        isNull,
        reason: d,
      );
    }
    final p = parseCsv(csvOf(['prayer,2024-02-29,fajr,ada,0,0']), known);
    expect(p?.boxes, [const Box('prayer', 'fajr', '2024-02-29', BoxState.ada)]);
  });

  // FR-017.3 AC-1: exactly six cells, flags 0/1 only.
  test('C6 bad shape -> null', () {
    for (final r in [
      'prayer,2026-11-30,fajr,ada,0',
      'prayer,2026-11-30,fajr,ada,0,0,0',
      'prayer,2026-11-30,fajr,ada,0,0,',
      'prayer,2026-11-30,fajr,ada,2,0',
      'prayer,2026-11-30,fajr,ada,0,yes',
      'prayer,2026-11-30,fajr,ada,true,0',
      'prayer,2026-11-30,fajr,ada,,0',
      'prayer;2026-11-30;fajr;ada;0;0',
    ]) {
      expect(parseCsv(csvOf([r]), known), isNull, reason: r);
    }
  });

  // FR-001 (one box per module,item,date), FR-017.3 AC-1: duplicates and mixed day flags rejected.
  test('C7 duplicates and inconsistent menstrual flag -> null', () {
    expect(parseCsv(csvOf([ok, ok]), known), isNull);
    expect(
      parseCsv(csvOf([ok, 'prayer,2026-11-30,fajr,owed,0,1']), known),
      isNull,
    );
    expect(
      parseCsv(
        csvOf([
          'prayer,2026-11-30,fajr,ada,1,0',
          'prayer,2026-11-30,dhuhr,ada,0,0',
        ]),
        known,
      ),
      isNull,
    );
    // Same item on two dates and two items on one date are fine.
    final p = parseCsv(
      csvOf([
        'prayer,2026-11-29,fajr,ada,0,0',
        ok,
        'prayer,2026-11-30,dhuhr,owed,0,0',
      ]),
      known,
    );
    expect(p?.boxes.length, 3);
  });

  // US-024 AC-1, OQ-2: no header -> invalid; header only -> valid and empty.
  test('C8 empty text -> null; header only -> empty result', () {
    expect(parseCsv('', known), isNull);
    expect(parseCsv('\n  \n', known), isNull);
    expect(parseCsv(bom, known), isNull);
    for (final t in ['$csvHeader\n', csvHeader, '$csvHeader\r\n\n']) {
      final p = parseCsv(t, known);
      expect(p, isNotNull, reason: t);
      expect(p!.boxes, isEmpty);
      expect(p.menstrual, isEmpty);
    }
  });

  // FR-016.2 AC-1, ADR-018: menstrual is a per-date flag written on every row of that date.
  test('C9 menstrual column on export and parse', () {
    final lines = exportCsv(b, m).split('\n').skip(1).where((l) => l != '');
    for (final l in lines) {
      final c = l.split(',');
      expect(c[4], c[1] == '2026-11-29' ? '1' : '0', reason: l);
    }
    final p = parseCsv(
      csvOf([
        'prayer,2026-11-29,asr,ada,1,0',
        'prayer,2026-11-29,fajr,menstrual,1,0',
        ok,
      ]),
      known,
    );
    expect(p?.menstrual, {'2026-11-29'});
  });

  // Risk "Excel round trip": BOM, CRLF and a trailing blank line are tolerated.
  test('C10 BOM, CRLF and trailing blank line parse equal', () {
    final plain = exportCsv(b, m);
    final dirty = '$bom${plain.replaceAll('\n', '\r\n')}\r\n\n';
    final a = parseCsv(plain, known)!, c = parseCsv(dirty, known);
    expect(c, isNotNull);
    expect(c!.boxes, a.boxes);
    expect(c.menstrual, a.menstrual);
    // Only one leading BOM is stripped.
    expect(parseCsv('$bom$bom$plain', known), isNull);
  });

  // NFR-001 smoke, D10: 20 years round trip; 50 years stays under the 10 MB cap.
  test('C11 large history round trip and size cap', () {
    expect(kMaxCsvBytes, 10 * 1024 * 1024);
    final h = big(20);
    expect(h.boxes.length, greaterThan(51000));
    final sw = Stopwatch()..start();
    final p = parseCsv(exportCsv(h.boxes, h.menstrual), known);
    sw.stop();
    // ignore: avoid_print
    print(
      'C11 round trip of ${h.boxes.length} boxes: ${sw.elapsedMilliseconds} ms',
    );
    expect(p, isNotNull);
    expect(p!.boxes, h.boxes);
    expect(p.menstrual, h.menstrual);
    final h50 = big(50);
    expect(
      utf8.encode(exportCsv(h50.boxes, h50.menstrual)).length,
      lessThan(kMaxCsvBytes),
    );
  }, timeout: const Timeout(Duration(minutes: 2)));
}
