import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../app_scope.dart';
import '../box.dart';
import '../csv_actions.dart';
import '../dates.dart';
import '../module_ui.dart';
import '../ui/day_cell.dart';
import '../ui/l10n_dates.dart';
import '../ui/theme.dart';
import 'day_color.dart';
import 'edit_day_sheet.dart';
import 'graph_painter.dart';
import 'grid_painter.dart';

const _days = 371; // 53 weeks, Mon..Sun (D5)

class _Data {
  const _Data(this.today, this.from, this.to, this.h, this.deltas, this.states, this.withBoxes);
  final String today, from, to;
  final HistoryData h;
  final Map<String, Map<String, int>> deltas;
  final Map<String, BoxState> states; // '<date>/<item>'
  final Set<String> withBoxes; // dates with at least one box
}

/// History tab: By days / By prayer grid, legend, qada progress graph; tap a closed day to edit it.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  bool _byPrayer = false;
  String? _item;
  int _page = 0; // 0 = window ending with this week
  _Data? _d;
  bool _error = false;
  Listenable? _l;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = AppScope.of(context);
    _l?.removeListener(_reload);
    _l = Listenable.merge([scope.settings, scope.start])..addListener(_reload);
    _reload();
  }

  @override
  void dispose() {
    _l?.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final scope = AppScope.of(context);
    // shortcut: first module only, add a module picker when a second module ships.
    final m = scope.modules.first;
    try {
      final today = await m.module.prayerDay(scope.start.clock());
      final to = addDays(addDays(today, 7 - parseYmd(today).weekday), -_days * _page);
      final from = addDays(to, -(_days - 1));
      final h = await m.historyData(from, to);
      final deltas = await scope.repo.owedDeltas(m.module.id);
      final states = <String, BoxState>{}, withBoxes = <String>{};
      for (final b in h.boxes) {
        states['${b.date}/${b.item}'] = b.state;
        withBoxes.add(b.date);
      }
      final d = _Data(today, from, to, h, deltas, states, withBoxes);
      if (mounted) setState(() => (_d = d, _error = false));
    } catch (_) {
      if (mounted) setState(() => _error = true); // no message: may hold dates/SQL (NFR-004)
    }
  }

  void _go(int page) {
    _page = page;
    _reload();
  }

  Future<void> _edit(ModuleUi m, String date) async {
    await showEditDaySheet(context, m, date);
    if (mounted) await AppScope.of(context).start.run(); // reloads via the listener and re-syncs widgets (PLAN-009)
  }

  @override
  Widget build(BuildContext context) {
    if (_error) {
      return Center(
        child: IconButton.filledTonal(
          icon: const Icon(Icons.refresh),
          tooltip: MaterialLocalizations.of(context).refreshIndicatorSemanticLabel,
          onPressed: _reload,
        ),
      );
    }
    final d = _d;
    if (d == null) return const SizedBox.shrink();
    final scope = AppScope.of(context), s = scope.settings, m = scope.modules.first, mod = m.module;
    final l = AppLocalizations.of(context);
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final ac = AppColors.of(context);
    final muted = TextStyle(color: cs.onSurfaceVariant);
    final items = mod.items(s);
    final qada = mod.qadaItems(s);
    final obligatory = [
      for (final i in items)
        if (qada.contains(i)) i,
    ];
    final item = items.contains(_item) ? _item! : items.first;
    final closedThrough = d.h.closedThrough;

    final dates = <String>[], colors = <Color>[], marks = <DayMark>[], labels = <String?>[], tappable = <bool>[];
    var today = -1;
    for (var i = 0, x = d.from; i < _days; i++, x = addDays(x, 1)) {
      final closed = closedThrough != null && x.compareTo(closedThrough) <= 0;
      final flagged = s.female && d.h.menstrual.contains(x);
      final Color color;
      final DayMark mark;
      final String text;
      if (_byPrayer) {
        (color, mark, text) = switch (d.states['$x/$item']) {
          BoxState.ada => (ac.dayOntime, DayMark.fill, l.stateOnTime),
          BoxState.qada => (ac.dayMadeup, DayMark.dot, l.stateMadeUp),
          BoxState.owed => (ac.dayNone, DayMark.ring, l.stateOwed),
          BoxState.menstrual when s.female => (ac.dayMenstrual, DayMark.fill, l.stateMenstrual),
          _ => (ac.dayEmpty, DayMark.fill, l.stateNoRecord),
        };
      } else {
        final day = dayColor([for (final o in obligatory) ?d.states['$x/$o']], menstrual: flagged, closed: closed);
        (color, mark, text) = switch (day) {
          DayColor.blue => (ac.dayOntime, DayMark.fill, l.legendAllOnTime),
          DayColor.green => (ac.dayMadeup, DayMark.dot, l.stateMadeUp),
          DayColor.yellow => (ac.daySome, DayMark.half, l.legendSomeOwed),
          DayColor.red => (ac.dayNone, DayMark.ring, l.legendAllOwed),
          DayColor.grey => (ac.dayMenstrual, DayMark.fill, l.stateMenstrual),
          DayColor.empty => (ac.dayEmpty, DayMark.fill, l.stateNoRecord),
        };
      }
      final cmp = x.compareTo(d.today);
      if (cmp == 0) today = i;
      final state = cmp == 0 ? l.stateToday : text;
      dates.add(x);
      colors.add(color);
      marks.add(mark);
      labels.add(
        cmp > 0
            ? null
            : _byPrayer
            ? l.cellLabelItem(fullDate(l, x), m.itemName(context, item), state)
            : l.cellLabel(fullDate(l, x), state),
      );
      tappable.add(closed && cmp < 0 && d.withBoxes.contains(x));
    }

    final gridSize = GridPainter.sizeFor(_days);
    final months = <Widget>[
      for (var w = 0; w < _days ~/ 7; w++)
        if (w == 0 || parseYmd(dates[w * 7]).day <= 7)
          Positioned(
            left: w * GridPainter.pitch,
            top: 0,
            child: Text(monthShort(l, parseYmd(dates[w * 7]).month), style: tt.bodySmall!.merge(muted)),
          ),
    ];

    Widget swatch(Color c, String t, [DayMark mark = DayMark.fill]) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        DayCell(c, mark),
        const SizedBox(width: 6),
        Text(t, style: tt.bodySmall),
      ],
    );
    final legend = _byPrayer
        ? [
            swatch(ac.dayOntime, l.stateOnTime),
            swatch(ac.dayMadeup, l.stateMadeUp, DayMark.dot),
            swatch(ac.dayNone, l.stateOwed, DayMark.ring),
          ]
        : [
            swatch(ac.dayOntime, l.legendAllOnTime),
            swatch(ac.dayMadeup, l.stateMadeUp, DayMark.dot),
            swatch(ac.daySome, l.legendSomeOwed, DayMark.half),
            swatch(ac.dayNone, l.legendAllOwed, DayMark.ring),
          ];
    if (s.female) legend.add(swatch(ac.dayMenstrual, l.stateMenstrual));

    final showGraph = !_byPrayer || qada.contains(item);
    Widget? graph;
    if (showGraph) {
      final deltas = _byPrayer ? (d.deltas[item] ?? const <String, int>{}) : sumDeltas(d.deltas, qada);
      final end = d.to.compareTo(d.today) < 0 ? d.to : d.today;
      final month = owedSeries(deltas, addDays('${d.today.substring(0, 8)}01', -1), d.today);
      final delta = month.last - month.first;
      final caption = l.graphMonthDelta(
        delta < 0
            ? '−${-delta}'
            : delta > 0
            ? '+$delta'
            : '0',
      );
      graph = Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Expanded(child: Text(l.graphTitle, style: tt.titleMedium)),
                  Text(caption, style: tt.bodyMedium!.merge(muted).copyWith(fontFeatures: kTabular)),
                ],
              ),
              const SizedBox(height: 12),
              Semantics(
                label: caption,
                child: SizedBox(
                  height: 96,
                  child: CustomPaint(
                    painter: GraphPainter(
                      series: owedSeries(deltas, d.from, end),
                      line: cs.primary,
                      base: cs.outlineVariant,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        SizedBox(
          height: 56,
          child: Row(
            children: [
              Expanded(child: Text(l.tabHistory, style: tt.titleLarge)),
              PopupMenuButton<bool>(
                key: const Key('history-menu'),
                icon: const Icon(Icons.more_vert),
                tooltip: l.historyMenu,
                onSelected: (import) async {
                  if (!import) return exportHistory(context);
                  await importHistory(context);
                  if (mounted) _reload();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    key: const Key('menu-export'),
                    value: false,
                    child: ListTile(leading: const Icon(Icons.download), title: Text(l.exportHistory)),
                  ),
                  PopupMenuItem(
                    key: const Key('menu-import'),
                    value: true,
                    child: ListTile(leading: const Icon(Icons.upload), title: Text(l.importHistory)),
                  ),
                ],
              ),
            ],
          ),
        ),
        SegmentedButton<bool>(
          expandedInsets: EdgeInsets.zero,
          segments: [
            ButtonSegment(value: false, label: Text(l.viewByDays)),
            ButtonSegment(value: true, label: Text(l.viewByPrayer)),
          ],
          selected: {_byPrayer},
          onSelectionChanged: (v) => setState(() => _byPrayer = v.first),
        ),
        if (_byPrayer) ...[
          const SizedBox(height: 8),
          DefaultTabController(
            key: ValueKey(items.join(',')),
            length: items.length,
            initialIndex: items.indexOf(item),
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              onTap: (i) => setState(() => _item = items[i]),
              tabs: [for (final i in items) Tab(height: 48, text: m.itemName(context, i))],
            ),
          ),
        ],
        const SizedBox(height: 16),
        Card(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 4, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        l.historyRange(monthYear(l, d.from), monthYear(l, d.to)),
                        style: tt.titleMedium,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_left),
                      tooltip: l.historyEarlier,
                      onPressed: d.h.boxes.isEmpty ? null : () => _go(_page + 1),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right),
                      tooltip: l.historyLater,
                      onPressed: _page == 0 ? null : () => _go(_page - 1),
                    ),
                  ],
                ),
              ),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                reverse: true,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: gridSize.width,
                      height: 16,
                      child: Stack(children: months),
                    ),
                    const SizedBox(height: 4),
                    RepaintBoundary(
                      child: GestureDetector(
                        excludeFromSemantics: true, // each cell is its own semantics node
                        onTapUp: (e) {
                          final i = GridPainter.indexAt(e.localPosition, _days);
                          if (i != null && tappable[i]) _edit(m, dates[i]);
                        },
                        child: CustomPaint(
                          size: gridSize,
                          painter: GridPainter(
                            colors: colors,
                            marks: marks,
                            ac: ac,
                            labels: labels,
                            tappable: tappable,
                            today: today,
                            outline: cs.outline,
                            onTap: (i) => _edit(m, dates[i]),
                            textDirection: Directionality.of(context),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: Wrap(spacing: 16, runSpacing: 8, children: legend),
              ),
            ],
          ),
        ),
        if (graph != null) ...[const SizedBox(height: 16), graph],
      ],
    );
  }
}
