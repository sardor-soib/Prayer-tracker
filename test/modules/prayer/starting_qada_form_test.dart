import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prayer_tracker/core/box.dart';
import 'package:prayer_tracker/core/box_repo.dart';
import 'package:prayer_tracker/modules/prayer/prayer_module.dart';
import 'package:prayer_tracker/modules/prayer/starting_qada.dart';
import 'package:prayer_tracker/modules/prayer/starting_qada_form.dart';

import '../../helpers/db.dart';
import '../../helpers/pump.dart';

/// PLAN-008 Step 1 (D10). The plan names no keys; these match starting_qada_form.dart:
/// method segments are tapped by their en/uz labels; fields `starting-years`, `starting-days`,
/// `starting-bulugh`, `starting-<item>`; date tiles `starting-birth`, `starting-praying-start`;
/// buttons `starting-confirm`, `starting-skip`; redo dialog `starting-redo-cancel`, `starting-redo-ok`.
DateTime clock() => DateTime(2026, 12, 1, 14);

/// A tall view so a lazy list builds every field, preview line and button.
void tall(WidgetTester t) {
  t.view.physicalSize = const Size(800, 3000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

/// Setup mode: the form as a page body, as SetupFlow shows it. Returns how often onDone ran.
Future<List<int>> openSetupForm(WidgetTester t, PrayerModule m) async {
  final done = <int>[];
  Navigator.of(t.element(find.byType(NavigationBar))).push(
    MaterialPageRoute<void>(
      builder: (_) => Scaffold(
        body: StartingQadaForm(
          module: m,
          clock: clock,
          onDone: () async => done.add(1),
        ),
      ),
    ),
  );
  await t.pumpAndSettle();
  return done;
}

/// Redo mode: the full-height sheet the Settings section opens (D10).
Future<void> openRedoForm(WidgetTester t, PrayerModule m) async {
  showStartingQadaRedo(t.element(find.byType(NavigationBar)), m, clock);
  await t.pumpAndSettle();
}

bool enabled(WidgetTester t, String k) => t
    .widget<ButtonStyleButton>(
      find
          .descendant(
            of: key(k),
            matching: find.bySubtype<ButtonStyleButton>(),
            matchRoot: true,
          )
          .first,
    )
    .enabled;

Future<void> type(WidgetTester t, String k, String text) async {
  await t.enterText(key(k), text);
  await t.pumpAndSettle();
}

/// The picker may open in calendar or input mode; switch to input if needed.
Future<void> toInput(WidgetTester t) async {
  final toggle = find.byTooltip('Switch to input');
  if (toggle.evaluate().isEmpty) return;
  await t.tap(toggle);
  await t.pumpAndSettle();
}

const tooMany = 'That is more than 100 years. Check the numbers.';

final dateField = find.descendant(
  of: find.byType(DatePickerDialog),
  matching: find.byType(TextField),
);

/// Submits [mdy] through showDatePicker's input mode (en `MM/dd/yyyy`); an out-of-range date keeps it open.
Future<void> pickDate(WidgetTester t, String k, String mdy) async {
  await tap(t, key(k));
  await toInput(t);
  await t.enterText(dateField, mdy);
  await t.tap(find.text('OK'));
  await t.pumpAndSettle();
}

Future<Box?> boxAt(BoxRepo r, String item, String date) async {
  final bs = await r.range('prayer', date, date);
  return bs.where((b) => b.item == item).firstOrNull;
}

Future<List<Box>> allBoxes(BoxRepo r) =>
    r.range('prayer', '1900-01-01', '2100-01-01');

const fard = ['Fajr', 'Dhuhr', 'Asr', 'Maghrib', 'Isha'];

void main() {
  setUpAll(useFfiNoIsolate);

  // FR-008.5 AC-1, US-011 AC-1: Years needs a number; the live preview covers each qada item, never Qiyam.
  testWidgets('Q1 Years: empty disables Confirm; 2 previews 730 per item', (
    t,
  ) async {
    tall(t);
    final (m, repo) = await pumpApp(t);
    await openSetupForm(t, m);
    await tap(t, find.text('Years'));
    expect(enabled(t, 'starting-confirm'), isFalse);
    expect(find.textContaining(' owed'), findsNothing);

    await type(t, 'starting-years', '2');
    for (final p in [...fard, 'Witr']) {
      expect(find.text('$p: 730 owed'), findsOneWidget, reason: p);
    }
    expect(find.textContaining('Qiyam'), findsNothing);
    expect(enabled(t, 'starting-confirm'), isTrue);
    expect(await allBoxes(repo), isEmpty); // the preview writes nothing

    // boundary: 0 parses (Confirm on); 100 years uses the decimal pattern
    await type(t, 'starting-years', '0');
    expect(find.text('Fajr: 0 owed'), findsOneWidget);
    expect(enabled(t, 'starting-confirm'), isTrue);
    await type(t, 'starting-years', '100');
    expect(find.text('Fajr: 36,500 owed'), findsOneWidget);

    // failure: cleared again -> no preview, Confirm off
    await type(t, 'starting-years', '');
    expect(find.textContaining(' owed'), findsNothing);
    expect(enabled(t, 'starting-confirm'), isFalse);
  });

  // FR-008.1 AC-3, US-010 AC-5: no method pre-selected, every field empty, Confirm disabled.
  testWidgets('Q2 nothing pre-selected and every field starts empty', (
    t,
  ) async {
    tall(t);
    final (m, _) = await pumpApp(t);
    await openSetupForm(t, m);
    final seg = t.widget(find.bySubtype<SegmentedButton>()) as SegmentedButton;
    expect(seg.selected, isEmpty);
    expect(enabled(t, 'starting-confirm'), isFalse);

    for (final method in ['By age', 'Years', 'Days', 'Per prayer']) {
      await tap(t, find.text(method));
      for (final e in t.widgetList<EditableText>(find.byType(EditableText))) {
        expect(e.controller.text, isEmpty, reason: method);
      }
      expect(find.textContaining(' owed'), findsNothing, reason: method);
      expect(enabled(t, 'starting-confirm'), isFalse, reason: method);
    }
  });

  // FR-008.7 AC-1, US-010 AC-6: invalid counts never enable Confirm (untrusted input, security).
  testWidgets('Q3 invalid Days and bulugh outside 1..99 disable Confirm', (
    t,
  ) async {
    tall(t);
    final (m, repo) = await pumpApp(t);
    await openSetupForm(t, m);
    await tap(t, find.text('Days'));
    for (final bad in ['-5', '1.5', 'abc', '1234567890', '٣', ' ']) {
      await type(t, 'starting-days', bad);
      expect(enabled(t, 'starting-confirm'), isFalse, reason: bad);
      expect(find.textContaining(' owed'), findsNothing, reason: bad);
    }
    await type(t, 'starting-days', '999999999'); // 9 digits: parses
    expect(enabled(t, 'starting-confirm'), isTrue);

    await tap(t, find.text('By age'));
    await pickDate(t, 'starting-birth', '01/01/1990');
    await pickDate(t, 'starting-praying-start', '01/01/2010');
    for (final (bulugh, ok) in [
      ('15', true),
      ('1', true),
      ('99', true),
      ('0', false),
      ('100', false),
      ('-1', false),
      ('', false),
    ]) {
      await type(t, 'starting-bulugh', bulugh);
      expect(enabled(t, 'starting-confirm'), ok, reason: 'bulugh $bulugh');
    }
    expect(await allBoxes(repo), isEmpty);
  });

  // FR-008.4 AC-1, US-010 AC-3: per prayer counts; the newest n days owed, the rest of the span qada.
  testWidgets('Q4 Per prayer Fajr 10, Asr 4 -> owed 10/4, 6 older Asr qada', (
    t,
  ) async {
    tall(t);
    final (m, repo) = await pumpApp(t);
    final done = await openSetupForm(t, m);
    await tap(t, find.text('Per prayer'));
    for (final i in ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha', 'witr']) {
      await type(t, 'starting-$i', '0');
    }
    await type(t, 'starting-fajr', '10');
    // failure: one field empty keeps Confirm off
    await type(t, 'starting-asr', '');
    expect(enabled(t, 'starting-confirm'), isFalse);
    await type(t, 'starting-asr', '4');
    expect(find.text('Fajr: 10 owed'), findsOneWidget);
    expect(find.text('Asr: 4 owed'), findsOneWidget);
    expect(find.text('Dhuhr: 0 owed'), findsOneWidget);
    expect(await allBoxes(repo), isEmpty); // nothing before Confirm (FR-008.5)

    await tap(t, key('starting-confirm'));
    expect(done, [1]);
    expect(await repo.owedCounts('prayer', ['fajr', 'asr', 'dhuhr']), {
      'fajr': 10,
      'asr': 4,
      'dhuhr': 0,
    });
    final asrQada = [
      for (final b in await allBoxes(repo))
        if (b.item == 'asr' && b.state == BoxState.qada) b.date,
    ]..sort();
    expect(asrQada, [
      '2026-11-21',
      '2026-11-22',
      '2026-11-23',
      '2026-11-24',
      '2026-11-25',
      '2026-11-26',
    ]);
    expect(await repo.get('prayer', 'asr', '2026-11-27'), BoxState.owed);
  });

  // FR-006.1, CLAUDE.md invariant: Witr off -> no Witr field or line; Qiyam is never owed.
  testWidgets('Q5 Witr off: no Witr field and no Witr preview line', (t) async {
    tall(t);
    final (m, _) = await pumpApp(t, prefs: {'witr': false});
    await openSetupForm(t, m);
    await tap(t, find.text('Per prayer'));
    expect(key('starting-fajr'), findsOneWidget);
    expect(key('starting-witr'), findsNothing);
    expect(key('starting-qiyam'), findsNothing);
    await tap(t, find.text('Years'));
    await type(t, 'starting-years', '2');
    expect(find.text('Isha: 730 owed'), findsOneWidget);
    expect(find.textContaining('Witr'), findsNothing);
    expect(find.textContaining('Qiyam'), findsNothing);
  });

  // FR-008.1 AC-1, US-010 AC-1: by age = days from (birth + bulugh) to praying start.
  testWidgets('Q6 By age 1990-01-01, bulugh 15, start 2010-01-01 -> 1,826', (
    t,
  ) async {
    tall(t);
    final (m, repo) = await pumpApp(t);
    final done = await openSetupForm(t, m);
    await tap(t, find.text('By age'));
    await pickDate(t, 'starting-birth', '01/01/1990');
    await pickDate(t, 'starting-praying-start', '01/01/2010');
    expect(enabled(t, 'starting-confirm'), isFalse); // bulugh still empty
    await type(t, 'starting-bulugh', '15');
    expect(find.text('Fajr: 1,826 owed'), findsOneWidget);
    expect(find.text('Witr: 1,826 owed'), findsOneWidget);
    expect(enabled(t, 'starting-confirm'), isTrue);

    // boundary (FR-008.7 AC-2): start before adulthood owes 0, never negative
    await pickDate(t, 'starting-praying-start', '12/31/2004');
    expect(find.text('Fajr: 0 owed'), findsOneWidget);

    // failure: the picker refuses a date after clock() (lastDate)
    await pickDate(t, 'starting-birth', '12/02/2026');
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();

    // FR-008.1 AC-1, spec §4 (review W-2): Confirm writes ada from praying start to firstDay-1, owed before it
    await pickDate(t, 'starting-praying-start', '01/01/2010');
    await tap(t, key('starting-confirm'));
    expect(done, [1]);
    expect(m.settings.firstDay, '2026-12-01');
    for (final (date, state) in [
      ('2010-01-01', BoxState.ada),
      ('2026-11-30', BoxState.ada),
      ('2009-12-31', BoxState.owed),
      ('2005-01-01', BoxState.owed),
    ]) {
      final b = await boxAt(repo, 'fajr', date);
      expect(b?.state, state, reason: date);
      expect(b?.generated, isTrue, reason: date);
    }
    expect(await boxAt(repo, 'fajr', '2004-12-31'), isNull);
    expect(await boxAt(repo, 'fajr', '2026-12-01'), isNull);
    expect((await repo.owedCounts('prayer', ['fajr']))['fajr'], 1826);
  });

  // US-011 AC-3, FR-008.8, ADR-019, NFR-002: redo asks first; it keeps recorded boxes and made-up count.
  testWidgets(
    'Q7 redo: Cancel writes nothing; Confirm replaces, keeps progress',
    (t) async {
      tall(t);
      final (m, repo) = await pumpApp(
        t,
        seed: (m, r) async {
          await m.applyStartingQada(
            owedByDays(5, m.qadaItems(m.settings).toList()),
            now: clock(),
          );
          await r.set(
            'prayer',
            'dhuhr',
            '2026-11-29',
            BoxState.ada,
          ); // recorded
          await r.fillLatestOwed('prayer', 'fajr'); // fajr 2026-11-30 made up
        },
      );
      expect(textOf(t, 'qada-count-fajr'), '4');
      expect(textOf(t, 'qada-count-dhuhr'), '4');
      expect(textOf(t, 'qada-total'), '28 left');

      await openRedoForm(t, m);
      expect(key('starting-skip'), findsNothing); // no Skip in redo (D10)
      await tap(t, find.text('Days'));
      await type(t, 'starting-days', '3');

      await tap(t, key('starting-confirm'));
      expect(find.text('Replace starting qada?'), findsOneWidget);
      await tap(t, key('starting-redo-cancel'));
      expect(find.byType(AlertDialog), findsNothing);
      expect(await repo.owedCounts('prayer', ['fajr', 'dhuhr', 'asr']), {
        'fajr': 4,
        'dhuhr': 4,
        'asr': 5,
      });
      expect(await repo.get('prayer', 'asr', '2026-11-26'), BoxState.owed);

      await tap(t, key('starting-confirm'));
      await tap(t, key('starting-redo-ok'));
      expect(await repo.get('prayer', 'dhuhr', '2026-11-29'), BoxState.ada);
      expect(await repo.get('prayer', 'fajr', '2026-11-30'), BoxState.qada);
      expect(await repo.get('prayer', 'asr', '2026-11-26'), isNull);
      expect(await repo.owedCounts('prayer', ['fajr', 'dhuhr', 'asr']), {
        'fajr': 2,
        'dhuhr': 2,
        'asr': 3,
      });
      // start.run() reloaded Today
      expect(textOf(t, 'qada-count-fajr'), '2');
      expect(textOf(t, 'qada-count-dhuhr'), '2');
      expect(textOf(t, 'qada-count-asr'), '3');
      expect(textOf(t, 'qada-total'), '16 left');
    },
  );

  // FR-008.10: over kMaxStartingDays the ArgumentError is shown inline and nothing is written.
  testWidgets(
    'Q8 over kMaxStartingDays -> startingTooMany; exactly kMax is written',
    (t) async {
      tall(t);
      final (m, repo) = await pumpApp(t);
      final done = await openSetupForm(t, m);
      await tap(t, find.text('Days'));
      await type(t, 'starting-days', '40000');
      await tap(t, key('starting-confirm'));
      expect(find.text(tooMany), findsOneWidget);
      expect(done, isEmpty);
      expect(await allBoxes(repo), isEmpty);

      // boundary: one day over the limit is refused the same way
      await type(t, 'starting-days', '${kMaxStartingDays + 1}');
      expect(find.text(tooMany), findsNothing); // typing clears the old error
      await tap(t, key('starting-confirm'));
      expect(find.text(tooMany), findsOneWidget);
      expect(done, isEmpty);
      expect(await allBoxes(repo), isEmpty);

      // boundary: exactly kMaxStartingDays is written
      await type(t, 'starting-days', '$kMaxStartingDays');
      await tap(t, key('starting-confirm'));
      expect(find.text(tooMany), findsNothing);
      expect(done, [1]);
      expect(await repo.owedCounts('prayer', ['fajr', 'witr']), {
        'fajr': kMaxStartingDays,
        'witr': kMaxStartingDays,
      });
    },
  );

  // FR-008.7, review B-1: praying start can't be after firstDay (generateHistory would refuse it).
  testWidgets('Q11 praying-start picker ends at firstDay', (t) async {
    tall(t);
    final (m, _) = await pumpApp(t, prefs: {'firstDay': '2026-11-28'});
    await openRedoForm(t, m);
    await tap(t, find.text('By age'));
    await pickDate(t, 'starting-praying-start', '11/29/2026');
    expect(find.byType(DatePickerDialog), findsOneWidget); // refused
    await t.enterText(dateField, '11/28/2026');
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(
      find.byType(DatePickerDialog),
      findsNothing,
    ); // firstDay itself allowed
  });

  // FR-008.7, review B-1: without firstDay the limit is prayerDay(clock()); no times, so midnight.
  testWidgets('Q11b no firstDay: praying-start picker ends at 12/01', (
    t,
  ) async {
    tall(t);
    final (m, _) = await pumpApp(t);
    await m.settings.p.remove(
      'firstDay',
    ); // the start chain set it; setup has none yet
    await openSetupForm(t, m);
    await tap(t, find.text('By age'));
    await pickDate(t, 'starting-praying-start', '12/02/2026');
    expect(find.byType(DatePickerDialog), findsOneWidget); // refused
    await t.enterText(dateField, '12/01/2026');
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsNothing);
    expect(m.settings.firstDay, isNull); // picking writes nothing
  });

  // FR-018.1, NFR-007: the preview follows the app language.
  testWidgets('Q9 uz preview: Bomdod: 730 ta qazo', (t) async {
    tall(t);
    final (m, _) = await pumpApp(t, prefs: {'locale': 'uz'});
    await openSetupForm(t, m);
    await tap(t, find.text('Yillar'));
    await type(t, 'starting-years', '2');
    expect(find.text('Bomdod: 730 ta qazo'), findsOneWidget);
    expect(find.textContaining(' owed'), findsNothing);
  });

  // US-011 AC-4: Skip in setup ends the step with nothing written.
  testWidgets('Q10 Skip in setup -> onDone, zero boxes', (t) async {
    tall(t);
    final (m, repo) = await pumpApp(t);
    final done = await openSetupForm(t, m);
    await tap(t, find.text('Years'));
    await type(t, 'starting-years', '2'); // typed but not confirmed
    await tap(t, key('starting-skip'));
    expect(done, [1]);
    expect(await allBoxes(repo), isEmpty);
  });

  // FR-003.1 AC-1, FR-008, PLAN-010 D2: setup awaits prepare before reading the prayer day, so a
  // starting qada confirmed at 03:00 (before Fajr 06:01) ends the day before prayer day 2026-12-01.
  testWidgets(
    'V3 setup before Fajr: prepare runs first, firstDay is the prayer day',
    (t) async {
      tall(t);
      DateTime at3() => DateTime(2026, 12, 2, 3);
      final (m, repo) = await pumpApp(t, now: at3());
      await m.settings.p.remove(
        'firstDay',
      ); // as in setup, where the start chain has not run yet
      final d = DateTime(2026, 12, 2);
      final dec2 = DayTimes(
        '2026-12-02',
        d.add(const Duration(hours: 6, minutes: 1)),
        d.add(const Duration(hours: 7, minutes: 30)),
        d.add(const Duration(hours: 12, minutes: 21)),
        d.add(const Duration(hours: 14, minutes: 57)),
        d.add(const Duration(hours: 17, minutes: 11)),
        d.add(const Duration(hours: 18, minutes: 35)),
        d.add(const Duration(hours: 26, minutes: 52)),
      );
      var prepared = 0;
      // Held open so Confirm must wait for it (D2); times only exist once it completes, as with an empty cache.
      final refresh = Completer<void>();
      final pm = PrayerModule(
        repo,
        m.settings,
        (date) async => refresh.isCompleted && date == dec2.date ? dec2 : null,
      );
      final done = <int>[];
      Navigator.of(t.element(find.byType(NavigationBar))).push(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            body: StartingQadaForm(
              module: pm,
              clock: at3,
              prepare: () {
                prepared++;
                return refresh.future;
              },
              onDone: () async => done.add(1),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      await tap(t, find.text('Per prayer'));
      for (final i in ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha', 'witr']) {
        await type(t, 'starting-$i', '0');
      }
      await type(t, 'starting-fajr', '1');
      await t.ensureVisible(key('starting-confirm'));
      await t.tap(key('starting-confirm'));
      await t.pump();
      expect(done, isEmpty); // _confirm waits for the refresh
      expect(await allBoxes(repo), isEmpty);
      refresh.complete();
      await t.pumpAndSettle();

      expect(done, [1]);
      expect(prepared, 1); // once per form
      expect(m.settings.firstDay, '2026-12-01');
      final fajr = [
        for (final b in await allBoxes(repo))
          if (b.item == 'fajr') b.date,
      ]..sort();
      expect(fajr.last, '2026-11-30');
      expect(await repo.get('prayer', 'fajr', '2026-11-30'), BoxState.owed);
      expect(
        (await allBoxes(repo)).where((b) => b.date == '2026-12-01'),
        isEmpty,
      );
    },
  );
}
