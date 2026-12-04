import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// An import or export of anything under modules/ or of modules.dart.
final modulesImport = RegExp(
  r'''^\s*(import|export)\s+['"][^'"]*\bmodules(\.dart|/)''',
  multiLine: true,
);

void main() {
  // FR-019.4, NFR-009 AC-3: core never imports a module; modules plug in through module.dart only.
  test('V14 no lib/core file imports modules', () {
    final files = Directory('lib/core')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.dart'))
        .toList();
    expect(files, isNotEmpty);
    for (final f in files) {
      final m = modulesImport.firstMatch(f.readAsStringSync());
      expect(m?.group(0), isNull, reason: f.path);
    }
  });

  // FR-019.4: the guard regex catches module imports and spares core's own module*.dart files.
  test('V14 self-check of the import regex', () {
    for (final l in [
      "import '../modules/prayer/x.dart';",
      "import 'package:prayer_tracker/modules.dart';",
      "import '../../modules.dart';",
    ]) {
      expect(modulesImport.hasMatch(l), isTrue, reason: l);
    }
    for (final l in ["import 'module_ui.dart';", "import 'module.dart';"]) {
      expect(modulesImport.hasMatch(l), isFalse, reason: l);
    }
  });
}
