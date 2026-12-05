import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_tracker/core/box.dart';
import 'package:prayer_tracker/core/history/day_color.dart';

const a = BoxState.ada, q = BoxState.qada, o = BoxState.owed;
const m = BoxState.menstrual, op = BoxState.open;

DayColor closedDay(List<BoxState> s, {bool menstrual = false}) =>
    dayColor(s, menstrual: menstrual, closed: true);

void main() {
  // FR-012.2 AC-1, US-015 AC-2: every obligatory prayer on time -> blue.
  test('T1 all ada -> blue', () {
    expect(closedDay(List.filled(6, a)), DayColor.blue);
    // Boundary: the 5 fard only (Witr off) is still "all".
    expect(closedDay(List.filled(5, a)), DayColor.blue);
    // Open boxes are dropped (D6), so they do not break "all on time".
    expect(closedDay([a, a, a, a, a, op]), DayColor.blue);
  });

  // FR-012.2 AC-2: no owed, at least one made up -> green.
  test('T2 ada + qada, nothing owed -> green', () {
    expect(closedDay([a, a, a, a, a, q]), DayColor.green);
    expect(closedDay(List.filled(6, q)), DayColor.green);
  });

  // FR-012.2 AC-3: some owed -> yellow.
  test('T3 some owed -> yellow', () {
    expect(closedDay([a, o, a, a, a, a]), DayColor.yellow);
    expect(closedDay([q, o, o, o, o, o]), DayColor.yellow);
  });

  // FR-012.2 AC-4: every obligatory prayer owed -> red.
  test('T4 all owed -> red', () {
    expect(closedDay(List.filled(6, o)), DayColor.red);
    expect(closedDay([o]), DayColor.red); // boundary: a single box
  });

  // FR-012.2 AC-5, ADR-018: a flagged menstrual day (women) is grey even with ada kept.
  test('T5 menstrual day -> grey', () {
    expect(closedDay([a, m, m, m, m, m], menstrual: true), DayColor.grey);
    expect(closedDay([o, o], menstrual: true), DayColor.grey);
  });

  // FR-012.2 AC-6, D6: not closed / no record / flag ignored (gender off) -> empty or plain rules.
  test('T6 not closed, empty, gender switched off', () {
    expect(
      dayColor(List.filled(6, a), menstrual: false, closed: false),
      DayColor.empty,
    );
    expect(
      dayColor(List.filled(6, o), menstrual: false, closed: false),
      DayColor.empty,
    );
    // all([]) would be true: a closed day with no boxes must not be blue.
    expect(closedDay([]), DayColor.empty);
    expect(closedDay([op, op]), DayColor.empty);
    expect(closedDay(List.filled(6, m)), DayColor.empty);
    expect(closedDay([a, m, m, m, m, m]), DayColor.blue);
    expect(closedDay([o, m, m, m, m, m]), DayColor.red);
  });

  // Owner (trend = on-time share): ada counts as on time; owed, qada and no box do not; menstrual is skipped.
  test('T7 onTimeShare and weekly onTimeSeries', () {
    final st = {
      '2026-11-30/fajr': BoxState.ada,
      '2026-11-30/asr': BoxState.qada,
      '2026-12-01/fajr': BoxState.ada,
      '2026-12-01/asr': BoxState.menstrual,
      '2026-12-07/fajr': BoxState.owed,
    };
    bool all(String _) => true;
    // 11-30: 1 of 2; 12-01: 1 of 1 (menstrual skipped) -> 2 of 3.
    expect(onTimeShare(st, ['fajr', 'asr'], '2026-11-30', '2026-12-01', all), 67);
    expect(onTimeShare(st, ['fajr'], '2026-11-30', '2026-12-01', all), 100);
    // A day the filter rejects is not counted; no counted day -> null.
    expect(onTimeShare(st, ['fajr', 'asr'], '2026-11-30', '2026-12-01', (d) => d != '2026-11-30'), 100);
    expect(onTimeShare(st, ['fajr'], '2026-11-30', '2026-12-01', (_) => false), isNull);
    // Weeks from 11-30 (Mon): week 1 fajr 2/7 days ticked (missing boxes are not on time), week 2 cut at 12-07.
    expect(onTimeSeries(st, ['fajr'], '2026-11-30', '2026-12-07', all), [29, 0]);
    expect(onTimeSeries(st, ['fajr'], '2026-11-30', '2026-12-07', (d) => d.compareTo('2026-12-01') <= 0), [100, null]);
  });
}
