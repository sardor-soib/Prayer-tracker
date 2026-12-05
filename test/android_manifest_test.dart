import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_tracker/modules/prayer/widget_sync.dart';

void main() {
  // NFR-004 AC-5 / ADR-016: release builds need INTERNET for Aladhan; history must not go to cloud backup.
  test('main manifest declares INTERNET and disables backup', () {
    final xml = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(
      xml,
      contains('<uses-permission android:name="android.permission.INTERNET"'),
    );
    expect(xml, contains('android:allowBackup="false"'));
  });

  // NFR-004 AC-5 / ADR-016, NFR-010 AC-1: exactly the reminder permissions; no USE_EXACT_ALARM.
  test('M1 manifest declares the reminder permissions', () {
    final xml = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    for (final p in [
      'POST_NOTIFICATIONS',
      'SCHEDULE_EXACT_ALARM',
      'RECEIVE_BOOT_COMPLETED',
    ]) {
      expect(
        xml,
        contains('<uses-permission android:name="android.permission.$p"'),
        reason: p,
      );
    }
    expect(xml, isNot(contains('USE_EXACT_ALARM')));
  });

  // US-014 AC-3 (reboot re-arm), NFR-004 / ADR-016: plugin receivers declared and not exported.
  test('M2 plugin receivers are declared, not exported', () {
    final xml = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    final receivers = [
      for (final m in RegExp(
        r'<receiver\b[^>]*?(?:/>|>[\s\S]*?</receiver>)',
      ).allMatches(xml))
        m[0]!,
    ];
    String block(String name) => receivers.singleWhere(
      (r) => r.contains('com.dexterous.flutterlocalnotifications.$name"'),
    );
    for (final name in [
      'ScheduledNotificationReceiver',
      'ScheduledNotificationBootReceiver',
    ]) {
      expect(block(name), contains('android:exported="false"'), reason: name);
    }
    final boot = block('ScheduledNotificationBootReceiver');
    expect(boot, contains('android.intent.action.BOOT_COMPLETED'));
    expect(boot, contains('android.intent.action.MY_PACKAGE_REPLACED'));
    expect(
      receivers.where((r) => r.contains('android:exported="true"')),
      isEmpty,
    );
  });

  // PLAN-007 D9: flutter_local_notifications 23.0.4 needs core-library desugaring and compileSdk 37.
  test('M3 gradle enables desugaring and compileSdk 37', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('isCoreLibraryDesugaringEnabled = true'));
    expect(gradle, contains('desugar_jdk_libs'));
    expect(gradle, contains('compileSdk = 37'));
  });

  // ADR-016, NFR-004 AC-5, PLAN-008 D16: coarse location only; no fine or background location.
  test('M4 manifest declares coarse location only', () {
    final xml = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(
      xml,
      contains(
        '<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"',
      ),
    );
    expect(xml, isNot(contains('ACCESS_FINE_LOCATION')));
    expect(xml, isNot(contains('ACCESS_BACKGROUND_LOCATION')));
  });

  // FR-015.1/.3, NFR-004 AC-5, ADR-016: three widget receivers + home_widget background receiver, none exported.
  test('M5 widget receivers are declared, not exported, no new permission', () {
    final xml = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    final receivers = [
      for (final m in RegExp(
        r'<receiver\b[^>]*?(?:/>|>[\s\S]*?</receiver>)',
      ).allMatches(xml))
        m[0]!,
    ];
    for (final (cls, info) in [
      ('AdaWidget', 'widget_ada_info'),
      ('QadaWidget', 'widget_qada_info'),
      ('CombinedWidget', 'widget_combined_info'),
    ]) {
      final r = receivers.singleWhere((r) => r.contains('.$cls"'));
      expect(r, contains('android:exported="false"'), reason: cls);
      expect(
        r,
        contains('android.appwidget.action.APPWIDGET_UPDATE'),
        reason: cls,
      );
      expect(r, contains('android:name="android.appwidget.provider"'));
      expect(r, contains('android:resource="@xml/$info"'), reason: cls);
    }
    final bg = receivers.singleWhere(
      (r) =>
          r.contains('es.antonborri.home_widget.HomeWidgetBackgroundReceiver"'),
    );
    expect(bg, contains('android:exported="false"'));
    expect(bg, isNot(contains('<intent-filter')));
    expect(xml, isNot(contains('HomeWidgetBackgroundService')));
    expect(xml, isNot(contains('HomeWidgetScheduledUpdateReceiver')));
    expect('<uses-permission '.allMatches(xml).length, 5);
  });

  // FR-015.1, NFR-004 AC-7: home screen only, 30 min period, 4x1 / 4x2 target cells.
  test('M6 widget info xml files', () {
    for (final (name, height) in [
      ('ada', '1'),
      ('qada', '1'),
      ('combined', '2'),
    ]) {
      final xml = File('android/app/src/main/res/xml/widget_${name}_info.xml')
          .readAsStringSync();
      expect(
        xml,
        contains('android:initialLayout="@layout/widget_$name"'),
        reason: name,
      );
      expect(xml, contains('android:widgetCategory="home_screen"'));
      expect(xml, isNot(contains('keyguard')), reason: name);
      expect(xml, contains('android:updatePeriodMillis="1800000"'));
      expect(xml, contains('android:minWidth="'), reason: name);
      expect(xml, contains('android:minHeight="'), reason: name);
      expect(xml, contains('android:targetCellWidth="4"'), reason: name);
      expect(xml, contains('android:targetCellHeight="$height"'), reason: name);
      // Widget redesign: a taller widget gives bigger squares.
      expect(
        xml,
        contains('android:resizeMode="horizontal|vertical"'),
        reason: name,
      );
    }
  });

  // FR-015.1 (owner OQ-4: Qada slots show no count), widget redesign (filled squares, header, no total), NFR-007:
  // layout ids, state drawables, no text literals.
  test('M7 widget layouts have the expected ids and no text literals', () {
    String read(String n) =>
        File('android/app/src/main/res/layout/$n.xml').readAsStringSync();
    void hasIds(String xml, Iterable<String> ids, String file) {
      for (final id in ids) {
        expect(xml, contains('android:id="@+id/$id"'), reason: '$file $id');
      }
    }

    final ada = read('widget_ada_row');
    hasIds(ada, [
      'ada_row',
      for (var i = 0; i < 7; i++)
        for (final p in ['ada', 'ada_name', 'ada_time']) '$p$i',
    ], 'widget_ada_row');
    expect(
      RegExp(r'android:id="@\+id/ada(?:_name|_time|_check)?\d"')
          .allMatches(ada)
          .length,
      21,
    );
    expect(ada, isNot(contains('checkbox')), reason: 'buttons, not checkboxes');

    final qada = read('widget_qada_row');
    hasIds(qada, [
      'qada_block',
      'qada_title',
      'qada_row',
      for (var i = 0; i < 6; i++)
        for (final p in ['qada', 'qada_name']) '$p$i',
    ], 'widget_qada_row');
    expect(
      RegExp(r'android:id="@\+id/qada(?:_name)?\d"').allMatches(qada).length,
      12,
    );
    expect(qada, isNot(contains('qada_count')));

    hasIds(read('widget_header'), [
      'header',
      'date',
      'next_name',
      'next_time',
    ], 'widget_header');
    expect(read('widget_header'), isNot(contains('@+id/total')));
    // Every widget has a header: Ada and Combined the date line, Qada its title (in widget_qada_row).
    for (final (n, parts) in [
      ('ada', ['widget_header', 'widget_ada_row']),
      ('qada', ['widget_qada_row']),
      ('combined', ['widget_header', 'widget_ada_row', 'widget_qada_row']),
    ]) {
      final xml = read('widget_$n');
      expect(xml, contains('android:id="@android:id/background"'), reason: n);
      expect(xml, contains('@drawable/wg_bg'), reason: n);
      hasIds(xml, ['empty'], 'widget_$n');
      for (final part in parts) {
        expect(xml, contains('layout="@layout/$part"'), reason: '$n $part');
      }
    }
    hasIds(read('widget_combined'), ['divider'], 'widget_combined');

    // One shape for every state; light and dark colour sets with the same names.
    for (final d in ['wg_btn_off', 'wg_btn_on', 'wg_btn_current']) {
      expect(
        File('android/app/src/main/res/drawable/$d.xml').readAsStringSync(),
        contains('android:radius="4dp"'),
        reason: d,
      );
    }
    Set<String> colors(String dir) => RegExp(r'<color name="(\w+)"')
        .allMatches(
          File('android/app/src/main/res/$dir/colors.xml').readAsStringSync(),
        )
        .map((m) => m[1]!)
        .toSet();
    expect(colors('values-night'), colors('values'));

    for (final n in [
      'widget_ada',
      'widget_qada',
      'widget_combined',
      'widget_header',
      'widget_ada_row',
      'widget_qada_row',
    ]) {
      expect(read(n), isNot(contains('android:text="')), reason: n);
    }
  });

  // FR-015.2/.3, ADR-013: Kotlin providers match the Dart names, key and tap URI.
  test('M8 PrayerWidgets.kt matches the Dart widget contract', () {
    final kt = File(
      'android/app/src/main/kotlin/uz/prayertracker/prayer_tracker/PrayerWidgets.kt',
    ).readAsStringSync();
    expect(kt, contains('package uz.prayertracker.prayer_tracker'));
    for (final n in kWidgetNames) {
      expect(kt, contains('class $n : SquaresWidget()'), reason: n);
    }
    for (final s in [
      'HomeWidgetBackgroundIntent.getBroadcast',
      'HomeWidgetLaunchIntent.getActivity',
      '"prayertracker"',
      '"tick"',
      '"fill"',
      '"item"',
      '"day"',
      '"$kWidgetKey"',
      // RemoteViews are reapplied onto old views: the data path must undo the empty state.
      'setViewVisibility(R.id.empty, View.GONE)',
      'setViewVisibility(ADA[i], View.VISIBLE)',
      'setViewVisibility(QADA[i], View.VISIBLE)',
      // Widget redesign: keys read from the JSON, state drawables, re-render on resize.
      'abstract class SquaresWidget : HomeWidgetProvider()',
      'onAppWidgetOptionsChanged',
      '"qadaTitle"',
      '"made"',
      'R.drawable.wg_btn_on',
      'R.drawable.wg_btn_current',
      'R.drawable.wg_btn_off',
    ]) {
      expect(kt, contains(s), reason: s);
    }
  });

  // FR-018, NFR-007 (PLAN-010 V16, W-1): launcher and widget labels come from string resources.
  test('V16 manifest labels use string resources', () {
    final xml = File('android/app/src/main/AndroidManifest.xml')
        .readAsStringSync();
    expect(xml, contains('android:label="@string/app_name"'));
    expect(xml, isNot(contains('android:label="prayer_tracker"')));
    final receivers = [
      for (final m in RegExp(
        r'<receiver\b[^>]*?(?:/>|>[\s\S]*?</receiver>)',
      ).allMatches(xml))
        m[0]!,
    ];
    for (final (cls, x) in [
      ('AdaWidget', 'ada'),
      ('QadaWidget', 'qada'),
      ('CombinedWidget', 'combined'),
    ]) {
      final r = receivers.singleWhere((r) => r.contains('.$cls"'));
      expect(
        r,
        contains('android:label="@string/widget_${x}_label"'),
        reason: cls,
      );
    }
  });

  // FR-018 (PLAN-010 V17): widget picker descriptions.
  test('V17 widget info has a description and a preview image', () {
    for (final x in ['ada', 'qada', 'combined']) {
      expect(
        File('android/app/src/main/res/xml/widget_${x}_info.xml')
            .readAsStringSync(),
        contains('android:description="@string/widget_${x}_desc"'),
        reason: x,
      );
      // Owner: the widget picker shows a preview image of each widget; the PNG must exist.
      expect(
        File('android/app/src/main/res/xml/widget_${x}_info.xml').readAsStringSync(),
        contains('android:previewImage="@drawable/widget_${x}_preview"'),
        reason: x,
      );
      expect(File('android/app/src/main/res/drawable-nodpi/widget_${x}_preview.png').existsSync(), isTrue, reason: x);
    }
  });

  // FR-018, NFR-007 (PLAN-010 V18): same 7 names per language; app and Ada/Qada names equal the ARB.
  test('V18 strings.xml per language match the ARB', () {
    const names = {
      'app_name',
      'widget_ada_label',
      'widget_qada_label',
      'widget_combined_label',
      'widget_ada_desc',
      'widget_qada_desc',
      'widget_combined_desc',
    };
    for (final (dir, lang) in [
      ('values', 'en'),
      ('values-uz', 'uz'),
      ('values-ru', 'ru'),
    ]) {
      final xml = File('android/app/src/main/res/$dir/strings.xml')
          .readAsStringSync();
      final s = {
        for (final m in RegExp(
          r'<string name="([^"]+)">([^<]*)</string>',
        ).allMatches(xml))
          m[1]!: m[2]!.replaceAll(r"\'", "'"),
      };
      expect(s.keys.toSet(), names, reason: dir);
      final arb = jsonDecode(
        File('lib/l10n/app_$lang.arb').readAsStringSync(),
      ) as Map<String, dynamic>;
      expect(s['app_name'], arb['appTitle'], reason: dir);
      expect(s['widget_ada_label'], arb['sectionAda'], reason: dir);
      expect(s['widget_qada_label'], arb['sectionQada'], reason: dir);
    }
  });

  // Owner: launcher icon A is vector-only: adaptive on API 26+, a layer-list of the same layers on API 24-25.
  test('I1 launcher icon A', () {
    for (final dir in ['mipmap-anydpi-v26', 'mipmap']) {
      final xml = File('android/app/src/main/res/$dir/ic_launcher.xml').readAsStringSync();
      expect(xml, contains('@drawable/ic_launcher_fg'), reason: dir);
      expect(xml, contains('@color/ic_launcher_bg'), reason: dir);
    }
    expect(Directory('android/app/src/main/res').listSync().whereType<Directory>().where(
      (d) => d.path.contains('mipmap-') && File('${d.path}/ic_launcher.png').existsSync(),
    ), isEmpty); // no stale Flutter PNG shadows the vector icon
  });
}
