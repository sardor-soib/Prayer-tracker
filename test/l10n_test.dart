import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> arb(String loc) =>
    jsonDecode(File('lib/l10n/app_$loc.arb').readAsStringSync())
        as Map<String, dynamic>;

Set<String> keysOf(Map<String, dynamic> m) =>
    m.keys.where((k) => !k.startsWith('@')).toSet();

void main() {
  final en = arb('en'), uz = arb('uz'), ru = arb('ru');
  final all = {'en': en, 'uz': uz, 'ru': ru};

  // NFR-007 AC-2, FR-018.1 AC-1: three locales with the same 40 keys, every value a non-empty String.
  test('T15 same key set in en/uz/ru', () {
    expect(keysOf(uz), keysOf(en));
    expect(keysOf(ru), keysOf(en));
    expect(keysOf(en).length, 40);
    for (final e in all.entries) {
      expect(e.value['@@locale'], e.key);
      for (final k in keysOf(e.value)) {
        expect(e.value[k], isA<String>(), reason: '${e.key}.$k');
        expect(
          (e.value[k] as String).trim(),
          isNotEmpty,
          reason: '${e.key}.$k',
        );
      }
      expect(e.value.containsKey('nextMarker'), isFalse, reason: e.key);
      expect(e.value.containsKey('currentPrayer'), isFalse, reason: e.key);
      expect((e.value['qadaLeft'] as String), contains('{n}'), reason: e.key);
      for (final p in ['{weekday}', '{day}', '{month}']) {
        expect(
          (e.value['headerDate'] as String),
          contains(p),
          reason: '${e.key} $p',
        );
      }
    }
    expect(keysOf(en), containsAll([for (var i = 1; i <= 7; i++) 'weekday$i']));
    expect(keysOf(en), containsAll([for (var i = 1; i <= 12; i++) 'month$i']));
    expect(keysOf(en), isNot(contains('weekday8')));
    expect(keysOf(en), isNot(contains('month13')));
  });

  // NFR-007 AC-1: no hard-coded user-visible strings in lib/ outside the generated l10n.
  test('T16 no hard-coded user-visible strings', () {
    // shortcut: heuristic grep; replace with a custom lint if it misses cases.
    final bad = RegExp(
      r'''(Text\(|label:|title:|tooltip:|hint:)\s*['"](?!\$)''',
    );
    final hits = <String>[];
    final files = Directory('lib')
        .listSync(recursive: true)
        .whereType<File>()
        .where(
          (f) =>
              f.path.endsWith('.dart') &&
              !f.path.replaceAll('\\', '/').startsWith('lib/l10n/'),
        );
    expect(files, isNotEmpty);
    for (final f in files) {
      final lines = f.readAsLinesSync();
      for (var i = 0; i < lines.length; i++) {
        if (bad.hasMatch(lines[i])) {
          hits.add('${f.path}:${i + 1}: ${lines[i].trim()}');
        }
      }
    }
    expect(hits, isEmpty);
    // The guard itself: it catches a literal and lets a pure interpolation through.
    expect(bad.hasMatch("Text('Today')"), isTrue);
    expect(bad.hasMatch('label: "Fajr"'), isTrue);
    expect(bad.hasMatch(r"Text('${d.owed[item]}')"), isFalse);
    expect(bad.hasMatch('Text(l.tabToday)'), isFalse);
  });

  // FR-018.3 AC-1, US-025 AC-4: prayer names per locale (D7, new-alphabet uz).
  test('T17 prayer names per locale', () {
    expect(uz['fajr'], 'Bomdod');
    expect(uz['dhuhr'], 'Peşin');
    expect(uz['maghrib'], 'Şom');
    expect(uz['qiyam'], 'Qiyom');
    expect(ru['fajr'], 'Фаджр');
    expect(ru['qiyam'], 'Кыям');
    expect(en['fajr'], 'Fajr');
    expect(en['qiyam'], 'Qiyam');
    expect(keysOf(en), isNot(contains('tahajjud')));
  });
}
