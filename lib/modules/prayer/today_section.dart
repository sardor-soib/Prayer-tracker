import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/app_scope.dart';
import '../../core/box.dart';
import '../../core/dates.dart';
import '../../core/ui/l10n_dates.dart';
import '../../core/ui/item_row.dart';
import '../../core/ui/theme.dart';
import '../../l10n/app_localizations.dart';
import 'prayer_module.dart';

String prayerName(AppLocalizations l, String item) => switch (item) {
      'fajr' => l.fajr,
      'dhuhr' => l.dhuhr,
      'asr' => l.asr,
      'maghrib' => l.maghrib,
      'isha' => l.isha,
      'witr' => l.witr,
      'qiyam' => l.qiyam,
      _ => item,
    };

class _Day {
  const _Day(this.today, this.yesterday, this.times, this.states, this.owed, this.qada, this.menstrual);
  final String today, yesterday;
  final DayTimes? times;
  final Map<String, BoxState> states; // '<date>/<item>'
  final Map<String, int> owed;
  final List<String> qada; // display order
  final bool menstrual;
}

/// Prayer Today: header, Yesterday (until closed), Ada panel, Witr/Qiyam pair, Qada grid, menstruation switch.
class PrayerTodaySection extends StatefulWidget {
  const PrayerTodaySection({super.key, required this.module, required this.clock, this.onWrite});
  final PrayerModule module;
  final DateTime Function() clock;
  final VoidCallback? onWrite; // widget sync, not awaited (PLAN-009 D5.2)

  @override
  State<PrayerTodaySection> createState() => _PrayerTodaySectionState();
}

class _PrayerTodaySectionState extends State<PrayerTodaySection> {
  _Day? _d;
  Listenable? _l;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  // Redraw each minute; reload when the prayer day changed (W-5). No day check: Yesterday stays editable.
  void _schedule() {
    final n = widget.clock();
    _tick = Timer(Duration(seconds: 60 - n.second), () async {
      if (!mounted) return;
      final d = _d;
      if (d != null && await widget.module.prayerDay(widget.clock()) != d.today) {
        await _reload();
      } else if (mounted) {
        setState(() {});
      }
      if (mounted) _schedule();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _l?.removeListener(_reload);
    _l = Listenable.merge([widget.module.settings, AppScope.of(context).start])..addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _l?.removeListener(_reload);
    super.dispose();
  }

  Future<_Day> _load() async {
    final m = widget.module, s = m.settings, now = widget.clock();
    final today = await m.prayerDay(now), yesterday = addDays(today, -1);
    final states = {for (final b in await m.repo.range(m.id, yesterday, today)) '${b.date}/${b.item}': b.state};
    final qadaSet = m.qadaItems(s);
    final qada = [for (final i in m.items(s)) if (qadaSet.contains(i)) i];
    return _Day(today, yesterday, await m.timesFor(today), states, await m.repo.owedCounts(m.id, qada), qada,
        await m.repo.isMenstrual(today));
  }

  Future<void> _reload() async {
    final d = await _load();
    if (mounted) setState(() => _d = d);
  }

  Future<void> _write(Future<Object?> f) async {
    await f;
    await _reload();
    widget.onWrite?.call();
  }

  /// Tap fill: write, then say what was made up and offer Undo (design critique; the long-press still undoes too).
  Future<void> _fill(String item) async {
    final m = widget.module, l = AppLocalizations.of(context), messenger = ScaffoldMessenger.of(context);
    final filled = m.repo.fillLatestOwed(m.id, item);
    await _write(filled);
    if (!await filled || !mounted) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        persist: false, // an action would otherwise keep it up forever (material_ui)
        content: Text(l.qadaFilled(prayerName(l, item), _d?.owed[item] ?? 0)),
        action: SnackBarAction(label: l.undo, onPressed: () => _write(m.repo.undoLastFill(m.id, item))),
      ));
  }

