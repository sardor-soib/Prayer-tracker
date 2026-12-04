import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Package names declared under dependencies / dev_dependencies in pubspec.yaml.
Set<String> deps(String yaml) {
  final names = <String>{};
  var inDeps = false;
  for (final line in yaml.split('\n')) {
    if (RegExp(r'^\S').hasMatch(line)) {
      inDeps =
          line.startsWith('dependencies:') ||
          line.startsWith('dev_dependencies:');
      continue;
    }
    final m = RegExp(r'^  ([a-z0-9_]+):').firstMatch(line);
    if (inDeps && m != null) names.add(m.group(1)!);
  }
  return names;
}

bool banned(String n) =>
    n.contains('chart') ||
    n.startsWith('syncfusion') ||
    n == 'provider' ||
    n.contains('riverpod') ||
    n.contains('bloc') ||
    n == 'get' ||
    n == 'getx' ||
    const [
      'firebase',
      'analytics',
      'crash',
      'sentry',
      'bugsnag',
      'mixpanel',
      'amplitude',
      'appsflyer',
      'datadog',
      'instabug',
      'newrelic',
    ].any(n.contains);

void main() {
  // FR-013.3 AC-1, US-018 AC-3, ADR-007, NFR-004 AC-3: no chart, state-management or tracking packages.
  test('T16 pubspec has no chart, state-management, analytics or crash package', () {
    final d = deps(File('pubspec.yaml').readAsStringSync());
    expect(
      d,
      containsAll(['sqflite', 'shared_preferences', 'flutter_test']),
    ); // parser sees the real list
    expect(d.where(banned), isEmpty);
  });

  test('T16 guard catches chart, state-management, analytics or crash package', () {
    const yaml =
        'name: x\ndependencies:\n  fl_chart: ^1.0.0\n  flutter_bloc: ^9.0.0\n  get: ^4.0.0\n'
        '  syncfusion_flutter_charts: ^1.0.0\n  flutter_riverpod: ^2.0.0\n  provider: ^6.0.0\n'
        '  firebase_analytics: ^1.0.0\n  firebase_crashlytics: ^1.0.0\n  sentry_flutter: ^1.0.0\n'
        '  mixpanel_flutter: ^1.0.0\n  http: ^1.0.0\nflutter:\n  provider: x\n';
    final d = deps(yaml);
    expect(d.where(banned).toSet(), {
      'fl_chart',
      'flutter_bloc',
      'get',
      'syncfusion_flutter_charts',
      'flutter_riverpod',
      'provider',
      'firebase_analytics',
      'firebase_crashlytics',
      'sentry_flutter',
      'mixpanel_flutter',
    });
    expect(banned('http'), isFalse);
    expect(banned('sqflite'), isFalse);
  });
}
