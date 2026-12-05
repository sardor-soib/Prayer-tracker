import 'dart:convert';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:prayer_tracker/l10n/app_localizations.dart';
import 'package:prayer_tracker/modules/prayer/prayer_settings.dart';

Map<String, dynamic> arb(String loc) =>
    jsonDecode(File('lib/l10n/app_$loc.arb').readAsStringSync())
        as Map<String, dynamic>;

Set<String> keysOf(Map<String, dynamic> m) =>
    m.keys.where((k) => !k.startsWith('@')).toSet();

void main() {
  final en = arb('en'), uz = arb('uz'), ru = arb('ru');
  final all = {'en': en, 'uz': uz, 'ru': ru};

  // NFR-007 AC-2, FR-018.1 AC-1: three locales with the same 103 keys (PLAN-005 +34, PLAN-006 +10, PLAN-007 +2, PLAN-008 step 1 +17, step 2 +44, step 3 +5 -1 comingSoon = 151; PLAN-010 importGapNote +1 = 152; widget redesign widgetQadaTitle +1 = 153; critique qadaFilled, undo +2 = 155; intro +9, witr/qiyam notes +2 = 166), every value a non-empty String.
  test('T15 same key set in en/uz/ru', () {
    expect(keysOf(uz), keysOf(en));
    expect(keysOf(ru), keysOf(en));
    expect(keysOf(en).length, 166);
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

  // NFR-007 AC-1/AC-2, PLAN-005 (owner-approved wording): History keys per locale.
  const history = {
    'viewByDays': ['By days', 'Kunlar böyiça', 'По дням'],
    'viewByPrayer': ['By prayer', 'Namozlar böyiça', 'По намазам'],
    'legendAllOnTime': ['All on time', 'Hammasi vaqtida', 'Все вовремя'],
    'legendSomeOwed': ['Some owed', 'Qisman qarz', 'Есть долг'],
    'legendAllOwed': ['All owed', 'Hammasi qarz', 'Всё в долг'],
    'stateOnTime': ['On time', 'Vaqtida', 'Вовремя'],
    'stateMadeUp': ['Made up', 'Qazo qilingan', 'Восполнено'],
    'stateOwed': ['Owed', 'Qarz', 'Долг'],
    'stateMenstrual': ['Menstruation', 'Hayz', 'Менструация'],
    'stateNoRecord': ['No record', 'Yozuv yöq', 'Нет записи'],
    'stateToday': ['Today', 'Bugun', 'Сегодня'],
    'historyEarlier': ['Earlier', 'Oldinroq', 'Раньше'],
    'historyLater': ['Later', 'Keyinroq', 'Позже'],
    'graphTitle': ['Qada left', 'Qolgan qazo', 'Остаток каза'],
    'graphMonthDelta': [
      '{delta} this month',
      'bu oy {delta}',
      '{delta} за месяц',
    ],
    'menstruationDay': ['Menstruation day', 'Hayz kuni', 'День менструации'],
    'menstruationDayHint': [
      'Owed prayers on this day turn grey. Prayed ones stay.',
      'Bu kundagi qarz namozlar kulrang böladi. Öqilganlari qoladi.',
      'Долги этого дня станут серыми. Прочитанные останутся.',
    ],
    // PLAN-006 OQ-2 (owner-approved 2026-12-03): CSV export/import.
    'historyMenu': [
      'Export or import',
      'Eksport yoki import',
      'Экспорт или импорт',
    ],
    'exportHistory': [
      'Export history',
      'Tarixni eksport qilish',
      'Экспорт истории',
    ],
    'importHistory': [
      'Import history',
      'Tarixni import qilish',
      'Импорт истории',
    ],
    'importConfirmTitle': [
      'Replace history?',
      'Tarix almaştirilsinmi?',
      'Заменить историю?',
    ],
    'importConfirmBody': [
      'This replaces your current history. This cannot be undone.',
      'Bu joriy tarixingizni almaştiradi. Buni qaytarib bölmaydi.',
      'Это заменит всю текущую историю. Отменить нельзя.',
    ],
    'importRecords': [
      'Records in the file: {count}',
      'Fayldagi yozuvlar: {count}',
      'Записей в файле: {count}',
    ],
    'importReplace': [
      'Replace history',
      'Tarixni almaştirish',
      'Заменить историю',
    ],
    'importDone': [
      'History imported',
      'Tarix import qilindi',
      'История импортирована',
    ],
    'importInvalid': [
      "This file can't be imported. Nothing was changed.",
      'Bu faylni import qilib bölmaydi. Hech narsa özgarmadi.',
      'Этот файл нельзя импортировать. Ничего не изменено.',
    ],
    'exportFailed': [
      'Could not export history.',
      'Tarixni eksport qilib bölmadi.',
      'Не удалось экспортировать историю.',
    ],
  };
  const shortMonths = {
    'en': [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ],
    'uz': [
      'yan',
      'fev',
      'mar',
      'apr',
      'may',
      'iyn',
      'iyl',
      'avg',
      'sen',
      'okt',
      'noy',
      'dek',
    ],
    'ru': [
      'янв',
      'фев',
      'мар',
      'апр',
      'май',
      'июн',
      'июл',
      'авг',
      'сен',
      'окт',
      'ноя',
      'дек',
    ],
  };
  const patterns = {
    'monthYear': ['{month}', '{year}'],
    'historyRange': ['{start}', '{end}'],
    'fullDate': ['{weekday}', '{day}', '{month}', '{year}'],
    'cellLabel': ['{date}', '{state}'],
    'cellLabelItem': ['{date}', '{item}', '{state}'],
    'importRecords': ['{count}'],
  };

  test('T15 History keys: approved wording en/uz/ru', () {
    const locs = ['en', 'uz', 'ru'];
    for (final e in history.entries) {
      for (var i = 0; i < 3; i++) {
        expect(all[locs[i]]![e.key], e.value[i], reason: '${locs[i]}.${e.key}');
      }
    }
    for (final e in shortMonths.entries) {
      for (var m = 1; m <= 12; m++) {
        expect(
          all[e.key]!['monthShort$m'],
          e.value[m - 1],
          reason: '${e.key}.monthShort$m',
        );
      }
      expect(all[e.key]!.containsKey('monthShort13'), isFalse);
      expect(all[e.key]!.containsKey('monthShort0'), isFalse);
    }
    expect(en['monthYear'], '{month} {year}');
    expect(en['historyRange'], '{start} – {end}');
    expect(en['fullDate'], '{weekday}, {day} {month} {year}');
    expect(en['cellLabel'], '{date}: {state}');
    expect(en['cellLabelItem'], '{date}, {item}: {state}');
    for (final loc in locs) {
      for (final p in patterns.entries) {
        for (final ph in p.value) {
          expect(
            all[loc]![p.key] as String,
            contains(ph),
            reason: '$loc.${p.key} $ph',
          );
        }
      }
      expect(
        all[loc]!['graphMonthDelta'] as String,
        contains('{delta}'),
        reason: loc,
      );
    }
    // year is a String placeholder: no "2,026" grouping.
    Map<String, dynamic> ph(String k) =>
        (en['@$k'] as Map<String, dynamic>)['placeholders']
            as Map<String, dynamic>;
    expect((ph('fullDate')['year'] as Map)['type'], 'String');
    expect((ph('fullDate')['day'] as Map)['type'], 'int');
    expect((ph('monthYear')['year'] as Map)['type'], 'String');
    expect((ph('graphMonthDelta')['delta'] as Map)['type'], 'String');
    expect(
      (ph('importRecords')['count'] as Map)['type'],
      'int',
    ); // PLAN-006 OQ-2
  });

  // NFR-007, D7 (new Latin alphabet): no apostrophe letters in the new uz values.
  test('T15 uz History values use the new alphabet', () {
    final keys = [
      ...history.keys,
      for (var m = 1; m <= 12; m++) 'monthShort$m',
      ...patterns.keys,
    ];
    for (final k in keys) {
      final v = uz[k] as String;
      expect(v, isNot(contains("'")), reason: k);
      expect(v, isNot(contains('ʻ')), reason: k); // ʻ
      expect(v, isNot(contains('‘')), reason: k);
    }
    // The guard itself catches an old-alphabet word.
    expect("o'qilgan".contains("'"), isTrue);
  });

  // NFR-007 AC-1/AC-2, FR-018, PLAN-007 OQ-1 (owner-approved 2026-12-03): reminder text per locale, new-alphabet uz.
  test('L1 reminder keys: approved wording en/uz/ru', () {
    const reminder = {
      'reminderBody': [
        'Prayer time has started',
        'Namoz vaqti kirdi',
        'Наступило время намаза',
      ],
      'reminderChannel': [
        'Prayer reminders',
        'Namoz eslatmalari',
        'Напоминания о намазе',
      ],
    };
    const locs = ['en', 'uz', 'ru'];
    for (final e in reminder.entries) {
      for (var i = 0; i < 3; i++) {
        expect(all[locs[i]]![e.key], e.value[i], reason: '${locs[i]}.${e.key}');
      }
      final v = uz[e.key] as String;
      expect(v, isNot(contains("'")), reason: e.key);
      expect(v, isNot(contains('ʻ')), reason: e.key);
      expect(v, isNot(contains('‘')), reason: e.key);
      expect(
        v,
        isNot(matches(RegExp(r'\d'))),
        reason: e.key,
      ); // NFR-004: no counts on the lock screen
    }
  });

  // NFR-007 AC-1/AC-2, FR-018, PLAN-008 OQ-1 (owner-approved 2026-12-03): Step 2 keys per locale.
  test('L2 setup keys: approved wording en/uz/ru', () {
    const keys = {
      'location': ['Location', 'Joylaşuv', 'Местоположение'],
      'setupNext': ['Next', 'Keyingi', 'Далее'],
      'locationUseGps': [
        'Use my location',
        'Joylaşuvimni aniqlaş',
        'Определить автоматически',
      ],
      'locationFailed': [
        "Couldn't get your location. Type your city and country instead.",
        'Joylaşuvni aniqlab bölmadi. Şahar va mamlakatni yozing.',
        'Не удалось определить местоположение. Введите город и страну.',
      ],
      'locationPrivacy': [
        'To get prayer times, only your city or approximate location (about 1 km) is sent to api.aladhan.com. City suggestions send what you type to open-meteo.com, and your phone\'s own place lookup names a GPS fix. Nothing else leaves your phone.',
        'Namoz vaqtlarini olish uçun api.aladhan.com ga faqat şahringiz yoki taxminiy joylaşuvingiz (taxminan 1 km) yuboriladi. Şahar takliflari uçun yozganingiz open-meteo.com ga yuboriladi, GPS joyini esa telefonning öz xizmati nomlaydi. Boşqa hech narsa telefoningizdan çiqmaydi.',
        'Чтобы получить время намаза, на api.aladhan.com отправляется только город или примерное местоположение (около 1 км). Для подсказок городов введённый текст отправляется на open-meteo.com, а название места по GPS определяет сам телефон. Больше ничего не покидает телефон.',
      ],
      'method': ['Calculation method', 'Hisoblaş usuli', 'Метод расчёта'],
      'schoolStandard': [
        "Standard (Shafi'i, Maliki, Hanbali)",
        'Standart (Şofeiy, Molikiy, Hanbaliy)',
        'Стандартный (шафиитский, маликитский, ханбалитский)',
      ],
      'genderFemale': ['Woman', 'Ayol', 'Женщина'],
      'extraPrayers': [
        'Extra prayers',
        'Qöşimça namozlar',
        'Дополнительные намазы',
      ],
      'languagePhone': ['Phone language', 'Telefon tili', 'Язык телефона'],
      'remindersInexact': [
        'Reminders may be late. Allow exact alarms.',
        'Eslatmalar keçikişi mumkin. Aniq signallarga ruxsat bering.',
        'Напоминания могут опаздывать. Разрешите точные будильники.',
      ],
      'notificationsOff': [
        'Notifications are off for this app.',
        'Bu ilova uçun bildirişnomalar öçirilgan.',
        'Уведомления для приложения выключены.',
      ],
      'startingPreview': [
        '{prayer}: {n} owed',
        '{prayer}: {n} ta qazo',
        '{prayer}: долг {n}',
      ],
    };
    const locs = ['en', 'uz', 'ru'];
    for (final e in keys.entries) {
      for (var i = 0; i < 3; i++) {
        expect(all[locs[i]]![e.key], e.value[i], reason: '${locs[i]}.${e.key}');
      }
    }
    // OQ-2 B, D12: language names are endonyms, identical in all three files.
    const endonyms = {
      'langEn': 'English',
      'langUz': 'Özbekça',
      'langRu': 'Русский',
    };
    for (final e in endonyms.entries) {
      for (final loc in locs) {
        expect(all[loc]![e.key], e.value, reason: '$loc.${e.key}');
      }
    }
    for (final loc in locs) {
      for (final ph in ['{prayer}', '{n}']) {
        expect(all[loc]!['startingPreview'], contains(ph), reason: '$loc $ph');
      }
    }
    // D11: the Settings placeholder string is deleted from every file.
    for (final loc in locs) {
      expect(all[loc]!.containsKey('comingSoon'), isFalse, reason: loc);
    }
    // New alphabet: no apostrophe letters in any uz value (schoolStandard en keeps Shafi'i).
    for (final k in keysOf(uz)) {
      final v = uz[k] as String;
      expect(v, isNot(contains("'")), reason: k);
      expect(v, isNot(contains('ʻ')), reason: k);
      expect(v, isNot(contains('‘')), reason: k);
    }
  });

  // Owner OQ-4 B, NFR-007, FR-018.1, FR-009.2 AC-1: every Aladhan method (23 ids, no 6, no 99)
  // has a real name in en/uz/ru, and the ARBs hold exactly those method keys.
  test('L3 method names cover kAladhanMethods in every locale', () {
    expect(kAladhanMethods, hasLength(23));
    expect(kAladhanMethods, isNot(contains(6)));
    expect(kAladhanMethods, isNot(contains(99)));
    final want = {for (final id in kAladhanMethods) 'method$id'};
    final methodKey = RegExp(r'^method\d+$');
    for (final loc in ['en', 'uz', 'ru']) {
      final l = lookupAppLocalizations(Locale(loc));
      for (final id in kAladhanMethods) {
        final name = methodName(l, id);
        expect(name.trim(), isNotEmpty, reason: '$loc $id');
        expect(name, isNot('$id'), reason: '$loc $id');
        expect(name, all[loc]!['method$id'], reason: '$loc $id');
      }
      expect(
        keysOf(all[loc]!).where(methodKey.hasMatch).toSet(),
        want,
        reason: loc,
      );
      // Failure path: an id outside the list falls back to the plain number.
      expect(methodName(l, 99), '99');
      expect(methodName(l, 6), '6');
    }
    // A sample of the approved names (OQ-1).
    expect(en['method3'], 'Muslim World League');
    expect(uz['method3'], 'Musulmon olami ligasi');
    expect(ru['method3'], 'Всемирная исламская лига');
    expect(en['method14'], 'Spiritual Administration of Muslims of Russia');
    expect(uz['method13'], 'Diyanet, Turkiya');
    expect(ru['method23'], 'Министерство вакфов, Иордания');
  });
}
