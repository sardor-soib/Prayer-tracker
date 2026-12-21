import React from 'react';
import { View } from 'react-native';
import { BoxState } from '../core/box';
import { fullDate, prayerName } from '../core/i18n';
import { useColors, useEnv, useLoad } from './ctx';
import { DayCell, Mark } from './dayCell';
import { Card, Divider, Segmented, Sheet, SwitchRow, Txt } from './kit';

/** Edit one closed day: each obligatory item's state and (women) the menstruation flag. Writes at once. */
export function EditDaySheet({ date, onClose }: { date: string | null; onClose: () => void }) {
  const env = useEnv();
  const c = useColors();
  const { t, settings: s, prayer: m } = env;
  const d = useLoad(
    async () =>
      date && {
        states: new Map((await m.repo.range(m.id, date, date)).map((b) => [b.item, b.state])),
        menstrual: await m.repo.isMenstrual(date),
      },
    [date],
  );
  const choices: [BoxState, string][] = [
    ['ada', t('stateOnTime')],
    ['qada', t('stateMadeUp')],
    ['owed', t('stateOwed')],
    ...(s.female ? [['menstrual', t('stateMenstrual')] as [BoxState, string]] : []),
  ];
  const cell = (st?: BoxState): [string, Mark] | null =>
    st === 'ada' ? [c.dayOntime, 'fill'] : st === 'qada' ? [c.dayMadeup, 'dot'] : st === 'owed' ? [c.dayNone, 'ring'] : st === 'menstrual' && s.female ? [c.dayMenstrual, 'fill'] : null;
  return (
    <Sheet open={!!date} onClose={onClose}>
      {date && d ? (
        <View style={{ gap: 16 }}>
          <Txt v="titleMedium">{fullDate(t, date)}</Txt>
          <Card style={{ padding: 16, gap: 12 }}>
            {m.qadaList().map((i, k) => {
              const st = d.states.get(i);
              const shape = cell(st);
              return (
                <View key={i} style={{ gap: 8 }}>
                  {k ? <Divider /> : null}
                  <View style={{ flexDirection: 'row', alignItems: 'center', gap: 12 }}>
                    <Txt style={{ flex: 1 }}>{prayerName(t, i)}</Txt>
                    {shape ? <DayCell color={shape[0]} mark={shape[1]} c={c} size={16} /> : null}
                  </View>
                  <Segmented options={choices} value={st} onChange={(v) => env.wrote(m.repo.setManual(m.id, i, date, v))} />
                </View>
              );
            })}
          </Card>
          {s.female ? (
            <Card>
              <SwitchRow
                title={t('menstruationDay')}
                subtitle={t('menstruationDayHint')}
                value={d.menstrual}
                onChange={(v) => env.wrote(m.setMenstrual(date, v))}
              />
            </Card>
          ) : null}
        </View>
      ) : null}
    </Sheet>
  );
}
