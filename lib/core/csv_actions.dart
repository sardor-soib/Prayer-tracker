import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../l10n/app_localizations.dart';
import 'app_scope.dart';
import 'box.dart';
import 'csv.dart';
import 'dates.dart';

/// Platform seam over share_plus and file_picker (PLAN-006 D2); tests pass a fake through [AppScope.files].
class CsvFiles {
  const CsvFiles();

  /// share_plus writes the bytes to its temp dir and serves them through its non-exported FileProvider.
  Future<void> share(String name, String csv) async {
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(utf8.encode(csv), mimeType: 'text/csv')],
        fileNameOverrides: [name],
      ),
    );
  }

  /// null = cancelled. Throws if the file is over [kMaxCsvBytes] (checked before reading).
  Future<Uint8List?> pick() async {
    // FileType.any: Android MIME types of .csv vary, a custom filter can grey out valid files; parseCsv is the gate.
    final f = await FilePicker.pickFile(type: FileType.any);
    if (f == null) return null;
    final n = await f.length();
    if (n != null && n > kMaxCsvBytes) throw StateError('file too large');
    // Some providers report no size: stream and stop at the cap so a huge file is never loaded (review W-1).
    return readCapped(f.readAsByteStream(), kMaxCsvBytes);
  }
}

/// Collects [s] but throws as soon as more than [cap] bytes arrive.
Future<Uint8List> readCapped(Stream<List<int>> s, int cap) async {
  final b = BytesBuilder(copy: false);
  await for (final chunk in s) {
    b.add(chunk);
    if (b.length > cap) throw StateError('file too large');
  }
  return b.takeBytes();
}

/// Share every module's history as one CSV (PLAN-006 D8). A dismissed share sheet is a normal result.
Future<void> exportHistory(BuildContext c) async {
  final scope = AppScope.of(c);
  final messenger = ScaffoldMessenger.of(c);
  final l = AppLocalizations.of(c);
  try {
    final boxes = <Box>[
      for (final m in scope.modules) ...await scope.repo.range(m.module.id, '0000-01-01', '9999-12-31'),
    ];
    final menstrual = await scope.repo.menstrualDates('0000-01-01', '9999-12-31');
    await scope.files.share('prayer-history-${ymd(scope.start.clock())}.csv', exportCsv(boxes, menstrual));
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(l.exportFailed))); // no detail (NFR-004)
  }
}

/// Pick, validate the whole file, confirm, then replace all history atomically (PLAN-006 D7).
Future<void> importHistory(BuildContext c) async {
  final scope = AppScope.of(c);
  final messenger = ScaffoldMessenger.of(c);
  final l = AppLocalizations.of(c);
  void invalid() => messenger.showSnackBar(SnackBar(content: Text(l.importInvalid)));

  ({List<Box> boxes, Set<String> menstrual})? p;
  try {
    final bytes = await scope.files.pick();
    if (bytes == null) return;
    if (bytes.length > kMaxCsvBytes) return invalid();
    p = parseCsv(utf8.decode(bytes), {for (final m in scope.modules) m.module.id: m.module.allItems});
  } catch (_) {
    // exception text is never shown or logged (NFR-004)
  }
  if (p == null) return invalid();

  if (!c.mounted || await _confirm(c, p.boxes.length) != true) return;
  try {
    await scope.repo.replaceAll(p.boxes, p.menstrual);
  } catch (_) {
    return invalid(); // the transaction rolled back; old history is intact
  }
  messenger.showSnackBar(SnackBar(content: Text(l.importDone)));
  await scope.start.run(); // day check (markers untouched, OQ-1) and notify listeners
}

Future<bool?> _confirm(BuildContext c, int count) {
  final l = AppLocalizations.of(c);
  return showDialog<bool>(
    context: c,
    builder: (c) => AlertDialog(
      title: Text(l.importConfirmTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l.importConfirmBody),
          const SizedBox(height: 12),
          Text(l.importRecords(count)),
          const SizedBox(height: 12),
          Text(l.importGapNote), // W-6: the gap after the file's last date stays unrecorded
        ],
      ),
      actions: [
        TextButton(
          key: const Key('import-cancel'),
          onPressed: () => Navigator.pop(c, false),
          child: Text(MaterialLocalizations.of(c).cancelButtonLabel),
        ),
        TextButton(
          key: const Key('import-replace'),
          style: TextButton.styleFrom(foregroundColor: Theme.of(c).colorScheme.error),
          onPressed: () => Navigator.pop(c, true),
          child: Text(l.importReplace),
        ),
      ],
    ),
  );
}
