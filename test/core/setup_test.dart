import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:prayer_tracker/core/app.dart';
import 'package:prayer_tracker/core/app_scope.dart';
import 'package:prayer_tracker/core/box_repo.dart';
import 'package:prayer_tracker/core/settings.dart';
import 'package:prayer_tracker/modules.dart';
import 'package:prayer_tracker/modules/prayer/prayer_module.dart';
import 'package:prayer_tracker/modules/prayer/locator.dart';
import 'package:prayer_tracker/modules/prayer/prayer_settings.dart';
import 'package:prayer_tracker/modules/prayer/prayer_ui.dart';
import 'package:prayer_tracker/modules/prayer/times.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/db.dart';
import '../helpers/pump.dart';

/// PLAN-008 Step 2: first-run gate (D1), start-chain gate (D2), SetupFlow (D4), Locator seam (D6),
/// location editor (D7), method + school (D8), gender (D5, OQ-7 A), language menu (OQ-2 B, D12).
/// The plan names no widget keys for these screens, so the tests find widgets by their approved
/// en/ru ARB text (OQ-1) and by widget type: the Next button is `setup-next`, the city
/// and country fields are the TextFields labelled `City` / `Country`, the method field is the one
/// `DropdownButton<int>`, the school and gender choices are tapped by label, the language menu is
/// the one `PopupMenuButton<String>`, and Back is the system back (PopScope, D4). From setup_flow.dart:
/// each step body is keyed by its step id (`location`, `method`, `gender`, `extra`, `starting`).
const _setupOff = <String, Object>{'setupDone': false};

Settings settingsOf(WidgetTester t) =>
    AppScope.of(t.element(find.byType(App))).settings;
StartWork startOf(WidgetTester t) =>
    AppScope.of(t.element(find.byType(App))).start;

final next = key('setup-next');

bool nextEnabled(WidgetTester t) =>
    t.widget<ButtonStyleButton>(next.first).enabled;

Future<void> tapNext(WidgetTester t) => tap(t, next.first);

TextField field(WidgetTester t, String label) =>
    t.widget<TextField>(find.widgetWithText(TextField, label));

/// The step body (setup_flow.dart keys it by step id; `gender` is also the SegmentedButton key).
Finder step(String id) =>
    find.byWidgetPredicate((w) => w is KeyedSubtree && w.key == ValueKey(id));

DropdownButton<int> methodDropdown(WidgetTester t) =>
    t.widget<DropdownButton<int>>(find.byType(DropdownButton<int>));

/// From the location step to the step after gender (gender chosen, OQ-7 A).
Future<void> toExtraStep(WidgetTester t, {String gender = 'Man'}) async {
  await tapNext(t); // location -> method
  await tapNext(t); // method -> gender
  await tap(t, find.text(gender));
  await tapNext(t); // gender -> extra
}

