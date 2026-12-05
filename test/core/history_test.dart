import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prayer_tracker/core/box.dart';
import 'package:prayer_tracker/core/box_repo.dart';
import 'package:prayer_tracker/core/history/graph_painter.dart';
import 'package:prayer_tracker/core/history/grid_painter.dart';
import 'package:prayer_tracker/core/ui/day_cell.dart';
import 'package:prayer_tracker/core/ui/theme.dart';
import 'package:prayer_tracker/modules/prayer/prayer_module.dart';

import '../helpers/db.dart';
import '../helpers/pump.dart';

// PLAN-005 widget tests. Clock 2026-12-01 14:00 (Tuesday); current window 2025-12-01 .. 2026-12-06,
// 371 cells column-major (7 per week, Mon..Sun). Index = days since the window start.
const from0 = '2025-12-01';
int idx(String date, [String from = from0]) =>
    DateTime.parse('${date}T00:00:00Z')
        .difference(DateTime.parse('${from}T00:00:00Z'))
        .inDays;

final gridF = find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is GridPainter,
);
final graphF = find.byWidgetPredicate(
  (w) => w is CustomPaint && w.painter is GraphPainter,
);
GridPainter grid(WidgetTester t) =>
    t.widget<CustomPaint>(gridF).painter as GridPainter;
List<int> series(WidgetTester t) =>
    (t.widget<CustomPaint>(graphF).painter as GraphPainter).series;
List<String?> labels(WidgetTester t) => grid(t).labels;
List<CustomPainterSemantics> semantics(WidgetTester t) {
  final CustomPainter p = grid(
    t,
  ); // base type: semanticsBuilder is nullable there
  return p.semanticsBuilder!(t.getSize(gridF));
}

AppColors colors(WidgetTester t) => AppColors.of(t.element(gridF));

Future<void> openHistory(WidgetTester t) =>
    tap(t, find.byIcon(Icons.grid_view));
Future<void> reopenHistory(WidgetTester t) async {
  await tap(t, find.byIcon(Icons.today));
  await openHistory(t);
}

/// App on the History tab; yesterday (2026-11-30) is closed unless [prefs] say otherwise.
Future<(PrayerModule, BoxRepo)> pumpHistory(
  WidgetTester t, {
  Map<String, Object> prefs = const {},
  Future<void> Function(PrayerModule m, BoxRepo repo)? seed,
}) async {
  final r = await pumpApp(
    t,
    prefs: {'lastChecked.prayer': '2026-11-30', ...prefs},
    seed: seed,
  );
  await openHistory(t);
  return r;
}

Future<void> byPrayer(WidgetTester t) => tap(t, find.text('By prayer'));

/// Taps the centre of cell [i] of the grid (scrolled to today by default).
Future<void> tapCell(WidgetTester t, int i) async {
  await t.tapAt(
    t.getTopLeft(gridF) + Offset((i ~/ 7) * 20.0 + 8, (i % 7) * 20.0 + 8),
  );
  await t.pumpAndSettle();
}

Future<void> closeSheet(WidgetTester t) async {
  Navigator.of(t.element(find.byType(BottomSheet))).pop();
  await t.pumpAndSettle();
}

Future<void> fill(BoxRepo r, String item, int n) async {
  for (var i = 0; i < n; i++) {
    await r.fillLatestOwed('prayer', item);
  }
}

const obligatory = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha', 'witr'];

void phone360(WidgetTester t) {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(360, 760);
  t.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(t.view.reset);
}

Future<Map<String, Object?>> row(BoxRepo r, String item, String date) async =>
    (await r.db.query(
      'box',
      where: 'module=? AND item=? AND date=?',
      whereArgs: ['prayer', item, date],
    )).single;

