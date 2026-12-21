import React, { useRef, useState } from 'react';
import { Pressable, ScrollView, View } from 'react-native';
import Svg, { Rect } from 'react-native-svg';
import { BoxState } from '../core/box';
import { addDays, isoWeekday, parseYmd } from '../core/dates';
import { dayColor, Line, share, trendLines } from '../core/history';
import { monthShort, monthYear, prayerName } from '../core/i18n';
import { useColors, useEnv, useLoad } from './ctx';
import { CellShape, DayCell, Mark } from './dayCell';
import { EditDaySheet } from './EditDaySheet';
import { Btn, Card, Icon, Segmented, Txt } from './kit';
import { TrendGraph } from './TrendGraph';

const DAYS = 371; // 53 weeks, Mon..Sun
const CELL = 16;
const PITCH = 20;

/** History tab: By days / By prayer grid, legend, weekly ada/qada/qiyam trend; tap a closed day to edit it. */
export function HistoryScreen() {
  const env = useEnv();
  const c = useColors();
  const { t, settings: s, prayer: m } = env;
  const [byPrayer, setByPrayer] = useState(false);
  const [item, setItem] = useState<string>();
  const [page, setPage] = useState(0);
  const [edit, setEdit] = useState<string | null>(null);
  const scroll = useRef<React.ComponentRef<typeof ScrollView>>(null);

  const d = useLoad(async () => {
    const today = await m.prayerDay(env.clock());
    const to = addDays(addDays(today, 7 - isoWeekday(parseYmd(today))), -DAYS * page);
    const from = addDays(to, -(DAYS - 1));
    const boxes = await m.repo.range(m.id, from, to);
    return {
      today,
      from,
      to,
      empty: boxes.length === 0,
      states: new Map<string, BoxState>(boxes.map((b) => [`${b.date}/${b.item}`, b.state])),
      withBoxes: new Set(boxes.map((b) => b.date)),
      menstrual: await m.repo.menstrualDates(from, to),
      closedThrough: s.lastChecked(m.id),
    };
  }, [page]);
  if (!d) return null;

  const items = m.items(s);
  const qada = m.qadaItems(s);
  const obligatory = items.filter((i) => qada.has(i));
  const sel = item && items.includes(item) ? item : items[0];
  const closed = (x: string) => !!d.closedThrough && x <= d.closedThrough;

  const cells: { date: string; color: string; mark: Mark; tappable: boolean; label: string }[] = [];
  for (let i = 0, x = d.from; i < DAYS; i++, x = addDays(x, 1)) {
    const flagged = s.female && d.menstrual.has(x);
    let v: [string, Mark, string];
    if (byPrayer) {
      const st = d.states.get(`${x}/${sel}`);
      v =
        st === 'ada' ? [c.dayOntime, 'fill', t('stateOnTime')]
        : st === 'qada' ? [c.dayMadeup, 'dot', t('stateMadeUp')]
        : st === 'owed' ? [c.dayNone, 'ring', t('stateOwed')]
        : st === 'menstrual' && s.female ? [c.dayMenstrual, 'fill', t('stateMenstrual')]
        : [c.dayEmpty, 'fill', t('stateNoRecord')];
    } else {
      const col = dayColor(
        obligatory.flatMap((o) => d.states.get(`${x}/${o}`) ?? []),
        flagged,
        closed(x),
      );
      v = {
        blue: [c.dayOntime, 'fill', t('legendAllOnTime')],
        green: [c.dayMadeup, 'dot', t('stateMadeUp')],
        yellow: [c.daySome, 'half', t('legendSomeOwed')],
        red: [c.dayNone, 'ring', t('legendAllOwed')],
        grey: [c.dayMenstrual, 'fill', t('stateMenstrual')],
        empty: [c.dayEmpty, 'fill', t('stateNoRecord')],
      }[col] as [string, Mark, string];
    }
    cells.push({
      date: x,
      color: v[0],
      mark: v[1],
      tappable: closed(x) && x < d.today && d.withBoxes.has(x),
      label: x === d.today ? t('stateToday') : v[2],
    });
  }
  const todayIdx = cells.findIndex((x) => x.date === d.today);
  const width = Math.ceil(DAYS / 7) * PITCH - (PITCH - CELL);
  const height = 7 * PITCH - (PITCH - CELL);

  const swatch = (color: string, label: string, mark: Mark = 'fill') => (
    <View key={label} style={{ flexDirection: 'row', alignItems: 'center', gap: 6 }}>
      <DayCell color={color} mark={mark} c={c} />
      <Txt v="small">{label}</Txt>
    </View>
  );
  const legend = byPrayer
    ? [swatch(c.dayOntime, t('stateOnTime')), swatch(c.dayMadeup, t('stateMadeUp'), 'dot'), swatch(c.dayNone, t('stateOwed'), 'ring')]
    : [
        swatch(c.dayOntime, t('legendAllOnTime')),
        swatch(c.dayMadeup, t('stateMadeUp'), 'dot'),
        swatch(c.daySome, t('legendSomeOwed'), 'half'),
        swatch(c.dayNone, t('legendAllOwed'), 'ring'),
      ];
  if (s.female) legend.push(swatch(c.dayMenstrual, t('stateMenstrual')));

  // Trend: weekly ada / qada / qiyam shares. By prayer: that prayer only (Qiyam has no qada).
  const end = d.to < d.today ? d.to : d.today;
  const counted = (x: string) => closed(x) && d.withBoxes.has(x) && !(s.female && d.menstrual.has(x));
  const trendItems = byPrayer ? (sel === 'qiyam' ? [] : [sel]) : obligatory;
  const qiyam = byPrayer ? sel === 'qiyam' : items.includes('qiyam');
  const lines = trendLines(d.states, trendItems, qiyam, d.from, end, counted);
  const pct = (l: Line) => {
    const items = l.key === 'qiyam' ? ['qiyam'] : trendItems;
    const v = share(d.states, items, d.from, end, counted, l.key === 'qada' ? (x) => x === 'qada' : undefined);
    return v == null ? '–' : `${v}%`;
  };
  const labels = Object.fromEntries(
    lines.map((l) => [l.key, `${{ ada: t('stateOnTime'), qada: t('stateMadeUp'), qiyam: t('qiyam') }[l.key]} ${pct(l)}`]),
  ) as Record<Line['key'], string>;

  return (
    <ScrollView contentContainerStyle={{ padding: 16, paddingTop: 0, gap: 16 }}>
      <View style={{ height: 56, justifyContent: 'center' }}>
        <Txt v="title">{t('tabHistory')}</Txt>
      </View>
      <Segmented
        options={[
          [false, t('viewByDays')],
          [true, t('viewByPrayer')],
        ]}
        value={byPrayer}
        onChange={setByPrayer}
      />
      {byPrayer ? (
        <ScrollView horizontal showsHorizontalScrollIndicator={false} contentContainerStyle={{ gap: 4 }}>
          {items.map((i) => (
            <Pressable
              key={i}
              onPress={() => setItem(i)}
              accessibilityRole="tab"
              accessibilityState={{ selected: i === sel }}
              style={{ height: 48, paddingHorizontal: 12, justifyContent: 'center', borderBottomWidth: 2, borderColor: i === sel ? c.primary : 'transparent' }}
            >
              <Txt v="titleSmall" color={i === sel ? c.primary : c.onSurfaceVariant}>{prayerName(t, i)}</Txt>
            </Pressable>
          ))}
        </ScrollView>
      ) : null}
      <Card>
        <View style={{ flexDirection: 'row', alignItems: 'center', paddingLeft: 16, paddingTop: 8, paddingRight: 4 }}>
          <Txt v="titleMedium" lines={1} style={{ flex: 1 }}>
            {t('historyRange', { start: monthYear(t, d.from), end: monthYear(t, d.to) })}
          </Txt>
          <Pressable accessibilityLabel={t('historyEarlier')} disabled={d.empty} onPress={() => setPage(page + 1)} style={{ padding: 12, opacity: d.empty ? 0.3 : 1 }}>
            <Icon name="chevron-left" />
          </Pressable>
          <Pressable accessibilityLabel={t('historyLater')} disabled={page === 0} onPress={() => setPage(page - 1)} style={{ padding: 12, opacity: page === 0 ? 0.3 : 1 }}>
            <Icon name="chevron-right" />
          </Pressable>
        </View>
        <ScrollView
          horizontal
          ref={scroll}
          onContentSizeChange={() => scroll.current?.scrollToEnd({ animated: false })}
          contentContainerStyle={{ paddingHorizontal: 16, paddingVertical: 12 }}
        >
          <View>
            <View style={{ width, height: 16 }}>
              {Array.from({ length: DAYS / 7 }, (_, w) => {
                const day = parseYmd(cells[w * 7].date);
                return w === 0 || day.getDate() <= 7 ? (
                  <Txt key={w} v="small" muted style={{ position: 'absolute', left: w * PITCH }}>
                    {monthShort(t, day.getMonth() + 1)}
                  </Txt>
                ) : null;
              })}
            </View>
            <Pressable
              style={{ marginTop: 4 }}
              onPress={(e) => {
                const { locationX: x, locationY: y } = e.nativeEvent;
                const row = Math.floor(y / PITCH);
                const i = Math.floor(x / PITCH) * 7 + row;
                if (row < 7 && i >= 0 && i < DAYS && cells[i].tappable) setEdit(cells[i].date);
              }}
              accessibilityLabel={t('graphTitle')}
            >
              <Svg width={width} height={height}>
                {cells.map((x, i) =>
                  i === todayIdx ? (
                    <Rect key={i} x={Math.floor(i / 7) * PITCH + 0.5} y={(i % 7) * PITCH + 0.5} width={CELL - 1} height={CELL - 1} rx={4} fill="none" stroke={c.outline} strokeDasharray="3,2" />
                  ) : (
                    <CellShape key={i} x={Math.floor(i / 7) * PITCH} y={(i % 7) * PITCH} s={CELL} color={x.color} mark={x.mark} c={c} id={`h${i}`} />
                  ),
                )}
              </Svg>
            </Pressable>
          </View>
        </ScrollView>
        <View style={{ flexDirection: 'row', flexWrap: 'wrap', gap: 16, paddingHorizontal: 16, paddingBottom: 16 }}>{legend}</View>
      </Card>
      <Card style={{ padding: 16 }}>
        <Txt v="titleMedium" style={{ marginBottom: 4 }}>{t('graphTitle')}</Txt>
        <Txt v="small" muted style={{ marginBottom: 12 }}>{t('graphTrendNote')}</Txt>
        <TrendGraph lines={lines} colors={{ ada: c.lineAda, qada: c.lineQada, qiyam: c.lineQiyam }} labels={labels} />
      </Card>
      <EditDaySheet date={edit} onClose={() => setEdit(null)} />
      {d.empty && page > 0 ? <Btn kind="text" label={t('historyLater')} onPress={() => setPage(0)} /> : null}
    </ScrollView>
  );
}