void main() {
  setUpAll(useFfiNoIsolate);

  // FR-014.1 AC-1, US-019 AC-1, NFR-005 AC-4: no shell before setup; steps in spec order.
  testWidgets('U1 setup shows the five prayer steps in order', (t) async {
    final (m, _) = await pumpApp(t, prefs: _setupOff);
    expect(find.byType(NavigationBar), findsNothing);

    final ui = AppScope.of(t.element(find.byType(App))).modules.single;
    final steps = ui.setupSteps(t.element(find.byType(App)));
    expect(
      [for (final s in steps) s.id],
      ['location', 'method', 'gender', 'extra', 'starting'],
    );

    // Each title is on screen in turn, and the progress bar advances (i+1)/n.
    double progress() => t
        .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
        .value!;
    expect(step('location'), findsOneWidget);
    expect(find.text('Location'), findsWidgets);
    expect(progress(), closeTo(1 / 5, 1e-9));
    await tapNext(t);
    expect(step('method'), findsOneWidget);
    expect(step('location'), findsNothing);
    expect(find.text('Calculation method'), findsWidgets);
    expect(progress(), closeTo(2 / 5, 1e-9));
    await tapNext(t);
    expect(step('gender'), findsOneWidget);
    expect(find.text('Gender'), findsWidgets);
    await tap(t, find.text('Man'));
    await tapNext(t);
    expect(step('extra'), findsOneWidget);
    expect(find.text('Extra prayers'), findsWidgets);
    await tapNext(t);
    expect(step('starting'), findsOneWidget);
    expect(find.text('Starting qada'), findsWidgets);
    expect(progress(), closeTo(1, 1e-9));
    expect(find.text('Skip, no qada'), findsOneWidget);
    expect(
      m.settings.setupDone,
      isFalse,
    ); // the last step ends the flow, not Next
  });

  // FR-014.1 AC-2/AC-3, US-019 AC-2, US-011 AC-4, D2: Skip finishes setup with no qada,
  // and the start chain runs only after Finish.
  testWidgets('U2 Skip finishes setup; the chain runs only after it', (
    t,
  ) async {
    final n = FakeNotifications();
    final (m, repo) = await pumpApp(t, prefs: _setupOff, notifications: n);
    await startOf(t).run(); // as main()'s first frame / a resume would
    await t.pumpAndSettle();
    expect(n.calls, isEmpty); // not before setup is done
    expect(m.settings.lastChecked('prayer'), isNull);

    await toExtraStep(t);
    await tapNext(t); // extra -> starting
    await tap(t, find.text('Skip, no qada'));

    expect(m.settings.setupDone, isTrue);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(
      t.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
      0,
    );
    expect(n.calls, contains('cancel')); // the chain ran after Finish
    expect(
      (await repo.owedCounts('prayer', m.qadaItems(m.settings))).values,
      everyElement(0),
    );
    expect(await repo.range('prayer', '1900-01-01', '2100-01-01'), isEmpty);
  });

  // FR-014.1 (existing behaviour): a finished setup goes straight to the 3-tab shell.
  testWidgets('U3 setupDone true -> shell, no setup', (t) async {
    await pumpApp(t, prefs: {'setupDone': true});
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationDestination), findsNWidgets(3));
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text('Next'), findsNothing);
  });

  // FR-014.3, NFR-004 AC-2, D7: a GPS fix replaces city/country; the value shows 2 decimals.
  testWidgets('U4 Use my location saves the fix and shows the disclosure', (
    t,
  ) async {
    final loc = FakeLocator((lat: 41.3111, lng: 69.2797));
    final (m, _) = await pumpApp(
      t,
      prefs: {..._setupOff, 'city': 'Samarkand', 'country': 'Uzbekistan'},
      locator: loc,
    );
    expect(
      find.text(
        'To get prayer times, only your city or approximate location '
        '(about 1 km) is sent to api.aladhan.com. City suggestions send what you type to open-meteo.com, and your phone\'s own place lookup names a GPS fix. Nothing else leaves your phone.',
      ),
      findsOneWidget,
    );
    await tap(t, find.text('Use my location'));

    expect(loc.calls, 1);
    expect(m.settings.lat, 41.3111);
    expect(m.settings.lng, 69.2797);
    expect(m.settings.city, isNull); // coordinates win (FR-009.1 AC-3)
    expect(m.settings.country, isNull);
    expect(find.text('41.31, 69.28'), findsOneWidget);
    expect(
      find.text(
        "Couldn't get your location. Type your city and country instead.",
      ),
      findsNothing,
    );
    // Review W-2: the typed fields are cleared, so Next keeps the fix instead of the stale city.
    for (final f in t.widgetList<TextField>(find.byType(TextField))) {
      expect(f.controller!.text, isEmpty);
    }
    await tapNext(t);
    expect(m.settings.city, isNull);
    expect(m.settings.lat, 41.3111);
  });

  // FR-014.3 AC-1, US-019 AC-3, NFR-004 (no coordinates written on failure).
  testWidgets('U5 no fix -> error; typed city is saved on Next', (t) async {
    final loc = FakeLocator();
    final (m, _) = await pumpApp(
      t,
      prefs: {..._setupOff, 'lat': 1.5, 'lng': 2.5},
      locator: loc,
    );
    await tap(t, find.text('Use my location'));
    expect(loc.calls, 1);
    expect(
      find.text(
        "Couldn't get your location. Type your city and country instead.",
      ),
      findsOneWidget,
    );
    expect(m.settings.lat, 1.5); // a failed fix changes nothing

    await t.enterText(find.widgetWithText(TextField, 'City'), '  Tashkent ');
    await t.enterText(find.widgetWithText(TextField, 'Country'), 'Uzbekistan');
    await t.pumpAndSettle();
    await tapNext(t);

    expect(m.settings.city, 'Tashkent'); // trimmed
    expect(m.settings.country, 'Uzbekistan');
    expect(m.settings.lat, isNull);
    expect(m.settings.lng, isNull);
    expect(find.text('Calculation method'), findsWidgets);
  });

  // FR-014.3, Security (untrusted input to a URL): city/country are capped at 64 characters.
  testWidgets('U5 boundary: 65 characters are cut to 64', (t) async {
    await pumpApp(t, prefs: _setupOff);
    final long = 'Ş' * 65; // non-ASCII, one UTF-16 unit each
    await t.enterText(find.widgetWithText(TextField, 'City'), long);
    await t.enterText(find.widgetWithText(TextField, 'Country'), 'x' * 65);
    await t.pumpAndSettle();
    expect(field(t, 'City').maxLength, 64);
    expect(field(t, 'City').controller!.text, 'Ş' * 64);
    expect(field(t, 'Country').controller!.text, 'x' * 64);
  });

  // FR-014.3 failure path: one empty field saves nothing and keeps the old coordinates.
  testWidgets('U5 failure: city without country is not saved', (t) async {
    final (m, _) = await pumpApp(
      t,
      prefs: {..._setupOff, 'lat': 1.5, 'lng': 2.5},
    );
    await t.enterText(find.widgetWithText(TextField, 'City'), 'Tashkent');
    await t.enterText(find.widgetWithText(TextField, 'Country'), '   ');
    await t.pumpAndSettle();
    await tapNext(t); // OQ-3 A: Next stays enabled
    expect(m.settings.city, isNull);
    expect(m.settings.lat, 1.5);
    expect(m.settings.lng, 2.5);
  });

  // FR-009.2 AC-1, OQ-4 B: the full Aladhan list (23 ids, no 6, no 99), nothing pre-selected.
  testWidgets('U6 method list and school choice', (t) async {
    final (m, _) = await pumpApp(t, prefs: _setupOff);
    await tapNext(t); // location -> method (OQ-3 A: location may stay unset)

    expect(m.settings.method, isNull);
    final dd = methodDropdown(t);
    expect(dd.value, isNull);
    final ids = [for (final i in dd.items!) i.value];
    expect(ids, kAladhanMethods);
    expect(ids, [
      0, 1, 2, 3, 4, 5, 7, 8, 9, 10, 11, 12, //
      13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23,
    ]);
    expect(ids, hasLength(23));
    expect(ids, isNot(contains(6)));
    expect(ids, isNot(contains(99)));
    expect(nextEnabled(t), isTrue); // OQ-3 A: method may stay unset

    await tap(t, find.byType(DropdownButton<int>));
    await tap(t, find.text('Muslim World League').last);
    await tap(t, find.text("Standard (Shafi'i, Maliki, Hanbali)"));
    expect(m.settings.method, 3);
    expect(m.settings.school, 0);
    expect(methodDropdown(t).value, 3);

    await tap(t, find.text('Hanafi'));
    expect(m.settings.school, 1);
  });

  // FR-007, OQ-7 A: no gender pre-selection; Next waits for a tap.
  testWidgets('U7 gender: Next disabled until chosen; Woman sets female', (
    t,
  ) async {
    final (m, _) = await pumpApp(t, prefs: _setupOff);
    expect(nextEnabled(t), isTrue); // location: always enabled (OQ-3 A)
    await tapNext(t);
    expect(nextEnabled(t), isTrue); // method: always enabled
    await tapNext(t);
    expect(find.text('Gender'), findsWidgets);
    expect(nextEnabled(t), isFalse);
    await tapNext(t); // a tap on a disabled Next does nothing
    expect(find.text('Gender'), findsWidgets);
    expect(find.text('Extra prayers'), findsNothing);

    await tap(t, find.text('Woman'));
    expect(m.settings.female, isTrue);
    expect(nextEnabled(t), isTrue);
    await tapNext(t);
    expect(find.text('Extra prayers'), findsWidgets);
  });

  // FR-006, D4 (values saved as chosen; system Back goes to the previous step).
  testWidgets('U8 Witr off; Back returns to gender with Woman kept', (t) async {
    final (m, _) = await pumpApp(t, prefs: _setupOff);
    await toExtraStep(t, gender: 'Woman');
    expect(nextEnabled(t), isTrue);
    await tap(t, find.text('Witr'));
    expect(m.settings.witr, isFalse);
    expect(m.settings.qiyam, isTrue);

    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('Gender'), findsWidgets);
    expect(find.byType(NavigationBar), findsNothing); // still in setup
    final seg = t.widget<SegmentedButton<bool>>(
      find.byType(SegmentedButton<bool>),
    );
    expect(seg.selected, {true}); // Woman = female true
    expect(nextEnabled(t), isTrue);
  });

  // D4 boundary: system Back on step 1 does not leave a step behind (PopScope canPop at i == 0).
  testWidgets('U8 boundary: no back arrow on the first step', (t) async {
    await pumpApp(t, prefs: _setupOff);
    expect(find.byIcon(Icons.arrow_back), findsNothing);
    await tapNext(t);
    expect(find.byIcon(Icons.arrow_back), findsOneWidget);
    await tap(t, find.byIcon(Icons.arrow_back));
    expect(find.byIcon(Icons.arrow_back), findsNothing);
    expect(find.text('Use my location'), findsOneWidget);
  });

  // D2, FR-008.9, ADR-006: the start chain is a no-op until setup is done.
  test('U9 StartWork.run does nothing while setupDone is false', () async {
    SharedPreferences.setMockInitialValues({'setupDone': false});
    final s = Settings(await SharedPreferences.getInstance());
    final db = await memDb(moduleMigrations);
    addTearDown(db.close);
    final repo = BoxRepo(db);
    final reqs = <Uri>[];
    final timesRepo = TimesRepo(
      db,
      MockClient((r) async {
        reqs.add(r.url);
        return http.Response('', 500);
      }),
      s,
    );
    await s.setMethod(3);
    await s.setLocation(lat: 41.3, lng: 69.2);
    final n = FakeNotifications();
    final ui = PrayerModuleUi(
      PrayerModule(repo, s, (_) async => null),
      timesRepo,
      notifications: n,
    );
    final w = StartWork(repo, s, [ui], clock: () => DateTime(2026, 12, 1, 14));
    var notified = 0;
    w.addListener(() => notified++);

    await w.run();
    expect(s.lastChecked('prayer'), isNull);
    expect(s.firstDay, isNull);
    expect(reqs, isEmpty); // no network during setup
    expect(n.calls, isEmpty); // no permission prompt during setup

    await s.setSetupDone(
      true,
    ); // contrast: the same chain runs once setup is done
    await w.run();
    expect(s.lastChecked('prayer'), isNotNull);
    expect(n.calls, contains('cancel'));
    expect(notified, greaterThanOrEqualTo(1));
  });

  // OQ-2 B, FR-018.2 AC-1, US-025 AC-2: the globe menu in the setup header switches language.
  testWidgets('U10 header language menu -> Русский', (t) async {
    final (m, _) = await pumpApp(t, prefs: _setupOff);
    final menu = find.byType(PopupMenuButton<String>);
    expect(menu, findsOneWidget);
    expect(
      find.descendant(
        of: menu,
        matching: find.byWidgetPredicate(
          (w) =>
              w is Icon && (w.icon == Icons.language || w.icon == Icons.public),
        ),
      ),
      findsOneWidget,
    );

    await tap(t, menu);
    for (final name in ['English', 'Özbekça', 'Русский']) {
      expect(find.text(name), findsOneWidget, reason: name);
    }
    await tap(t, find.text('Русский'));
    expect(m.settings.locale, 'ru');
    expect(find.text('Местоположение'), findsWidgets);
    expect(find.text('Location'), findsNothing);
    expect(find.text('Далее'), findsOneWidget);
  });

  // OQ-2 B: the menu is on every step, and Phone language clears the override.
  testWidgets('U10 menu on a later step; Phone language -> null', (t) async {
    final (m, _) = await pumpApp(t, prefs: {..._setupOff, 'locale': 'uz'});
    expect(find.text('Joylaşuv'), findsWidgets);
    await tapNext(t);
    await tap(t, find.byType(PopupMenuButton<String>));
    await tap(t, find.text('Telefon tili'));
    expect(m.settings.locale, isNull);
    expect(find.text('Calculation method'), findsWidgets); // test phone = en
  });

  // FR-014.1 AC-3, NFR-005: a kill mid-setup restarts at step 1 with earlier answers kept.
  testWidgets('U2 boundary: restart mid-setup keeps answers', (t) async {
    await pumpApp(
      t,
      prefs: {
        ..._setupOff,
        'city': 'Tashkent',
        'country': 'Uzbekistan',
        'method': 3,
      },
    );
    expect(find.text('Use my location'), findsOneWidget); // step 1
    expect(field(t, 'City').controller!.text, 'Tashkent');
    expect(field(t, 'Country').controller!.text, 'Uzbekistan');
    await tapNext(t);
    expect(methodDropdown(t).value, 3);
  });

  // Owner (location fix): setup detects once on open when nothing is saved, and names the fix.
  const tashkent = (city: 'Tashkent', country: 'Uzbekistan', lat: 41.3, lng: 69.24);

  testWidgets('L1 setup auto-detects on open and shows the city name', (t) async {
    final loc = FakeLocator((lat: 41.3, lng: 69.24), tashkent);
    final (m, _) = await pumpApp(t, prefs: _setupOff, locator: loc);
    expect(loc.calls, 1);
    expect(m.settings.lat, 41.3);
    expect(m.settings.city, 'Tashkent');
    expect(textOf(t, 'location-value'), 'Tashkent, Uzbekistan');
    expect(field(t, 'City').controller!.text, 'Tashkent');
    expect(field(t, 'Country').controller!.text, 'Uzbekistan');
    expect(loc.queries, isEmpty); // text set by the app never searches
    await tapNext(t);
    expect(m.settings.lat, 41.3); // Next keeps the coordinates
  });

  testWidgets('L1 boundary: a late fix does not overwrite a city typed meanwhile', (t) async {
    // The user types while detection runs (simulated inside locate, before the fix returns).
    final loc = _TypingLocator(() => field(t, 'City').controller!.text = 'Bukhara', tashkent);
    final (m, _) = await pumpApp(t, prefs: _setupOff, locator: loc);
    expect(m.settings.lat, isNull);
    expect(field(t, 'City').controller!.text, 'Bukhara');
  });

  testWidgets('L1 boundary: no auto-detect when a location is saved', (t) async {
    final loc = FakeLocator((lat: 1.0, lng: 2.0));
    await pumpApp(t, prefs: {..._setupOff, 'city': 'Samarkand', 'country': 'Uzbekistan'}, locator: loc);
    expect(loc.calls, 0);
  });

  testWidgets('L2 typing a city suggests places; picking one saves its coordinates', (t) async {
    final loc = FakeLocator(null, null, [tashkent]);
    final (m, _) = await pumpApp(t, prefs: {..._setupOff, 'city': 'X', 'country': 'Y'}, locator: loc);
    await t.enterText(find.byKey(const ValueKey('location-city')), 'Tash');
    await t.pump(const Duration(milliseconds: 500));
    await t.pumpAndSettle();
    expect(loc.queries, ['Tash']);
    expect(find.text('Tashkent'), findsWidgets);
    await tap(t, key('place-0'));
    expect(m.settings.lat, 41.3);
    expect(m.settings.lng, 69.24);
    expect(m.settings.city, 'Tashkent');
    expect(key('place-0'), findsNothing);
    expect(field(t, 'Country').controller!.text, 'Uzbekistan');
    await tapNext(t);
    expect(m.settings.lat, 41.3);
  });

  // Owner (release polish): a short intro shows once before setup; Get started opens step 1.
  testWidgets('I1 intro shows once before setup', (t) async {
    final (m, _) = await pumpApp(t, prefs: {..._setupOff, 'introSeen': false});
    expect(key('intro-title'), findsOneWidget);
    expect(find.text('Use my location'), findsNothing);
    await tap(t, key('intro-start'));
    expect(m.settings.introSeen, isTrue);
    expect(find.text('Use my location'), findsOneWidget);
  });

  testWidgets('I2 Settings > How it works opens the intro and Get started closes it', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(800, 2400);
    addTearDown(t.view.reset);
    await pumpApp(t);
    await tap(t, find.byIcon(Icons.settings));
    await tap(t, key('set-intro'));
    expect(key('intro-title'), findsOneWidget);
    await tap(t, key('intro-start'));
    expect(key('intro-title'), findsNothing);
    expect(key('set-intro'), findsOneWidget);
  });

  // Owner: a short note under the extra prayers.
  testWidgets('E1 Witr and Qiyam have explanatory notes', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(800, 2400);
    addTearDown(t.view.reset);
    await pumpApp(t);
    await tap(t, find.byIcon(Icons.settings));
    expect(find.text('Wajib in the Hanafi school, prayed after Isha. Missed Witr becomes qada.'), findsOneWidget);
    expect(find.text('Optional night prayer (Tahajjud). Tracked, but never owed.'), findsOneWidget);
  });
}

class _TypingLocator extends FakeLocator {
  _TypingLocator(this.typing, Place place) : super((lat: 41.3, lng: 69.24), place);
  final void Function() typing;
  @override
  Future<({double lat, double lng})?> locate() async {
    typing();
    return fix;
  }
}
