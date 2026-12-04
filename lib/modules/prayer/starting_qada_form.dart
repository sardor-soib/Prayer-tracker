import 'package:material_ui/material_ui.dart';

import '../../core/app_scope.dart';
import '../../core/dates.dart';
import '../../core/ui/l10n_dates.dart';
import '../../core/ui/theme.dart';
import '../../l10n/app_localizations.dart';
import 'prayer_module.dart';
import 'starting_qada.dart';
import 'today_section.dart';

enum StartingMode { age, years, days, custom }

/// Redo from Settings (D10): a full-height sheet; dismissing it cancels.
Future<void> showStartingQadaRedo(BuildContext c, PrayerModule module, DateTime Function() clock) =>
    showModalBottomSheet<void>(
      context: c,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (s) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(s).bottom),
        child: StartingQadaForm(module: module, clock: clock, redo: true, onDone: () async => Navigator.pop(s)),
      ),
    );

/// Starting qada by age, years, days or per prayer (D10). Nothing is written before Confirm (FR-008.5).
class StartingQadaForm extends StatefulWidget {
  const StartingQadaForm({
    super.key,
    required this.module,
    required this.clock,
    required this.onDone,
    this.redo = false,
    this.prepare,
  });
  final PrayerModule module;
  final DateTime Function() clock;
  final Future<void> Function() onDone;
  final bool redo;

  /// Awaited once before the prayer day is read, so it is right before Fajr (PLAN-010 D2).
  final Future<void> Function()? prepare;

  @override
  State<StartingQadaForm> createState() => _StartingQadaFormState();
}

class _StartingQadaFormState extends State<StartingQadaForm> {
  StartingMode? _mode;
  final _text = <String, TextEditingController>{}; // 'years', 'days', 'bulugh', or an item id
  DateTime? _birth, _start;
  bool _busy = false, _tooMany = false;

  late final Future<void> _ready;

  TextEditingController _c(String k) => _text.putIfAbsent(k, TextEditingController.new);

  @override
  void initState() {
    super.initState();
    _ready = widget.prepare?.call() ?? Future.value();
  }

  @override
  void dispose() {
    for (final c in _text.values) {
      c.dispose();
    }
    super.dispose();
  }

  List<String> get _items {
    final m = widget.module, q = m.qadaItems(m.settings);
    return [
      for (final i in m.items(m.settings))
        if (q.contains(i)) i,
    ];
  }

  /// Owed per item, or null while a required input is missing or invalid (FR-008.7).
  Map<String, int>? _owed() {
    final items = _items;
    int? n(String k) => parseCount(_c(k).text);
    switch (_mode) {
      case StartingMode.years:
        final y = n('years');
        return y == null ? null : owedByYears(y, items);
      case StartingMode.days:
        final d = n('days');
        return d == null ? null : owedByDays(d, items);
      case StartingMode.age:
        final b = n('bulugh'), birth = _birth, start = _start;
        // 1..99 also keeps birth.year + bulugh inside DateTime's range.
        if (b == null || b < 1 || b > 99 || birth == null || start == null) return null;
        return owedByAge(birth: birth, bulughAge: b, prayingStart: start, items: items);
      case StartingMode.custom:
        final out = {for (final i in items) i: n(i)};
        return out.values.contains(null) ? null : out.map((k, v) => MapEntry(k, v!));
      case null:
        return null;
    }
  }

  void _changed() => setState(() => _tooMany = false);

  Future<void> _pick(bool birth) async {
    await _ready;
    if (!mounted) return;
    final now = widget.clock();
    var last = now;
    if (!birth) {
      // generateHistory refuses a praying start after firstDay (review B-1); firstDay itself is allowed.
      final f = parseYmd(widget.module.settings.firstDay ?? await widget.module.prayerDay(now));
      last = DateTime(f.year, f.month, f.day);
      if (!mounted) return;
    }
    final init = (birth ? _birth : _start) ?? last;
    final d = await showDatePicker(
      context: context,
      initialDate: init.isAfter(last) ? last : init,
      firstDate: DateTime(1900),
      lastDate: last,
      initialEntryMode: DatePickerEntryMode.input,
    );
    if (d == null || !mounted) return;
    setState(() {
      birth ? _birth = d : _start = d;
      _tooMany = false;
    });
  }

