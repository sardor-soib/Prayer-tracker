import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prayer_tracker/core/box.dart';
import 'package:prayer_tracker/core/box_repo.dart';
import 'package:prayer_tracker/core/settings.dart';
import 'package:prayer_tracker/core/ui/item_row.dart';
import 'package:prayer_tracker/modules.dart';
import 'package:prayer_tracker/modules/prayer/prayer_module.dart';
import 'package:prayer_tracker/modules/prayer/prayer_ui.dart';
import 'package:prayer_tracker/modules/prayer/times.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/db.dart';
import '../../helpers/pump.dart';

/// Times fixture for 2026-12-01 (PLAN-004, T6/T18).
final fixtureTimes = DayTimes(
  '2026-12-01',
  DateTime(2026, 12, 1, 5, 42),
  DateTime(2026, 12, 1, 7, 10),
  DateTime(2026, 12, 1, 12, 10),
  DateTime(2026, 12, 1, 14, 48),
  DateTime(2026, 12, 1, 16, 55),
  DateTime(2026, 12, 1, 18, 30),
  DateTime(2026, 12, 2, 3, 10),
);

Finder tickOf(String rowKey) =>
    find.descendant(of: key(rowKey), matching: find.byType(InkResponse));

void main() {
  setUpAll(useFfiNoIsolate);
  // Real Rubik metrics for the fit test (the default test font is about twice as wide).
  setUpAll(loadRubik);

  // FR-011.1 AC-3, US-001 AC-1/AC-2: one tap ticks ada, a second tap unticks to open; qada untouched.
  testWidgets('T1 tap Asr -> ada; tap again -> open', (t) async {
    final (_, repo) = await pumpApp(
      t,
      prefs: {'lastChecked.prayer': '2026-11-30'},
      seed: (m, r) => r.set('prayer', 'fajr', '2026-11-29', BoxState.owed),
    );
    expect(await repo.get('prayer', 'asr', '2026-12-01'), isNull);
    await tap(t, tickOf('ada-asr'));
    expect(await repo.get('prayer', 'asr', '2026-12-01'), BoxState.ada);
    expect((await repo.owedCounts('prayer', ['fajr']))['fajr'], 1);
    await tap(t, tickOf('ada-asr'));
    expect(await repo.get('prayer', 'asr', '2026-12-01'), BoxState.open);
    expect((await repo.owedCounts('prayer', ['fajr']))['fajr'], 1);
  });

  // FR-011, FR-003 (PLAN-010 V4, W-5): an open Today screen follows the prayer day when Fajr passes.
  testWidgets('V4 Today switches day at Fajr while open', (t) async {
    DateTime at(int h, int m, [int s = 0]) => DateTime(2026, 12, 2, h, m, s);
    var now = at(6, 0, 30);
    final (_, repo) = await pumpApp(
      t,
      clock: () => now,
      times: DayTimes(
        '2026-12-02',
        at(6, 1),
        at(7, 30),
        at(12, 10),
        at(14, 48),
        at(16, 55),
        at(18, 30),
        DateTime(2026, 12, 3, 3, 10),
      ),
    );
    now = at(6, 1, 10);
    await t.pump(const Duration(seconds: 30));
    await t.pumpAndSettle();
    await tap(t, tickOf('ada-fajr'));
    expect(await repo.get('prayer', 'fajr', '2026-12-02'), BoxState.ada);
    expect(await repo.get('prayer', 'fajr', '2026-12-01'), isNull);
  });

  // FR-011.3 AC-1/AC-2, US-006 AC-1/AC-2: tap fills the newest owed box, long-press undoes it.
  testWidgets(
    'T2 qada tap on Fajr with 3 owed shows 2; long-press undo shows 3',
    (t) async {
      final (_, repo) = await pumpApp(
        t,
        prefs: {'lastChecked.prayer': '2026-11-30'},
        seed: (m, r) async {
          for (final d in ['2026-11-27', '2026-11-28', '2026-11-29']) {
            await r.set('prayer', 'fajr', d, BoxState.owed);
          }
        },
      );
      expect(textOf(t, 'qada-count-fajr'), '3');
      expect(textOf(t, 'qada-total'), '3 left');
      await tap(t, key('qada-fajr'));
      expect(textOf(t, 'qada-count-fajr'), '2');
      expect(textOf(t, 'qada-total'), '2 left');
      expect(await repo.get('prayer', 'fajr', '2026-11-29'), BoxState.qada);
      expect(await repo.get('prayer', 'fajr', '2026-11-28'), BoxState.owed);
      await t.longPress(key('qada-fajr'));
      await t.pumpAndSettle();
      expect(textOf(t, 'qada-count-fajr'), '3');
      expect(textOf(t, 'qada-total'), '3 left');
      expect(await repo.get('prayer', 'fajr', '2026-11-29'), BoxState.owed);
    },
  );

  // US-006, design critique: a qada tap says what it did and offers Undo (same as the long-press).
  testWidgets('T3 qada tap shows a snackbar; Undo restores the owed box', (
    t,
  ) async {
    final (_, repo) = await pumpApp(
      t,
      prefs: {'lastChecked.prayer': '2026-11-30'},
      seed: (m, r) async {
        for (final d in ['2026-11-28', '2026-11-29']) {
          await r.set('prayer', 'fajr', d, BoxState.owed);
        }
      },
    );
    await tap(t, key('qada-fajr'));
    expect(find.text('Fajr made up · 1 left'), findsOneWidget);
    expect(await repo.get('prayer', 'fajr', '2026-11-29'), BoxState.qada);
    await tap(t, find.text('Undo'));
    expect(textOf(t, 'qada-count-fajr'), '2');
    expect(await repo.get('prayer', 'fajr', '2026-11-29'), BoxState.owed);
    expect(await repo.db.query('qada_log'), isEmpty);
  });

  // Review B-1: the snackbar goes away on its own (an action alone would keep it up).
  testWidgets('T3 qada snackbar auto-dismisses', (t) async {
    await pumpApp(t, seed: (m, r) => r.set('prayer', 'fajr', '2026-11-29', BoxState.owed));
    await tap(t, key('qada-fajr'));
    expect(find.byType(SnackBar), findsOneWidget);
    await t.pump(const Duration(seconds: 10));
    await t.pumpAndSettle();
    expect(find.byType(SnackBar), findsNothing);
  });

  // US-006 AC-3: a qada tap with nothing owed changes nothing.
  testWidgets('T3 qada tap with 0 owed changes nothing', (t) async {
    final (_, repo) = await pumpApp(t);
    expect(textOf(t, 'qada-count-dhuhr'), '0');
    expect(textOf(t, 'qada-total'), '0 left');
    await tap(t, key('qada-dhuhr'));
    expect(textOf(t, 'qada-count-dhuhr'), '0');
    expect(await repo.db.query('qada_log'), isEmpty);
    expect(
      find.byType(SnackBar),
      findsNothing,
    ); // nothing filled, nothing to undo
    // Long-press with no fill to undo: still nothing.
    await t.longPress(key('qada-dhuhr'));
    await t.pumpAndSettle();
    expect(textOf(t, 'qada-count-dhuhr'), '0');
    expect(await repo.range('prayer', '2000-01-01', '2100-01-01'), isEmpty);
  });

  // US-006 AC-4, FR-011.3: Witr off hides every Witr control; Qiyam never has a qada button.
  testWidgets('T4a witr off -> no Witr row anywhere, Qiyam row kept', (
    t,
  ) async {
    await pumpApp(t, prefs: {'witr': false});
    expect(find.text('Witr'), findsNothing);
    expect(key('qada-witr'), findsNothing);
    expect(key('ada-witr'), findsNothing);
    expect(key('ada-qiyam'), findsOneWidget);
    expect(key('qada-qiyam'), findsNothing);
    // The lone pair item keeps half the width (no layout jump).
    final total = t.getSize(key('ada-fajr')).width;
    expect(t.getSize(key('ada-qiyam')).width, lessThan(total * 0.6));
  });

  testWidgets('T4b default -> Witr in qada, Qiyam never', (t) async {
    await pumpApp(t);
    expect(key('qada-witr'), findsOneWidget);
    expect(key('ada-witr'), findsOneWidget);
    expect(key('ada-qiyam'), findsOneWidget);
    expect(key('qada-qiyam'), findsNothing);
  });

  testWidgets('T4c witr and qiyam off -> pair omitted', (t) async {
    await pumpApp(t, prefs: {'witr': false, 'qiyam': false});
    expect(key('ada-witr'), findsNothing);
    expect(key('ada-qiyam'), findsNothing);
    for (final p in fardPrayers) {
      expect(key('ada-$p'), findsOneWidget, reason: p);
    }
  });

  // FR-011.1 AC-1, US-013 AC-1: without times every row shows "—" and stays tickable; nothing is current.
  testWidgets(
    'T5 no times -> "—" on every ada row, all tickable, none current',
    (t) async {
      final (_, repo) = await pumpApp(t);
      expect(find.text('—'), findsNWidgets(7));
      for (final p in fardPrayers) {
        expect(t.widget<ItemRow>(key('ada-$p')).current, isFalse, reason: p);
      }
      await tap(t, tickOf('ada-qiyam'));
      expect(await repo.get('prayer', 'qiyam', '2026-12-01'), BoxState.ada);
      for (final p in [...fardPrayers, 'witr']) {
        await tap(t, tickOf('ada-$p'));
        expect(
          await repo.get('prayer', p, '2026-12-01'),
          BoxState.ada,
          reason: p,
        );
      }
    },
  );

  // FR-011.1 AC-2 (reworded), D8, NFR-006: the latest fard whose time <= now is tinted; label is the name only.
  testWidgets('T6 current prayer tint at 15:00 is Asr', (t) async {
    await pumpApp(t, times: fixtureTimes, now: DateTime(2026, 12, 1, 15));
    for (final p in fardPrayers) {
      expect(t.widget<ItemRow>(key('ada-$p')).current, p == 'asr', reason: p);
    }
    expect(t.widget<ItemRow>(key('ada-witr')).current, isFalse);
    expect(t.widget<ItemRow>(key('ada-qiyam')).current, isFalse);
    final cs = Theme.of(t.element(key('ada-asr'))).colorScheme;
    bool tinted(String k) => t
        .widgetList<Container>(
          find.descendant(of: key(k), matching: find.byType(Container)),
        )
        .any((c) => c.color == cs.secondaryContainer);
    expect(tinted('ada-asr'), isTrue);
    for (final p in ['fajr', 'dhuhr', 'maghrib', 'isha']) {
      expect(tinted('ada-$p'), isFalse, reason: p);
    }
    final h = t.ensureSemantics();
    expect(find.bySemanticsLabel('Asr'), findsWidgets);
    expect(
      find.bySemanticsLabel(RegExp('current', caseSensitive: false)),
      findsNothing,
    );
    h.dispose();
    expect(find.textContaining('2:48'), findsOneWidget);
    expect(
      find.descendant(of: key('ada-witr'), matching: find.text('—')),
      findsOneWidget,
    );
    expect(find.text('← next'), findsNothing);
  });

  testWidgets('T6 current prayer at 13:00 is Dhuhr', (t) async {
    await pumpApp(t, times: fixtureTimes, now: DateTime(2026, 12, 1, 13));
    for (final p in fardPrayers) {
      expect(t.widget<ItemRow>(key('ada-$p')).current, p == 'dhuhr', reason: p);
    }
    expect(find.text('← next'), findsNothing);
  });

  testWidgets('T6 current prayer at 19:00 is Isha', (t) async {
    await pumpApp(t, times: fixtureTimes, now: DateTime(2026, 12, 1, 19));
    for (final p in fardPrayers) {
      expect(t.widget<ItemRow>(key('ada-$p')).current, p == 'isha', reason: p);
    }
    expect(find.text('← next'), findsNothing);
  });

  // Boundary: exactly at the Asr time Asr is current (<= now).
  testWidgets('T6 boundary: at exactly 14:48 Asr is current', (t) async {
    await pumpApp(t, times: fixtureTimes, now: DateTime(2026, 12, 1, 14, 48));
    expect(t.widget<ItemRow>(key('ada-asr')).current, isTrue);
    expect(t.widget<ItemRow>(key('ada-dhuhr')).current, isFalse);
  });

  // FR-011.2 AC-1, US-003 AC-1/AC-2/AC-3, D6: Yesterday lists unticked obligatory items until closed.
  testWidgets('T7a Yesterday shown while not closed; tick removes the row', (
    t,
  ) async {
    final (_, repo) = await pumpApp(
      t,
      prefs: {'lastChecked.prayer': '2026-11-29'},
      seed: (m, r) => r.set('prayer', 'asr', '2026-11-30', BoxState.ada),
    );
    expect(find.text('Yesterday'), findsOneWidget);
    expect(key('yesterday-maghrib'), findsOneWidget);
    expect(key('yesterday-asr'), findsNothing);
    expect(key('yesterday-qiyam'), findsNothing); // Qiyam is never owed
    await tap(t, tickOf('yesterday-maghrib'));
    expect(await repo.get('prayer', 'maghrib', '2026-11-30'), BoxState.ada);
    expect(key('yesterday-maghrib'), findsNothing);
    expect(find.text('Yesterday'), findsOneWidget); // others still unticked
  });

  testWidgets('T7b Yesterday hidden once closed', (t) async {
    await pumpApp(t, prefs: {'lastChecked.prayer': '2026-11-30'});
    expect(find.text('Yesterday'), findsNothing);
  });

  testWidgets('T7c Yesterday hidden on a fresh install (no lastChecked)', (
    t,
  ) async {
    await pumpApp(t);
    expect(find.text('Yesterday'), findsNothing);
  });

  testWidgets('T7d Yesterday hidden when every obligatory item is ticked', (
    t,
  ) async {
    await pumpApp(
      t,
      prefs: {'lastChecked.prayer': '2026-11-29'},
      seed: (m, r) async {
        for (final p in [...fardPrayers, 'witr']) {
          await r.set('prayer', p, '2026-11-30', BoxState.ada);
        }
      },
    );
    expect(find.text('Yesterday'), findsNothing);
  });

  // FR-011.4 AC-1, US-009 AC-1/AC-2/AC-3, ADR-018: switch only for women; marks keep ada.
  testWidgets('T8a Menstruation switch hidden for male (default)', (t) async {
    await pumpApp(t);
    expect(find.text('Menstruation today'), findsNothing);
    expect(key('menstrual-today'), findsNothing);
  });

  testWidgets('T8b Menstruation switch for female marks and unmarks today', (
    t,
  ) async {
    final (_, repo) = await pumpApp(
      t,
      prefs: {'female': true},
      seed: (m, r) => m.setAda('asr', '2026-12-01', true),
    );
    expect(find.text('Menstruation today'), findsOneWidget);
    await tap(t, key('menstrual-today'));
    expect(await repo.isMenstrual('2026-12-01'), isTrue);
    expect(await repo.get('prayer', 'fajr', '2026-12-01'), BoxState.menstrual);
    expect(await repo.get('prayer', 'asr', '2026-12-01'), BoxState.ada);
    expect(t.widget<SwitchListTile>(key('menstrual-today')).value, isTrue);
    await tap(t, key('menstrual-today'));
    expect(await repo.isMenstrual('2026-12-01'), isFalse);
    expect(await repo.get('prayer', 'fajr', '2026-12-01'), BoxState.open);
    expect(await repo.get('prayer', 'asr', '2026-12-01'), BoxState.ada);
    expect(t.widget<SwitchListTile>(key('menstrual-today')).value, isFalse);
  });

  // FR-019.5 AC-2: historyData returns items, boxes, menstrual dates and the closed-through marker.
  test('T9 PrayerModuleUi.historyData', () async {
    SharedPreferences.setMockInitialValues({
      'lastChecked.prayer': '2026-11-30',
    });
    final db = await memDb(moduleMigrations);
    addTearDown(db.close);
    final s = Settings(await SharedPreferences.getInstance());
    final repo = BoxRepo(db);
    final m = PrayerModule(repo, s, (_) async => null);
    final ui = PrayerModuleUi(
      m,
      TimesRepo(db, MockClient((_) async => http.Response('', 500)), s),
    );
    await repo.set('prayer', 'fajr', '2026-11-29', BoxState.owed);
    await repo.set(
      'prayer',
      'fajr',
      '2026-11-26',
      BoxState.owed,
    ); // outside the range
    await m.setMenstrual('2026-11-28', true);
    final h = await ui.historyData('2026-11-27', '2026-11-30');
    expect(h.items, allPrayers);
    expect(
      h.boxes,
      contains(const Box('prayer', 'fajr', '2026-11-29', BoxState.owed)),
    );
    expect(h.boxes.where((b) => b.date == '2026-11-26'), isEmpty);
    expect(h.menstrual, {'2026-11-28'});
    expect(h.closedThrough, '2026-11-30');
    // Empty range: nothing, without throwing.
    final e = await ui.historyData('2026-01-01', '2026-01-31');
    expect(e.boxes, isEmpty);
    expect(e.menstrual, isEmpty);
  });

  // Owner requirement (NFR-005, O1, D6): Today fits 360x760 without scrolling, 52dp rows, 48dp ticks.
  const hints = {
    'en': 'Tap: make up one. Long-press: undo.',
    'uz': 'Bosing: qazoni kamaytirish. Uzoq bosing: bekor qilish.',
    'ru': 'Нажмите: восполнить. Удерживайте: отменить.',
  };
  void phone360(WidgetTester t) {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(360, 760);
    t.view.padding = const FakeViewPadding(top: 24, bottom: 24);
    addTearDown(t.view.reset);
  }

  double maxScroll(WidgetTester t) => t
      .state<ScrollableState>(
        find.descendant(
          of: key('today-scroll'),
          matching: find.byType(Scrollable),
        ),
      )
      .position
      .maxScrollExtent;

  for (final loc in ['en', 'uz', 'ru']) {
    testWidgets('T18 Today fits 360x760 without scrolling ($loc)', (t) async {
      phone360(t);
      await pumpApp(
        t,
        prefs: {
          'female': true,
          'lastChecked.prayer': '2026-11-30',
          'locale': loc,
        },
        times: fixtureTimes,
        now: DateTime(2026, 12, 1, 15),
        seed: (m, r) => r.set('prayer', 'fajr', '2026-11-29', BoxState.owed),
      );
      expect(t.takeException(), isNull);
      for (final k in [
        'ada-qiyam',
        'ada-witr',
        'qada-witr',
        'menstrual-today',
        'qada-total',
      ]) {
        expect(key(k), findsOneWidget, reason: k);
      }
      expect(find.text(hints[loc]!), findsOneWidget);
      expect(maxScroll(t), 0);
      expect(t.getSize(key('ada-asr')).height, 52);
      expect(t.getSize(key('qada-fajr')).height, 52);
      final tick = t.getSize(tickOf('ada-asr'));
      expect(tick.width, greaterThanOrEqualTo(48));
      expect(tick.height, greaterThanOrEqualTo(48));
    });
  }

  testWidgets(
    'T18 with Yesterday shown the page scrolls instead of overflowing',
    (t) async {
      phone360(t);
      await pumpApp(
        t,
        prefs: {'female': true, 'lastChecked.prayer': '2026-11-29'},
        times: fixtureTimes,
        now: DateTime(2026, 12, 1, 15),
        seed: (m, r) => r.set('prayer', 'fajr', '2026-11-29', BoxState.owed),
      );
      expect(t.takeException(), isNull);
      expect(find.text('Yesterday'), findsOneWidget);
      expect(maxScroll(t), greaterThan(0));
    },
  );

  // O2, FR-018.3, US-025: header date built from ARB per locale (prayer day 2026-12-02, a Wednesday).
  const headers = {
    'en': 'Wednesday, 2 December',
    'uz': 'Çorşanba, 2 dekabr',
    'ru': 'Среда, 2 декабря',
  };
  for (final e in headers.entries) {
    testWidgets('T20 header date from ARB (${e.key})', (t) async {
      await pumpApp(
        t,
        prefs: {'locale': e.key},
        now: DateTime(2026, 12, 2, 10),
      );
      expect(find.text(e.value), findsOneWidget);
      expect(textOf(t, 'header-date'), e.value);
      if (e.key == 'uz') {
        expect(
          find.textContaining('chorshanba', findRichText: true),
          findsNothing,
        );
      }
    });
  }

  // Boundary (ADR-005): before Fajr the header shows the previous prayer day.
  testWidgets('T20 boundary: before Fajr the header shows yesterday', (
    t,
  ) async {
    await pumpApp(
      t,
      prefs: {'locale': 'en'},
      times: fixtureTimes,
      now: DateTime(2026, 12, 1, 5),
    );
    expect(textOf(t, 'header-date'), 'Monday, 30 November');
  });
}
