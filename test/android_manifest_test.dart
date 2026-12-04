import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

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
}