  String _hm(DateTime t) => MaterialLocalizations.of(context).formatTimeOfDay(TimeOfDay.fromDateTime(t),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context));

  Color _sky(AppColors ac, String i) => switch (i) {
        'fajr' => ac.skyFajr,
        'dhuhr' => ac.skyDhuhr,
        'asr' => ac.skyAsr,
        'maghrib' => ac.skyMaghrib,
        _ => ac.skyNight,
      };

  List<Widget> _divided(List<Widget> rows) => [
        for (var i = 0; i < rows.length; i++) ...[if (i > 0) const Divider(), rows[i]],
      ];

  @override
  Widget build(BuildContext context) {
    final d = _d;
    if (d == null) return const SizedBox.shrink();
    final m = widget.module, s = m.settings, now = widget.clock();
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final ac = AppColors.of(context);
    final tt = Theme.of(context).textTheme;
    final items = m.items(s);
    final muted = TextStyle(color: cs.onSurfaceVariant);

    String? cur; // latest fard whose time has come (Isha until Fajr via the prayer day)
    for (final i in fardPrayers) {
      final t = d.times?.of(i);
      if (t != null && !t.isAfter(now)) cur = i;
    }
    Widget ada(String item, {bool current = false}) {
      final t = d.times?.of(item);
      return ItemRow(
        key: ValueKey('ada-$item'),
        name: prayerName(l, item),
        time: t == null ? l.noTime : _hm(t),
        checked: d.states['${d.today}/$item'] == BoxState.ada,
        onChanged: (v) => _write(m.setAda(item, d.today, v)),
        doneStrip: _sky(ac, item),
        current: current,
      );
    }

    final unticked = s.lastChecked(m.id) != null && !m.isClosed(d.yesterday)
        ? [
            for (final i in d.qada)
              if (d.states['${d.yesterday}/$i'] == null || d.states['${d.yesterday}/$i'] == BoxState.open) i
          ]
        : const <String>[];
    final pair = [for (final i in const ['witr', 'qiyam']) if (items.contains(i)) i];
    final total = d.owed.values.fold(0, (a, b) => a + b);

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(
            child: Text(headerDate(l, parseYmd(d.today)),
                key: const ValueKey('header-date'),
                style: tt.bodyLarge,
                maxLines: 1,
                overflow: TextOverflow.ellipsis),
          ),
          Text(_hm(now), key: const ValueKey('clock'), style: tt.titleLarge!.copyWith(fontFeatures: kTabular)),
        ]),
      ),
      const SizedBox(height: 8),
      if (unticked.isNotEmpty) ...[
        Text(l.sectionYesterday, style: tt.titleSmall!.merge(muted)),
        const SizedBox(height: 8),
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: _divided([
              for (final i in unticked)
                ItemRow(
                  key: ValueKey('yesterday-$i'),
                  name: prayerName(l, i),
                  time: '',
                  checked: false,
                  onChanged: (_) => _write(m.setAda(i, d.yesterday, true)),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 16),
      ],
      Text(l.sectionAda, style: tt.titleSmall!.merge(muted)),
      const SizedBox(height: 8),
      Card(
        clipBehavior: Clip.antiAlias,
        child: Column(children: _divided([for (final i in fardPrayers) ada(i, current: i == cur)])),
      ),
      const SizedBox(height: 8),
      if (pair.isNotEmpty) ...[
        Row(children: [
          Expanded(child: Card(clipBehavior: Clip.antiAlias, child: ada(pair[0]))),
          const SizedBox(width: 8),
          // One enabled item keeps half the width so the layout does not jump.
          Expanded(child: pair.length > 1 ? Card(clipBehavior: Clip.antiAlias, child: ada(pair[1])) : const SizedBox()),
        ]),
        const SizedBox(height: 12),
      ],
      if (d.qada.isNotEmpty) ...[
        Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
          Expanded(child: Text(l.sectionQada, style: tt.titleSmall!.merge(muted))),
          Text(l.qadaLeft(total),
              key: const ValueKey('qada-total'), style: tt.bodyMedium!.merge(muted).copyWith(fontFeatures: kTabular)),
        ]),
        const SizedBox(height: 8),
        LayoutBuilder(
          builder: (c, box) => Wrap(spacing: 8, runSpacing: 8, children: [
            for (final i in d.qada)
              SizedBox(
                width: (box.maxWidth - 16) / 3,
                height: 52,
                // Tap fills, long-press undoes (D9). No tooltip: it would capture the long-press.
                child: Semantics(
                  button: true,
                  hint: l.qadaHint,
                  child: Material(
                    color: cs.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(kRadius),
                    child: InkWell(
                      key: ValueKey('qada-$i'),
                      borderRadius: BorderRadius.circular(kRadius),
                      onTap: () => _fill(i),
                      onLongPress: () => _write(m.repo.undoLastFill(m.id, i)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(prayerName(l, i),
                                style: tt.bodySmall!.merge(muted), maxLines: 1, overflow: TextOverflow.ellipsis),
                            Text('${d.owed[i]}',
                                key: ValueKey('qada-count-$i'),
                                style: tt.titleLarge!.copyWith(
                                    fontFeatures: kTabular, color: d.owed[i] == 0 ? cs.onSurfaceVariant : null)),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(l.qadaHint, style: tt.bodySmall!.merge(muted)),
        ),
        const SizedBox(height: 8),
      ],
      if (s.female)
        Card(
          child: SwitchListTile(
            key: const ValueKey('menstrual-today'),
            visualDensity: VisualDensity.compact,
            title: Text(l.menstruationToday),
            value: d.menstrual,
            onChanged: (v) => _write(m.setMenstrual(d.today, v)),
          ),
        ),
    ]);
  }
}
