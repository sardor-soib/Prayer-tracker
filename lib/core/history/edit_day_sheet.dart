import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../app_scope.dart';
import '../box.dart';
import '../module_ui.dart';
import '../ui/day_cell.dart';
import '../ui/l10n_dates.dart';
import '../ui/theme.dart';

/// Edit one closed day: each obligatory item's state and (women) the menstruation flag. Writes at once (D2).
Future<void> showEditDaySheet(BuildContext c, ModuleUi m, String date) => showModalBottomSheet<void>(
  context: c,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => _EditDay(m, date),
);

class _EditDay extends StatefulWidget {
  const _EditDay(this.m, this.date);
  final ModuleUi m;
  final String date;

  @override
  State<_EditDay> createState() => _EditDayState();
}

class _EditDayState extends State<_EditDay> {
  Map<String, BoxState>? _states;
  bool _menstrual = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_states == null) _reload();
  }

  Future<void> _reload() async {
    final repo = AppScope.of(context).repo;
    final boxes = await repo.range(widget.m.module.id, widget.date, widget.date);
    final menstrual = await repo.isMenstrual(widget.date);
    if (mounted) {
      setState(() {
        _states = {for (final b in boxes) b.item: b.state};
        _menstrual = menstrual;
      });
    }
  }

  Future<void> _write(Future<Object?> f) async {
    await f;
    await _reload();
  }

  @override
  Widget build(BuildContext context) {
    final states = _states;
    if (states == null) return const SizedBox(height: 120);
    final scope = AppScope.of(context), s = scope.settings, mod = widget.m.module;
    final l = AppLocalizations.of(context);
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final ac = AppColors.of(context);
    final qada = mod.qadaItems(s);
    final items = [
      for (final i in mod.items(s))
        if (qada.contains(i)) i,
    ];

    String text(BoxState? st) => switch (st) {
      BoxState.ada => l.stateOnTime,
      BoxState.qada => l.stateMadeUp,
      BoxState.owed => l.stateOwed,
      BoxState.menstrual when s.female => l.stateMenstrual,
      _ => l.stateNoRecord,
    };
    (Color, DayMark)? cell(BoxState? st) => switch (st) {
      BoxState.ada => (ac.dayOntime, DayMark.fill),
      BoxState.qada => (ac.dayMadeup, DayMark.dot),
      BoxState.owed => (ac.dayNone, DayMark.ring),
      BoxState.menstrual when s.female => (ac.dayMenstrual, DayMark.fill),
      _ => null,
    };
    final choices = {
      BoxState.ada: l.stateOnTime,
      BoxState.qada: l.stateMadeUp,
      BoxState.owed: l.stateOwed,
      if (s.female) BoxState.menstrual: l.stateMenstrual,
    };

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(fullDate(l, widget.date), style: tt.titleMedium),
            const SizedBox(height: 16),
            Card(
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (final i in items) ...[
                    if (i != items.first) const Divider(),
                    PopupMenuButton<BoxState>(
                      key: ValueKey('edit-$i'),
                      tooltip: widget.m.itemName(context, i),
                      onSelected: (st) => _write(scope.repo.setManual(mod.id, i, widget.date, st)),
                      itemBuilder: (_) => [
                        for (final e in choices.entries)
                          PopupMenuItem(key: ValueKey('state-${e.key.name}'), value: e.key, child: Text(e.value)),
                      ],
                      child: SizedBox(
                        height: 56,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: Row(
                            children: [
                              Expanded(child: Text(widget.m.itemName(context, i), style: tt.bodyLarge)),
                              Text(text(states[i]), style: tt.bodyMedium!.copyWith(color: cs.onSurfaceVariant)),
                              const SizedBox(width: 12),
                              switch (cell(states[i])) {
                                (final c, final mark) => DayCell(c, mark, size: 16),
                                null => Container(
                                  width: 16,
                                  height: 16,
                                  decoration: BoxDecoration(
                                    border: Border.all(width: 1.5, color: cs.outline),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                              },
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (s.female) ...[
              const SizedBox(height: 16),
              Card(
                child: SwitchListTile(
                  key: const ValueKey('edit-menstrual'),
                  title: Text(l.menstruationDay),
                  subtitle: Text(l.menstruationDayHint),
                  value: _menstrual,
                  onChanged: (v) => _write(() async {
                    for (final x in scope.modules) {
                      await x.module.setMenstrual(widget.date, v);
                    }
                  }()),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