  Future<void> _confirm(Map<String, int> owed) async {
    final l = AppLocalizations.of(context);
    if (widget.redo) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(l.startingRedoTitle),
          content: Text(l.startingRedoBody),
          actions: [
            TextButton(
              key: const ValueKey('starting-redo-cancel'),
              onPressed: () => Navigator.pop(c, false),
              child: Text(MaterialLocalizations.of(c).cancelButtonLabel),
            ),
            TextButton(
              key: const ValueKey('starting-redo-ok'),
              onPressed: () => Navigator.pop(c, true),
              child: Text(l.startingConfirm),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    final start = widget.redo ? AppScope.of(context).start : null;
    setState(() => _busy = true);
    try {
      await _ready;
      await widget.module.applyStartingQada(
        owed,
        prayingStart: _mode == StartingMode.age ? _start : null,
        now: widget.clock(),
      );
      await start?.run(); // Today, History and qada counts reload
      await widget.onDone();
    } on ArgumentError {
      // Over kMaxStartingDays (FR-008.10): nothing written.
      if (mounted) setState(() => _tooMany = true);
    } finally {
      if (mounted) setState(() => _busy = false); // a DB error must not leave Confirm disabled (review W-4)
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final muted = TextStyle(color: cs.onSurfaceVariant);
    final items = _items, owed = _owed();

    Widget field(String k, String label) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        key: ValueKey('starting-$k'),
        controller: _c(k),
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: label, border: const OutlineInputBorder()),
        onChanged: (_) => _changed(),
      ),
    );
    Widget date(String k, String label, DateTime? v, bool birth) => Card(
      clipBehavior: Clip.antiAlias,
      margin: const EdgeInsets.only(bottom: 12),
      child: ListTile(
        key: ValueKey('starting-$k'),
        title: Text(label),
        subtitle: v == null ? null : Text(fullDate(l, ymd(v))),
        trailing: const Icon(Icons.calendar_today_outlined),
        onTap: () => _pick(birth),
      ),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.redo) ...[Text(l.startingQada, style: tt.titleMedium), const SizedBox(height: 8)],
                Text(l.startingHint, style: tt.bodyMedium!.merge(muted)),
                const SizedBox(height: 16),
                SegmentedButton<StartingMode>(
                  key: const ValueKey('starting-mode'),
                  segments: [
                    for (final (m, label) in [
                      (StartingMode.age, l.startingByAge),
                      (StartingMode.years, l.startingYears),
                      (StartingMode.days, l.startingDays),
                      (StartingMode.custom, l.startingCustom),
                    ])
                      ButtonSegment(
                        value: m,
                        label: Text(label, key: ValueKey('starting-mode-${m.name}')),
                      ),
                  ],
                  selected: {?_mode},
                  emptySelectionAllowed: true,
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => setState(() {
                    _mode = s.firstOrNull ?? _mode;
                    _tooMany = false;
                  }),
                ),
                const SizedBox(height: 16),
                ...switch (_mode) {
                  StartingMode.years => [field('years', l.startingYears)],
                  StartingMode.days => [field('days', l.startingDays)],
                  StartingMode.age => [
                    date('birth', l.startingBirth, _birth, true),
                    field('bulugh', l.startingBulugh),
                    date('praying-start', l.startingPrayingStart, _start, false),
                  ],
                  StartingMode.custom => [for (final i in items) field(i, prayerName(l, i))],
                  null => const <Widget>[],
                },
                if (owed != null)
                  for (final i in items)
                    Text(
                      l.startingPreview(prayerName(l, i), owed[i]!),
                      key: ValueKey('starting-preview-$i'),
                      style: tt.bodyMedium!.copyWith(fontFeatures: kTabular),
                    ),
                if (_tooMany) ...[
                  const SizedBox(height: 8),
                  Text(
                    l.startingTooMany,
                    key: const ValueKey('starting-too-many'),
                    style: tt.bodyMedium!.copyWith(color: cs.error),
                  ),
                ],
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          // Wraps to two lines when Skip + Confirm do not fit (long ru labels at a large font scale).
          child: OverflowBar(
            alignment: widget.redo ? MainAxisAlignment.end : MainAxisAlignment.spaceBetween,
            overflowAlignment: OverflowBarAlignment.end,
            overflowSpacing: 8,
            children: [
              if (!widget.redo)
                TextButton(
                  key: const ValueKey('starting-skip'),
                  onPressed: _busy ? null : widget.onDone,
                  child: Text(l.startingSkip),
                ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (_busy) ...[
                    const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 2)),
                    const SizedBox(width: 16),
                  ],
                  FilledButton(
                    key: const ValueKey('starting-confirm'),
                    onPressed: owed == null || _busy ? null : () => _confirm(owed),
                    child: Text(l.startingConfirm),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
