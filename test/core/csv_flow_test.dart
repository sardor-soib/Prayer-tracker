import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prayer_tracker/core/box.dart';
import 'package:prayer_tracker/core/box_repo.dart';
import 'package:prayer_tracker/core/csv.dart';
import 'package:prayer_tracker/core/csv_actions.dart';
import 'package:prayer_tracker/core/history/grid_painter.dart';
import 'package:prayer_tracker/modules/prayer/prayer_module.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/db.dart';
import '../helpers/pump.dart';

// PLAN-006 F1-F7: History ⋮ menu, export and import flows through a fake CsvFiles seam (D2).
// Clock 2026-12-01 14:00; the History grid window starts 2025-12-01.
class FakeFiles extends CsvFiles {
  String? name, csv;
  Object? shareError;
  Uint8List? toPick;
  Object? pickError;

  @override
  Future<void> share(String n, String c) async {
    if (shareError != null) throw shareError!;
    name = n;
    csv = c;
  }

  @override
  Future<Uint8List?> pick() async {
    if (pickError != null) throw pickError!;
    return toPick;
  }
}

final known = {'prayer': allPrayers.toSet()};
const obligatory = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha', 'witr'];
const invalidMsg = "This file can't be imported. Nothing was changed.";

/// The F3 file: three boxes, 11-29 flagged.
const validCsv =
    'module,date,item,state,menstrual,generated\n'
    'prayer,2026-11-29,asr,qada,1,1\n'
    'prayer,2026-11-30,dhuhr,ada,0,0\n'
    'prayer,2026-11-30,fajr,owed,0,0\n';
const fileBoxes = [
  Box('prayer', 'asr', '2026-11-29', BoxState.qada, generated: true),
  Box('prayer', 'dhuhr', '2026-11-30', BoxState.ada),
  Box('prayer', 'fajr', '2026-11-30', BoxState.owed),
];

Uint8List bytes(String s) => Uint8List.fromList(utf8.encode(s));

int idx(String date) =>
    DateTime.parse('${date}T00:00:00Z')
        .difference(DateTime.parse('2025-12-01T00:00:00Z'))
        .inDays;
List<String?> labels(WidgetTester t) =>
    (t
                .widget<CustomPaint>(
                  find.byWidgetPredicate(
                    (w) => w is CustomPaint && w.painter is GridPainter,
                  ),
                )
                .painter
            as GridPainter)
        .labels;

void phone360(WidgetTester t) {
  t.view.devicePixelRatio = 1;
  t.view.physicalSize = const Size(360, 760);
  t.view.padding = const FakeViewPadding(top: 24, bottom: 24);
  addTearDown(t.view.reset);
}

/// Every row of box, qada_log and day, ordered.
Future<List<List<Map<String, Object?>>>> snapshot(BoxRepo r) async => [
  await r.db.query('box', orderBy: 'module, item, date'),
  await r.db.query('qada_log', orderBy: 'id'),
  await r.db.query('day', orderBy: 'date'),
];

/// Old history: 11-30 all on time, fajr owed 11-27/11-28, dhuhr 11-26 made up (qada_log), 11-28 flagged.
Future<void> seedOld(PrayerModule m, BoxRepo r) async {
  for (final p in obligatory) {
    await r.set('prayer', p, '2026-11-30', BoxState.ada);
  }
  await r.set('prayer', 'fajr', '2026-11-27', BoxState.owed);
  await r.set('prayer', 'fajr', '2026-11-28', BoxState.owed);
  await r.set('prayer', 'dhuhr', '2026-11-26', BoxState.owed);
  await r.fillLatestOwed('prayer', 'dhuhr');
  await r.setMenstrual('2026-11-28', true);
}

/// App at 360x760 on the History tab, yesterday closed.
Future<(PrayerModule, BoxRepo)> pumpHistory(
  WidgetTester t,
  FakeFiles files, {
  Map<String, Object> prefs = const {},
  Future<void> Function(PrayerModule m, BoxRepo repo)? seed,
}) async {
  phone360(t);
  final r = await pumpApp(
    t,
    files: files,
    prefs: {'lastChecked.prayer': '2026-11-30', ...prefs},
    seed: seed,
  );
  await tap(t, find.byIcon(Icons.grid_view));
  return r;
}