void main() {
  setUpAll(useFfiNoIsolate);
  setUpAll(loadRubik);

  // OQ-2: the whole 20x20 slot is the hit area; outside the grid -> no cell.
  test('GridPainter.indexAt maps the 20x20 slot, null outside', () {
    expect(GridPainter.cell, 16);
    expect(GridPainter.pitch, 20);
    expect(GridPainter.indexAt(const Offset(8, 8), 371), 0);
    expect(GridPainter.indexAt(const Offset(8, 28), 371), 1);
    expect(GridPainter.indexAt(const Offset(28, 8), 371), 7);
    expect(GridPainter.indexAt(const Offset(52 * 20 + 8, 8), 371), 364);
    // The 4px gap belongs to the slot (no dead gap).
    expect(GridPainter.indexAt(const Offset(52 * 20 + 18, 18), 371), 364);
    expect(GridPainter.indexAt(const Offset(-1, 8), 371), isNull);
    expect(GridPainter.indexAt(const Offset(8, 7 * 20 + 1.0), 371), isNull);
    expect(GridPainter.indexAt(const Offset(53 * 20 + 1.0, 8), 371), isNull);
    // Past the last cell of a shorter grid.
    expect(GridPainter.indexAt(const Offset(8, 28), 1), isNull);
  });

  // FR-012.2 legend rule (owner decision): no "Not yet"; Menstruation only for women.
  testWidgets('T9 By days legend, male', (t) async {
    await pumpHistory(t);
    for (final s in ['All on time', 'Made up', 'Some owed', 'All owed']) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    expect(find.text('Menstruation'), findsNothing);
    expect(find.text('Not yet'), findsNothing);
    expect(find.text('No record'), findsNothing);
    expect(find.text('Coming soon'), findsNothing);
  });

  testWidgets('T9 legends for women, By days and By prayer', (t) async {
    await pumpHistory(t, prefs: {'female': true});
    expect(find.text('Menstruation'), findsOneWidget);
    await byPrayer(t);
    for (final s in ['On time', 'Made up', 'Owed', 'Menstruation']) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    expect(find.text('All on time'), findsNothing);
    expect(find.text('Not yet'), findsNothing);
  });

  testWidgets('T9 By prayer legend, male: no Menstruation', (t) async {
    await pumpHistory(t);
    await byPrayer(t);
    for (final s in ['On time', 'Made up', 'Owed']) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    expect(find.text('Menstruation'), findsNothing);
  });

  // NFR-006 AC-1/AC-2, US-015 AC-1/AC-2: every past/today cell has a label; future cells have none.
  testWidgets('T10 cell labels and semantics', (t) async {
    await pumpHistory(
      t,
      seed: (m, r) async {
        for (final p in obligatory) {
          await r.set('prayer', p, '2026-11-30', BoxState.ada);
        }
        await r.set('prayer', 'qiyam', '2026-11-30', BoxState.open);
      },
    );
    final l = labels(t);
    expect(l.length, 371);
    expect(l[idx('2026-11-30')], 'Monday, 30 November 2026: All on time');
    expect(l[idx('2026-11-29')], 'Sunday, 29 November 2026: No record');
    expect(l[idx('2026-12-01')], 'Tuesday, 1 December 2026: Today');
    expect(l[idx('2026-12-02')], isNull);
    expect(l[370], isNull); // 2026-12-06
    expect(grid(t).today, idx('2026-12-01'));

    final s = semantics(t);
    expect(s.length, idx('2026-12-01') + 1); // no nodes for future days
    CustomPainterSemantics node(String label) =>
        s.singleWhere((x) => x.properties.label == label);
    expect(
      node('Monday, 30 November 2026: All on time').properties.onTap,
      isNotNull,
    );
    expect(
      node('Sunday, 29 November 2026: No record').properties.onTap,
      isNull,
    );
    expect(node('Tuesday, 1 December 2026: Today').properties.onTap, isNull);
    expect(
      s.where((x) => (x.properties.label ?? '').contains('2 December 2026')),
      isEmpty,
    );
  });

  // FR-012.2 AC-7, US-015 AC-3: a day moves red -> yellow -> green as its qada is made up.
  testWidgets('T11 red -> yellow -> green after qada fills', (t) async {
    final (_, repo) = await pumpHistory(
      t,
      seed: (m, r) async {
        for (final p in obligatory) {
          await r.set('prayer', p, '2026-11-30', BoxState.owed);
        }
      },
    );
    const day = 'Monday, 30 November 2026';
    final i = idx('2026-11-30');
    expect(labels(t)[i], '$day: All owed');
    expect(grid(t).colors[i], colors(t).dayNone);
    expect(
      grid(t).marks[i],
      DayMark.ring,
    ); // critique fix 2: a shape cue besides colour
    await fill(repo, 'fajr', 1);
    await reopenHistory(t);
    expect(labels(t)[i], '$day: Some owed');
    expect(grid(t).colors[i], colors(t).daySome);
    expect(grid(t).marks[i], DayMark.half);
    for (final p in obligatory.skip(1)) {
      await fill(repo, p, 1);
    }
    await reopenHistory(t);
    expect(labels(t)[i], '$day: Made up');
    expect(grid(t).colors[i], colors(t).dayMadeup);
    expect(grid(t).marks[i], DayMark.dot);
  });

  // US-016 AC-1/AC-3/AC-4, FR-012.3 (OQ-1: prayer tabs), FR-012.1 AC-1: one toggle switches grid and graph.
  testWidgets('T12 By prayer tabs; toggle switches grid labels and graph', (
    t,
  ) async {
    await pumpHistory(
      t,
      seed: (m, r) async {
        await r.set('prayer', 'fajr', '2026-11-30', BoxState.owed);
        await r.set('prayer', 'dhuhr', '2026-11-29', BoxState.owed);
        await r.set('prayer', 'dhuhr', '2026-11-30', BoxState.owed);
      },
    );
    final i = idx('2026-11-30');
    expect(find.byType(TabBar), findsNothing);
    expect(labels(t)[i], 'Monday, 30 November 2026: All owed');
    expect(series(t).length, idx('2026-12-01') + 1);
    expect(series(t).last, 3);

    await byPrayer(t);
    expect(find.byType(Tab), findsNWidgets(7));
    for (final p in [
      'Fajr',
      'Dhuhr',
      'Asr',
      'Maghrib',
      'Isha',
      'Witr',
      'Qiyam',
    ]) {
      expect(
        find.descendant(of: find.byType(TabBar), matching: find.text(p)),
        findsOneWidget,
        reason: p,
      );
    }
    expect(labels(t)[i], 'Monday, 30 November 2026, Fajr: Owed');
    expect(series(t).last, 1); // Fajr only
    expect(series(t)[idx('2026-11-29')], 0);

    await tap(t, find.text('By days'));
    expect(find.byType(TabBar), findsNothing);
    expect(labels(t)[i], 'Monday, 30 November 2026: All owed');
    expect(series(t).last, 3);
  });

  testWidgets('T12 Witr and Qiyam off -> 5 tabs', (t) async {
    await pumpHistory(t, prefs: {'witr': false, 'qiyam': false});
    await byPrayer(t);
    expect(find.byType(Tab), findsNWidgets(5));
    expect(find.text('Witr'), findsNothing);
    expect(find.text('Qiyam'), findsNothing);
  });

  // US-016 AC-2, D6: per-prayer colours; menstrual grey only for women.
  for (final female in [true, false]) {
    testWidgets('T13 By prayer colours (female: $female)', (t) async {
      await pumpHistory(
        t,
        prefs: {'female': female},
        seed: (m, r) async {
          await r.set('prayer', 'fajr', '2026-11-30', BoxState.ada);
          await r.set('prayer', 'dhuhr', '2026-11-30', BoxState.qada);
          await r.set('prayer', 'asr', '2026-11-30', BoxState.owed);
          await m.setMenstrual('2026-11-29', true);
        },
      );
      final d30 = idx('2026-11-30'), d29 = idx('2026-11-29');
      await byPrayer(t);
      final c = colors(t);
      expect(grid(t).colors[d30], c.dayOntime);
      expect(grid(t).marks[d30], DayMark.fill);
      expect(grid(t).colors[d29], female ? c.dayMenstrual : c.dayEmpty);
      await tap(t, find.text('Dhuhr'));
      expect(grid(t).colors[d30], c.dayMadeup);
      expect(grid(t).marks[d30], DayMark.dot);
      expect(labels(t)[d30], 'Monday, 30 November 2026, Dhuhr: Made up');
      await tap(t, find.text('Asr'));
      expect(grid(t).colors[d30], c.dayNone);
      expect(grid(t).marks[d30], DayMark.ring);
      await tap(t, find.text('Maghrib'));
      expect(grid(t).colors[d30], c.dayEmpty); // no box
      expect(grid(t).colors[idx('2026-12-03')], c.dayEmpty); // future
    });
  }

  // FR-013.1 AC-1, US-018 AC-1, D3: owed curve drops on the fill day; caption shows this month's change.
  testWidgets('T14 By days graph and "−2 this month"', (t) async {
    await pumpHistory(
      t,
      seed: (m, r) async {
        for (final d in ['2026-11-27', '2026-11-28']) {
          await r.set('prayer', 'fajr', d, BoxState.owed);
        }
        await r.set('prayer', 'dhuhr', '2026-11-29', BoxState.owed);
        await r.set('prayer', 'asr', '2026-11-30', BoxState.owed);
        await fill(r, 'fajr', 2);
        await r.db.update('qada_log', {'at': '2026-12-01T09:00:00'});
      },
    );
    expect(find.text('Qada left'), findsOneWidget);
    expect(find.text('−2 this month'), findsOneWidget);
    final s = series(t);
    expect(s.length, idx('2026-12-01') + 1);
    expect(s[idx('2026-11-26')], 0);
    expect(s[idx('2026-11-28')], 2);
    expect(s[idx('2026-11-30')], 4);
    expect(s.last, 2);
    final h = t.ensureSemantics();
    expect(find.bySemanticsLabel(RegExp('this month')), findsWidgets);
    h.dispose();
  });

  testWidgets('T14 boundary: nothing owed -> "0 this month", flat series', (
    t,
  ) async {
    await pumpHistory(t);
    expect(find.text('0 this month'), findsOneWidget);
    expect(series(t), everyElement(0));
  });

  testWidgets('T14 owed added this month -> "+1 this month"', (t) async {
    await pumpHistory(
      t,
      seed: (m, r) => r.set('prayer', 'isha', '2026-12-01', BoxState.owed),
    );
    expect(find.text('+1 this month'), findsOneWidget);
    expect(series(t).last, 1);
  });

  // FR-013.2 AC-1, US-018 AC-2: By prayer graph follows the selected prayer; Qiyam has no graph.
  testWidgets('T15 Asr tab graph; Qiyam tab hides the graph', (t) async {
    await pumpHistory(
      t,
      seed: (m, r) async {
        await r.set('prayer', 'asr', '2026-11-28', BoxState.owed);
        await r.set('prayer', 'asr', '2026-11-30', BoxState.owed);
        await r.set('prayer', 'fajr', '2026-11-29', BoxState.owed);
      },
    );
    await byPrayer(t);
    await tap(t, find.text('Asr'));
    expect(graphF, findsOneWidget);
    final s = series(t);
    expect(s[idx('2026-11-27')], 0);
    expect(s[idx('2026-11-28')], 1);
    expect(s[idx('2026-11-29')], 1); // fajr not counted
    expect(s.last, 2);
    await tap(t, find.text('Qiyam'));
    expect(graphF, findsNothing);
    expect(find.text('Qada left'), findsNothing);
    await tap(t, find.text('Fajr'));
    expect(graphF, findsOneWidget);
    expect(series(t).last, 1);
  });

  // US-015 AC-5, D5: the grid scrolls sideways from today; Earlier/Later page by 53 weeks.
  testWidgets('T17 sideways scroll and paging', (t) async {
    phone360(t);
    await pumpHistory(
      t,
      seed: (m, r) => r.set('prayer', 'fajr', '2026-11-30', BoxState.ada),
    );
    final scrollF = find
        .ancestor(of: gridF, matching: find.byType(SingleChildScrollView))
        .first;
    final scroll = t.widget<SingleChildScrollView>(scrollF);
    expect(scroll.scrollDirection, Axis.horizontal);
    expect(scroll.reverse, isTrue);
    ScrollPosition pos() => t
        .state<ScrollableState>(
          find.ancestor(of: gridF, matching: find.byType(Scrollable)).first,
        )
        .position;
    expect(pos().pixels, 0);
    expect(pos().maxScrollExtent, greaterThan(0));
    await t.drag(scrollF, const Offset(200, 0));
    await t.pumpAndSettle();
    expect(pos().pixels, greaterThan(0)); // earlier weeks revealed

    IconButton btn(String tip) => t.widget<IconButton>(
      find.ancestor(of: find.byTooltip(tip), matching: find.byType(IconButton)),
    );
    expect(btn('Later').onPressed, isNull);
    expect(btn('Earlier').onPressed, isNotNull);

    await tap(t, find.byTooltip('Earlier'));
    const from1 = '2024-11-25';
    expect(labels(t).length, 371);
    expect(labels(t)[0], 'Monday, 25 November 2024: No record');
    expect(
      labels(t)[idx('2025-11-30', from1)],
      'Sunday, 30 November 2025: No record',
    );
    expect(grid(t).today, -1);
    expect(btn('Later').onPressed, isNotNull);
    expect(btn('Earlier').onPressed, isNull); // this window has no boxes

    await tap(t, find.byTooltip('Later'));
    expect(
      labels(t)[idx('2026-11-30')],
      'Monday, 30 November 2026: All on time',
    );
    expect(btn('Later').onPressed, isNull);
  });

  testWidgets('T17 failure: no history -> Earlier disabled', (t) async {
    await pumpHistory(t);
    final b = t.widget<IconButton>(
      find.ancestor(
        of: find.byTooltip('Earlier'),
        matching: find.byType(IconButton),
      ),
    );
    expect(b.onPressed, isNull);
  });

  // FR-012.4 AC-1, US-017 AC-1/AC-2, ADR-014/ADR-019, NFR-005 AC-1 (sheet, not a screen).
  testWidgets('T18 edit a past day in the sheet', (t) async {
    final (_, repo) = await pumpHistory(
      t,
      seed: (m, r) =>
          r.set('prayer', 'fajr', '2026-11-30', BoxState.ada, generated: true),
    );
    final i = idx('2026-11-30');
    await tapCell(t, i);
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('Monday, 30 November 2026'), findsOneWidget);
    expect(
      find.descendant(of: key('edit-fajr'), matching: find.text('On time')),
      findsOneWidget,
    );
    // Only obligatory items are editable (D7): no Qiyam row.
    expect(key('edit-qiyam'), findsNothing);
    for (final p in obligatory) {
      expect(key('edit-$p'), findsOneWidget, reason: p);
    }

    await tap(t, key('edit-fajr'));
    expect(key('state-menstrual'), findsNothing); // male
    await tap(t, key('state-owed'));
    expect(await repo.get('prayer', 'fajr', '2026-11-30'), BoxState.owed);
    expect((await row(repo, 'fajr', '2026-11-30'))['generated'], 0);
    expect((await repo.owedCounts('prayer', ['fajr']))['fajr'], 1);
    expect(
      find.descendant(of: key('edit-fajr'), matching: find.text('Owed')),
      findsOneWidget,
    );

    await tap(t, key('edit-fajr'));
    await tap(t, key('state-qada'));
    expect(await repo.get('prayer', 'fajr', '2026-11-30'), BoxState.qada);
    expect(await repo.db.query('qada_log'), isEmpty); // an edit is not a fill
    expect((await repo.owedCounts('prayer', ['fajr']))['fajr'], 0);

    await closeSheet(t);
    expect(labels(t)[i], 'Monday, 30 November 2026: Made up');
  });

  testWidgets('T18 failure: today and empty closed cells open no sheet', (
    t,
  ) async {
    await pumpHistory(
      t,
      seed: (m, r) => r.set('prayer', 'fajr', '2026-11-30', BoxState.ada),
    );
    await tapCell(t, idx('2026-12-01')); // today
    expect(find.byType(BottomSheet), findsNothing);
    await tapCell(t, idx('2026-11-29')); // closed, no boxes
    expect(find.byType(BottomSheet), findsNothing);
    await tapCell(t, idx('2026-12-02')); // future
    expect(find.byType(BottomSheet), findsNothing);
  });

  testWidgets('T18 boundary: an unclosed yesterday is not editable', (t) async {
    await pumpHistory(
      t,
      prefs: {'lastChecked.prayer': '2026-11-29'},
      seed: (m, r) => r.set('prayer', 'fajr', '2026-11-30', BoxState.ada),
    );
    await tapCell(t, idx('2026-11-30'));
    expect(find.byType(BottomSheet), findsNothing);
  });

  // US-017 AC-3, FR-007.1 AC-1, FR-007.2, ADR-018: menstruation switch keeps ada, owed -> menstrual.
  testWidgets('T19 menstruation switch in the sheet (female)', (t) async {
    final (_, repo) = await pumpHistory(
      t,
      prefs: {'female': true},
      seed: (m, r) async {
        await r.set('prayer', 'fajr', '2026-11-30', BoxState.ada);
        await r.set('prayer', 'dhuhr', '2026-11-30', BoxState.owed);
      },
    );
    final i = idx('2026-11-30');
    await tapCell(t, i);
    expect(find.text('Menstruation day'), findsOneWidget);
    expect(
      find.text('Owed prayers on this day turn grey. Prayed ones stay.'),
      findsOneWidget,
    );
    expect(t.widget<SwitchListTile>(key('edit-menstrual')).value, isFalse);
    await tap(t, key('edit-menstrual'));
    expect(await repo.isMenstrual('2026-11-30'), isTrue);
    expect(await repo.get('prayer', 'dhuhr', '2026-11-30'), BoxState.menstrual);
    expect(await repo.get('prayer', 'fajr', '2026-11-30'), BoxState.ada);
    expect(t.widget<SwitchListTile>(key('edit-menstrual')).value, isTrue);
    await tap(t, key('edit-fajr'));
    expect(key('state-menstrual'), findsOneWidget);
    await tap(t, key('state-ada')); // keep fajr as is, close the menu
    await closeSheet(t);
    expect(labels(t)[i], 'Monday, 30 November 2026: Menstruation');
    expect(grid(t).colors[i], colors(t).dayMenstrual);

    await tapCell(t, i);
    await tap(t, key('edit-menstrual'));
    expect(await repo.isMenstrual('2026-11-30'), isFalse);
    expect(await repo.get('prayer', 'dhuhr', '2026-11-30'), BoxState.owed);
    expect(await repo.get('prayer', 'fajr', '2026-11-30'), BoxState.ada);
  });

  testWidgets('T19 male: no menstruation switch or menu entry', (t) async {
    await pumpHistory(
      t,
      seed: (m, r) => r.set('prayer', 'fajr', '2026-11-30', BoxState.owed),
    );
    await tapCell(t, idx('2026-11-30'));
    expect(key('edit-menstrual'), findsNothing);
    expect(find.text('Menstruation day'), findsNothing);
    await tap(t, key('edit-fajr'));
    expect(key('state-menstrual'), findsNothing);
    expect(key('state-ada'), findsOneWidget);
  });

  // NFR-004 / plan Security: a load error shows no exception text and does not crash.
  testWidgets('History load error shows no exception message', (t) async {
    final (_, repo) = await pumpApp(
      t,
      prefs: {'lastChecked.prayer': '2026-11-30'},
    );
    await repo.db.close();
    await openHistory(t);
    expect(t.takeException(), isNull);
    expect(gridF, findsNothing);
    for (final s in ['Exception', 'database', 'closed', 'SELECT']) {
      expect(find.textContaining(s), findsNothing, reason: s);
    }
  });

  // NFR-004 / plan Security + W-2: the error view offers a retry button that recovers once the cause is gone.
  testWidgets('History load error: retry button recovers', (t) async {
    final (_, repo) = await pumpApp(
      t,
      prefs: {'lastChecked.prayer': '2026-11-30'},
      seed: (m, r) => r.set('prayer', 'fajr', '2026-11-30', BoxState.ada),
    );
    // A missing table makes every load query fail; renaming it back removes the cause.
    await repo.db.execute('ALTER TABLE box RENAME TO box_hidden');
    await openHistory(t);
    expect(t.takeException(), isNull);
    expect(gridF, findsNothing);
    final retry = find.byIcon(Icons.refresh);
    expect(retry, findsOneWidget);
    final tip = MaterialLocalizations.of(t.element(retry))
        .refreshIndicatorSemanticLabel;
    expect(find.byTooltip(tip), findsOneWidget);
    for (final s in ['Exception', 'box_hidden', 'no such table', 'SELECT']) {
      expect(find.textContaining(s), findsNothing, reason: s);
    }

    // Failure path: retrying while the cause persists stays on the error view, no crash.
    await tap(t, retry);
    expect(t.takeException(), isNull);
    expect(gridF, findsNothing);
    expect(retry, findsOneWidget);

    await repo.db.execute('ALTER TABLE box_hidden RENAME TO box');
    await tap(t, retry);
    expect(t.takeException(), isNull);
    expect(retry, findsNothing);
    expect(gridF, findsOneWidget);
    expect(
      labels(t)[idx('2026-11-30')],
      'Monday, 30 November 2026: All on time',
    );
  });

  // D7 / W-1: a manual edit to Owed drops the fill's qada_log row; Today's undo cannot revert it.
  testWidgets('W-1 sheet edit after a fill: Owed is not undone', (t) async {
    final (_, repo) = await pumpHistory(
      t,
      seed: (m, r) async {
        await r.set('prayer', 'fajr', '2026-11-30', BoxState.owed);
        await fill(r, 'fajr', 1); // Today's tap: logs a fill
      },
    );
    expect(await repo.db.query('qada_log'), hasLength(1));
    await tapCell(t, idx('2026-11-30'));
    await tap(t, key('edit-fajr'));
    await tap(t, key('state-owed'));
    expect(await repo.get('prayer', 'fajr', '2026-11-30'), BoxState.owed);
    expect(
      await repo.db.query(
        'qada_log',
        where: 'module=? AND item=? AND box_date=?',
        whereArgs: ['prayer', 'fajr', '2026-11-30'],
      ),
      isEmpty,
    );
    expect(await repo.undoLastFill('prayer', 'fajr'), isFalse);
    expect(await repo.get('prayer', 'fajr', '2026-11-30'), BoxState.owed);
  });

  // D7 / W-1: fill, then Owed and Made up via the sheet -> no log row, undo leaves it qada,
  // and owedDeltas dates the make-up at the box date (net zero), not at the old fill.
  testWidgets('W-1 sheet Owed then Made up after a fill: not undone', (
    t,
  ) async {
    final (_, repo) = await pumpHistory(
      t,
      seed: (m, r) async {
        await r.set('prayer', 'fajr', '2026-11-30', BoxState.owed);
        await fill(r, 'fajr', 1);
        await r.db.update('qada_log', {'at': '2026-12-01T09:00:00'});
      },
    );
    // Precondition: the fill is dated 2026-12-01 in owedDeltas.
    expect((await repo.owedDeltas('prayer'))['fajr'], {
      '2026-11-30': 1,
      '2026-12-01': -1,
    });
    await tapCell(t, idx('2026-11-30'));
    await tap(t, key('edit-fajr'));
    await tap(t, key('state-owed'));
    await tap(t, key('edit-fajr'));
    await tap(t, key('state-qada'));
    expect(await repo.get('prayer', 'fajr', '2026-11-30'), BoxState.qada);
    expect(
      await repo.db.query(
        'qada_log',
        where: 'module=? AND item=? AND box_date=?',
        whereArgs: ['prayer', 'fajr', '2026-11-30'],
      ),
      isEmpty,
    );
    expect(await repo.owedDeltas('prayer'), isNot(contains('fajr')));
    expect(await repo.undoLastFill('prayer', 'fajr'), isFalse);
    expect(await repo.get('prayer', 'fajr', '2026-11-30'), BoxState.qada);
    await closeSheet(t);
    expect(series(t).last, 0);
  });

  // NFR-005 (owner 360x760 target): no overflow; graph above the NavigationBar; 48dp controls.
  const byPrayerText = {
    'en': 'By prayer',
    'uz': 'Namozlar böyiça',
    'ru': 'По намазам',
  };
  for (final loc in byPrayerText.keys) {
    testWidgets('T20 History fits 360x760 ($loc)', (t) async {
      phone360(t);
      await pumpHistory(
        t,
        prefs: {'female': true, 'locale': loc},
        seed: (m, r) => r.set('prayer', 'fajr', '2026-11-30', BoxState.owed),
      );
      expect(t.takeException(), isNull);
      final card = find.ancestor(of: graphF, matching: find.byType(Card)).first;
      expect(t.getBottomLeft(card).dy, lessThanOrEqualTo(760 - 80));
      expect(
        t.getSize(find.byType(SegmentedButton<bool>)).height,
        greaterThanOrEqualTo(48),
      );
      final buttons = find.byType(IconButton);
      expect(buttons, findsAtLeastNWidgets(2)); // Earlier, Later
      for (var b = 0; b < buttons.evaluate().length; b++) {
        final s = t.getSize(buttons.at(b));
        expect(s.height, greaterThanOrEqualTo(48));
        expect(s.width, greaterThanOrEqualTo(48));
      }

      await tap(t, find.text(byPrayerText[loc]!));
      expect(t.takeException(), isNull);
      expect(t.getSize(find.byType(TabBar)).height, greaterThanOrEqualTo(48));

      await tapCell(t, idx('2026-11-30'));
      expect(t.takeException(), isNull);
      for (final p in obligatory) {
        expect(
          t.getSize(key('edit-$p')).height,
          greaterThanOrEqualTo(48),
          reason: p,
        );
      }
    });
  }
}
