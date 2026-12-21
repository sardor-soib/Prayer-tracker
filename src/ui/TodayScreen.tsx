import React, { useEffect, useState } from 'react';
import { Pressable, ScrollView, View } from 'react-native';
import { hm } from '../app/time';
import { BoxState } from '../core/box';
import { addDays } from '../core/dates';
import { headerDate, prayerName } from '../core/i18n';
import { FARD, timeOf } from '../prayer/rules';
import { useColors, useEnv, useLoad } from './ctx';
import { Card, divided, Icon, SwitchRow, toast, Txt } from './kit';
import { Colors, RADIUS } from './theme';

const sky = (c: Colors, i: string) =>
  ({ fajr: c.skyFajr, dhuhr: c.skyDhuhr, asr: c.skyAsr, maghrib: c.skyMaghrib })[i] ?? c.skyNight;

/** One trackable row: 4px strip, name, time, 48dp tick with a 28px box. */
function ItemRow(p: { name: string; time: string; checked: boolean; current?: boolean; strip?: string; onChange: (v: boolean) => void }) {
  const c = useColors();
  return (
    <View style={{ height: 52, flexDirection: 'row', alignItems: 'center', backgroundColor: p.current ? c.secondaryContainer : undefined }}>
      <View style={{ width: 4, alignSelf: 'stretch', backgroundColor: p.current ? c.primary : p.checked ? (p.strip ?? c.skyIdle) : c.skyIdle }} />
      <Txt lines={1} style={{ flex: 1, marginLeft: 16, fontFamily: p.current ? 'Rubik-Medium' : 'Rubik-Regular' }}>
        {p.name}
      </Txt>
      <Txt v="bodyMedium" color={p.current ? c.onSecondaryContainer : c.onSurfaceVariant}>
        {p.time}
      </Txt>
      <Pressable
        accessibilityRole="checkbox"
        accessibilityState={{ checked: p.checked }}
        accessibilityLabel={p.name}
        onPress={() => p.onChange(!p.checked)}
        style={{ width: 48, height: 48, alignItems: 'center', justifyContent: 'center', marginRight: 4 }}
      >
        <View
          style={{
            width: 28,
            height: 28,
            borderRadius: 2,
            borderWidth: 2,
            borderColor: p.checked || p.current ? c.primary : c.skyIdle,
            backgroundColor: p.checked ? c.primary : undefined,
            alignItems: 'center',
            justifyContent: 'center',
          }}
        >
          {p.checked ? <Icon name="check" size={16} color={c.onPrimary} /> : null}
        </View>
      </Pressable>
    </View>
  );
}

/** A clock that re-renders each minute. */
function useMinute(clock: () => Date) {
  const [now, setNow] = useState(clock());
  useEffect(() => {
    let id: ReturnType<typeof setTimeout>;
    const tick = () => {
      setNow(clock());
      id = setTimeout(tick, 60000 - (clock().getSeconds() * 1000));
    };
    id = setTimeout(tick, 60000 - clock().getSeconds() * 1000);
    return () => clearTimeout(id);
  }, [clock]);
  return now;
}

