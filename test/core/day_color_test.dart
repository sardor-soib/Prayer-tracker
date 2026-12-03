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

  // FR-013.1 AC-1, D3: the series is a prefix sum that counts deltas before [from].
  test('T7 owedSeries prefix sum', () {
    expect(
      owedSeries(
        {'2026-11-01': 3, '2026-12-02': -2},
        '2026-12-01',
        '2026-12-03',
      ),
      [3, 1, 1],
    );
    // Boundary: a delta on [from] itself counts that day; one-day window.
    expect(owedSeries({'2026-12-01': 2}, '2026-12-01', '2026-12-01'), [2]);
    // Boundary: deltas after [to] are ignored; no deltas -> zeros.
    expect(owedSeries({'2026-12-05': 4}, '2026-12-01', '2026-12-03'), [
      0,
      0,
      0,
    ]);
    expect(owedSeries({}, '2026-11-29', '2026-12-02'), [0, 0, 0, 0]);
    // Month boundary is walked day by day (30 Nov -> 1 Dec).
    expect(
      owedSeries(
        {'2026-11-30': 1, '2026-12-01': 1},
        '2026-11-29',
        '2026-12-01',
      ),
      [0, 1, 2],
    );
  });

  // FR-013.1 AC-1 (By days total), FR-013.2 (only enabled items count).
  test('T7 sumDeltas sums only the given items', () {
    final perItem = {
      'fajr': {'2026-11-30': 1, '2026-12-01': -1},
      'dhuhr': {'2026-11-30': 2},
      'witr': {'2026-11-30': 5},
    };
    expect(sumDeltas(perItem, ['fajr', 'dhuhr']), {
      '2026-11-30': 3,
      '2026-12-01': -1,
    });
    expect(sumDeltas(perItem, ['witr']), {'2026-11-30': 5});
    // Items without deltas and an empty item list contribute nothing.
    expect(sumDeltas(perItem, ['isha']).values.every((v) => v == 0), isTrue);
    expect(sumDeltas(perItem, const []).values.every((v) => v == 0), isTrue);
    expect(sumDeltas(const {}, ['fajr']).values.every((v) => v == 0), isTrue);
  });
}
