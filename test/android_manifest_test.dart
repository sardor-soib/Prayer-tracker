import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // NFR-004 AC-5 / ADR-016: release builds need INTERNET for Aladhan; history must not go to cloud backup.
  test('main manifest declares INTERNET and disables backup', () {
    final xml = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    expect(xml, contains('<uses-permission android:name="android.permission.INTERNET"'));
    expect(xml, contains('android:allowBackup="false"'));
  });
}