Future<void> menu(WidgetTester t, String item) async {
  await tap(t, key('history-menu'));
  await tap(t, key(item));
}

void main() {
  // Review W-1 / NFR-002: a file with unknown size is streamed and rejected once past the cap, never fully loaded.
  test('W-1 readCapped stops at the cap', () async {
    var pulled = 0;
    Stream<List<int>> chunks(int n) async* {
      for (var i = 0; i < n; i++) {
        pulled++;
        yield List.filled(1024, 65);
      }
    }

    expect((await readCapped(chunks(3), 3 * 1024)).length, 3 * 1024); // exactly the cap is fine
    pulled = 0;
    await expectLater(readCapped(chunks(1000), 4 * 1024), throwsStateError);
    expect(pulled, 5); // stopped right after passing the cap
    expect(await readCapped(const Stream.empty(), 10), isEmpty);
  });

  setUpAll(useFfiNoIsolate);

  // FR-012.5 AC-1, NFR-006: the ⋮ menu is in both views, labelled, with a 48dp target.
  testWidgets('F1 History menu in By days and By prayer', (t) async {
    await pumpHistory(t, FakeFiles());
    for (final view in ['By days', 'By prayer']) {
      if (view == 'By prayer') await tap(t, find.text('By prayer'));
      expect(key('history-menu'), findsOneWidget, reason: view);
      expect(
        find.descendant(
          of: key('history-menu'),
          matching: find.byTooltip('Export or import'),
        ),
        findsOneWidget,
        reason: view,
      );
      final s = t.getSize(key('history-menu'));
      expect(s.width, greaterThanOrEqualTo(48), reason: view);
      expect(s.height, greaterThanOrEqualTo(48), reason: view);
      await tap(t, key('history-menu'));
      expect(find.text('Export history'), findsOneWidget, reason: view);
      expect(find.text('Import history'), findsOneWidget, reason: view);
      expect(key('menu-export'), findsOneWidget, reason: view);
      expect(key('menu-import'), findsOneWidget, reason: view);
      await t.tapAt(const Offset(2, 2)); // dismiss the menu
      await t.pumpAndSettle();
      expect(find.text('Export history'), findsNothing, reason: view);
    }
  });

  // FR-016.3 AC-1, US-022 AC-1/AC-2, NFR-004 AC-4: export hands the whole history to the share seam.
  testWidgets('F2 export shares all boxes and flags', (t) async {
    final f = FakeFiles();
    final (_, repo) = await pumpHistory(
      t,
      f,
      prefs: {'female': true},
      seed: (m, r) async {
        await r.set('prayer', 'fajr', '2026-11-29', BoxState.ada);
        await r.set('prayer', 'asr', '2026-11-29', BoxState.owed);
        await r.set(
          'prayer',
          'dhuhr',
          '2026-11-30',
          BoxState.owed,
          generated: true,
        );
        await r.set('prayer', 'isha', '2026-11-30', BoxState.qada);
        await r.setMenstrual('2026-11-29', true);
      },
    );
    expect(f.csv, isNull); // nothing leaves without a tap
    await menu(t, 'menu-export');
    expect(f.name, 'prayer-history-2026-12-01.csv');
    final p = parseCsv(f.csv!, known);
    expect(p, isNotNull);
    expect(p!.boxes, await repo.range('prayer', '0000-01-01', '9999-12-31'));
    expect(
      p.boxes,
      contains(
        const Box(
          'prayer',
          'dhuhr',
          '2026-11-30',
          BoxState.owed,
          generated: true,
        ),
      ),
    );
    expect(p.menstrual, await repo.menstrualDates('0000-01-01', '9999-12-31'));
    expect(p.menstrual, {'2026-11-29'});
    expect(find.byType(SnackBar), findsNothing);
  });

  // FR-016.3, D8: a share failure shows one fixed error and does not crash.
  testWidgets('F2 failure: share throws -> "Could not export history."', (
    t,
  ) async {
    final f = FakeFiles()..shareError = Exception('boom /data/secret');
    await pumpHistory(t, f);
    await menu(t, 'menu-export');
    expect(t.takeException(), isNull);
    expect(find.text('Could not export history.'), findsOneWidget);
    expect(find.textContaining('boom'), findsNothing);
  });

  // FR-017.1 AC-1, FR-017.4 AC-1, US-023 AC-1/AC-2/AC-4, OQ-1 default: confirm -> atomic replace.
  testWidgets('F3 import replaces history after confirmation', (t) async {
    final f = FakeFiles()..toPick = bytes(validCsv);
    final (_, repo) = await pumpHistory(
      t,
      f,
      prefs: {'female': true, 'firstDay': '2026-11-01'},
      seed: seedOld,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(
      labels(t)[idx('2026-11-30')],
      'Monday, 30 November 2026: All on time',
    );
    await tap(t, find.byIcon(Icons.today));
    expect(textOf(t, 'qada-count-fajr'), '2');
    await tap(t, find.byIcon(Icons.grid_view));

    await menu(t, 'menu-import');
    expect(find.text('Replace history?'), findsOneWidget);
    expect(
      find.text('This replaces your current history. This cannot be undone.'),
      findsOneWidget,
    );
    expect(find.text('Records in the file: 3'), findsOneWidget);
    expect(find.text("Days after the file's last date stay unrecorded."), findsOneWidget); // PLAN-010 V13, W-6
    expect(
      find.descendant(
        of: key('import-replace'),
        matching: find.text('Replace history'),
      ),
      findsOneWidget,
    );
    await tap(t, key('import-replace'));

    expect(find.byType(AlertDialog), findsNothing);
    expect(await repo.range('prayer', '0000-01-01', '9999-12-31'), fileBoxes);
    expect(await repo.db.query('box'), hasLength(3));
    expect(await repo.menstrualDates('0000-01-01', '9999-12-31'), {
      '2026-11-29',
    });
    expect(await repo.db.query('qada_log'), isEmpty);
    expect(find.text('History imported'), findsOneWidget);
    expect(labels(t)[idx('2026-11-30')], 'Monday, 30 November 2026: Some owed');
    // OQ-1 default: day-check markers untouched.
    expect(prefs.getString('lastChecked.prayer'), '2026-11-30');
    expect(prefs.getString('firstDay'), '2026-11-01');
    // Start work ran and notified: Today shows the imported owed count.
    await tap(t, find.byIcon(Icons.today));
    expect(textOf(t, 'qada-count-fajr'), '1');
    expect(textOf(t, 'qada-count-dhuhr'), '0');
  });

  // FR-017.1 AC-2, US-023 AC-3: Cancel leaves everything as it was.
  testWidgets('F4 cancel in the dialog changes nothing', (t) async {
    final f = FakeFiles()..toPick = bytes(validCsv);
    final (_, repo) = await pumpHistory(t, f, seed: seedOld);
    final before = await snapshot(repo);
    await menu(t, 'menu-import');
    expect(find.text('Replace history?'), findsOneWidget);
    await tap(t, key('import-cancel'));
    expect(find.byType(AlertDialog), findsNothing);
    expect(await snapshot(repo), before);
    expect(find.byType(SnackBar), findsNothing);
  });

  // FR-017.3 AC-1, US-024 AC-1/AC-3, NFR-002 AC-5, Review Focus 4: any invalid file -> fixed error, no change.
  final validBytes = utf8.encode(validCsv);
  final invalid = <String, Uint8List Function()>{
    'wrong header': () => bytes(
      validCsv.replaceFirst(
        'module,date,item,state,menstrual,generated',
        'module,date,item,state,menstrual',
      ),
    ),
    'state foo': () => bytes(validCsv.replaceFirst('owed', 'foo')),
    'date 2026-13-01': () =>
        bytes(validCsv.replaceFirst('2026-11-30', '2026-13-01')),
    'missing column': () => bytes('${validCsv}prayer,2026-11-28,isha,ada,0\n'),
    'duplicate row': () => bytes('${validCsv}prayer,2026-11-30,fajr,ada,0,0\n'),
    'empty bytes': () => Uint8List(0),
    'invalid UTF-8': () => Uint8List.fromList([0xff, 0xfe, 0x00]),
    // A valid file padded with blank lines past the cap: only the size check rejects it.
    'kMaxCsvBytes + 1': () => Uint8List(kMaxCsvBytes + 1)
      ..fillRange(0, kMaxCsvBytes + 1, 0x0a)
      ..setAll(0, validBytes),
  };
  for (final e in invalid.entries) {
    testWidgets('F5 invalid file (${e.key}) -> error, nothing changed', (
      t,
    ) async {
      final f = FakeFiles()..toPick = e.value();
      final (_, repo) = await pumpHistory(t, f, seed: seedOld);
      final before = await snapshot(repo);
      final owed = await repo.owedCounts('prayer', obligatory);
      await menu(t, 'menu-import');
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.text('Replace history?'), findsNothing);
      expect(find.text(invalidMsg), findsOneWidget);
      expect(await snapshot(repo), before);
      expect(await repo.owedCounts('prayer', obligatory), owed);
      expect(t.takeException(), isNull);
    });
  }

  // FR-017.2 AC-1, US-024 AC-2: a write failing mid-import rolls back; old history intact, fixed error.
  testWidgets('V12 import failing inside the transaction -> error, nothing changed', (
    t,
  ) async {
    final f = FakeFiles()..toPick = bytes(validCsv);
    final (_, repo) = await pumpHistory(
      t,
      f,
      seed: (m, r) async {
        await r.set('prayer', 'isha', '2026-11-30', BoxState.ada);
        await r.db.execute(
          "CREATE TRIGGER fail BEFORE INSERT ON box BEGIN SELECT RAISE(ABORT, 'x'); END",
        );
      },
    );
    final before = await snapshot(repo);
    await menu(t, 'menu-import');
    await tap(t, key('import-replace'));
    expect(find.text(invalidMsg), findsOneWidget);
    expect(find.text('History imported'), findsNothing);
    expect(await snapshot(repo), before);
    expect(await repo.get('prayer', 'isha', '2026-11-30'), BoxState.ada);
    for (final b in fileBoxes) {
      expect(await repo.get(b.module, b.item, b.date), isNull);
    }
    expect(t.takeException(), isNull);
  });

  // Control for F5: the padded file is valid apart from its size.
  test('F5 control: padded valid file parses without the cap', () {
    expect(parseCsv('$validCsv\n\n\n', known)?.boxes, fileBoxes);
  });

  // US-023 AC-3: cancelling the picker is silent.
  testWidgets('F6 picker cancel -> no dialog, no SnackBar, no change', (
    t,
  ) async {
    final f = FakeFiles(); // toPick == null
    final (_, repo) = await pumpHistory(t, f, seed: seedOld);
    final before = await snapshot(repo);
    await menu(t, 'menu-import');
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.byType(SnackBar), findsNothing);
    expect(await snapshot(repo), before);
  });

  // FR-017.3 AC-1, security (no detail leak): a picker error shows only the fixed message.
  testWidgets('F7 picker throws -> fixed error, no detail, no change', (
    t,
  ) async {
    final f = FakeFiles()
      ..pickError = Exception('too big: /storage/emulated/0/secret.csv');
    final (_, repo) = await pumpHistory(t, f, seed: seedOld);
    final before = await snapshot(repo);
    await menu(t, 'menu-import');
    expect(t.takeException(), isNull);
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text(invalidMsg), findsOneWidget);
    expect(find.textContaining('secret'), findsNothing);
    expect(find.textContaining('too big'), findsNothing);
    expect(await snapshot(repo), before);
  });
}