export function TodayScreen() {
  const env = useEnv();
  const c = useColors();
  const { prayer: m, settings: s, t } = env;
  const now = useMinute(env.clock);
  const d = useLoad(async () => {
    const today = await m.prayerDay(env.clock());
    const yesterday = addDays(today, -1);
    const states = new Map<string, BoxState>(
      (await m.repo.range(m.id, yesterday, today)).map((b) => [`${b.date}/${b.item}`, b.state]),
    );
    const qada = m.qadaList();
    return {
      today,
      yesterday,
      times: await m.timesFor(today),
      states,
      qada,
      owed: await m.repo.owedCounts(m.id, qada),
      menstrual: await m.repo.isMenstrual(today),
    };
  }, [now.getTime()]); // each minute: the prayer day may have changed
  // Ticks show at once; the saved state replaces them when the reload arrives.
  const [ticks, setTicks] = useState<Record<string, boolean>>({});
  useEffect(() => setTicks({}), [d]);
  if (!d) return null;
  const tick = (item: string, date: string, v: boolean) => {
    setTicks((x) => ({ ...x, [`${date}/${item}`]: v }));
    void env.wrote(m.setAda(item, date, v));
  };

  const items = m.items(s);
  let cur: string | undefined; // latest fard whose time has come (Isha until Fajr via the prayer day)
  for (const i of FARD) {
    const at = d.times && timeOf(d.times, i);
    if (at && at <= now) cur = i;
  }
  const ada = (item: string, current = false) => {
    const at = d.times && timeOf(d.times, item);
    return (
      <ItemRow
        key={item}
        name={prayerName(t, item)}
        time={at ? hm(at) : t('noTime')}
        checked={ticks[`${d.today}/${item}`] ?? d.states.get(`${d.today}/${item}`) === 'ada'}
        onChange={(v) => tick(item, d.today, v)}
        strip={sky(c, item)}
        current={current}
      />
    );
  };
  const unticked =
    s.lastChecked(m.id) && !m.isClosed(d.yesterday)
      ? d.qada.filter((i) => [undefined, 'open'].includes(d.states.get(`${d.yesterday}/${i}`)))
      : [];
  const pair = ['witr', 'qiyam'].filter((i) => items.includes(i));
  const total = Object.values(d.owed).reduce((a, b) => a + b, 0);

  const fill = async (item: string) => {
    if (!(await env.wrote(m.repo.fillLatestOwed(m.id, item, d.today)))) return;
    const left = (await m.repo.owedCounts(m.id, [item]))[item];
    toast(t('qadaFilled', { name: prayerName(t, item), count: left }), {
      label: t('undo'),
      run: () => env.wrote(m.repo.undoLastFill(m.id, item)),
    });
  };

  return (
    <ScrollView contentContainerStyle={{ padding: 16, gap: 8 }}>
      <View style={{ flexDirection: 'row', alignItems: 'baseline', paddingHorizontal: 4, minHeight: 56, paddingTop: 12 }}>
        <Txt lines={1} style={{ flex: 1 }}>{headerDate(t, d.today)}</Txt>
        <Txt v="title">{hm(now)}</Txt>
      </View>
      {unticked.length ? (
        <>
          <Txt v="titleSmall" muted>{t('sectionYesterday')}</Txt>
          <Card>
            {divided(
              unticked.map((i) => (
                <ItemRow key={i} name={prayerName(t, i)} time="" checked={!!ticks[`${d.yesterday}/${i}`]} onChange={() => tick(i, d.yesterday, true)} />
              )),
            )}
          </Card>
          <View style={{ height: 8 }} />
        </>
      ) : null}
      <Card>{divided(FARD.map((i) => ada(i, i === cur)))}</Card>
      {pair.length ? (
        <View style={{ flexDirection: 'row', gap: 8 }}>
          {/* One enabled item keeps half the width so the layout does not jump. */}
          <Card style={{ flex: 1 }}>{ada(pair[0])}</Card>
          <View style={{ flex: 1 }}>{pair[1] ? <Card>{ada(pair[1])}</Card> : null}</View>
        </View>
      ) : null}
      {d.qada.length ? (
        <>
          <View style={{ flexDirection: 'row', marginTop: 8 }}>
            <Txt v="titleSmall" muted style={{ flex: 1 }}>{t('sectionQada')}</Txt>
            <Txt v="bodyMedium" muted>{t('qadaLeft', { n: total })}</Txt>
          </View>
          {/* Rows of three equal buttons (two rows for the five fard and Witr). */}
          {[0, 3].filter((k) => k < d.qada.length).map((k) => (
            <View key={k} style={{ flexDirection: 'row', gap: 8 }}>
              {[0, 1, 2].map((j) => {
                const i = d.qada[k + j];
                return i ? (
                  <Pressable
                    key={i}
                    accessibilityRole="button"
                    accessibilityHint={t('qadaHint')}
                    onPress={() => fill(i)}
                    onLongPress={() => env.wrote(m.repo.undoLastFill(m.id, i))}
                    style={({ pressed }) => ({
                      flex: 1,
                      height: 52,
                      paddingHorizontal: 12,
                      justifyContent: 'center',
                      borderRadius: RADIUS,
                      backgroundColor: c.card,
                      opacity: pressed ? 0.7 : 1,
                    })}
                  >
                    <Txt v="small" muted lines={1}>{prayerName(t, i)}</Txt>
                    <Txt v="title" muted={d.owed[i] === 0}>{d.owed[i]}</Txt>
                  </Pressable>
                ) : (
                  <View key={j} style={{ flex: 1 }} />
                );
              })}
            </View>
          ))}
          <Txt v="small" muted style={{ paddingHorizontal: 4 }}>{t('qadaHint')}</Txt>
        </>
      ) : null}
      {s.female ? (
        <Card>
          <SwitchRow title={t('menstruationToday')} value={d.menstrual} onChange={(v) => env.wrote(m.setMenstrual(d.today, v))} />
        </Card>
      ) : null}
    </ScrollView>
  );
}
