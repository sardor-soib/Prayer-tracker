import { DateTimePickerAndroid } from '@react-native-community/datetimepicker';
import React, { useState } from 'react';
import { ActivityIndicator, ScrollView, View } from 'react-native';
import { parseYmd, ymd } from '../core/dates';
import { fullDate, prayerName } from '../core/i18n';
import { owedByAge, owedByDays, owedByYears, parseCount, TooManyDays } from '../prayer/startingQada';
import { useColors, useEnv } from './ctx';
import { Btn, Card, Confirm, Field, Icon, ListRow, Segmented, Txt } from './kit';

type Mode = 'age' | 'years' | 'days' | 'custom';

/** Starting qada by age, years, days or per prayer. Nothing is written before Confirm. */
export function StartingQadaForm({ redo, onDone }: { redo?: boolean; onDone: () => void }) {
  const env = useEnv();
  const c = useColors();
  const { t, prayer: m } = env;
  const [mode, setMode] = useState<Mode>();
  const [text, setText] = useState<Record<string, string>>({});
  const [birth, setBirth] = useState<Date>();
  const [start, setStart] = useState<Date>();
  const [busy, setBusy] = useState(false);
  const [tooMany, setTooMany] = useState(false);
  const [asking, setAsking] = useState(false);
  const items = m.qadaList();

  const n = (k: string) => parseCount(text[k] ?? '');
  const owed = ((): Record<string, number> | null => {
    switch (mode) {
      case 'years': {
        const y = n('years');
        return y == null ? null : owedByYears(y, items);
      }
      case 'days': {
        const d = n('days');
        return d == null ? null : owedByDays(d, items);
      }
      case 'age': {
        const b = n('bulugh');
        if (b == null || b < 1 || b > 99 || !birth || !start) return null;
        return owedByAge(birth, b, start, items);
      }
      case 'custom': {
        const out = items.map((i) => [i, n(i)] as const);
        return out.some(([, v]) => v == null) ? null : (Object.fromEntries(out) as Record<string, number>);
      }
      default:
        return null;
    }
  })();

  const field = (k: string, label: string) => (
    <Field
      key={k}
      label={label}
      keyboardType="number-pad"
      value={text[k] ?? ''}
      onChangeText={(v) => {
        setText({ ...text, [k]: v });
        setTooMany(false);
      }}
    />
  );

  const pick = async (isBirth: boolean) => {
    const now = env.clock();
    // A praying start after firstDay is refused; firstDay itself is allowed.
    const last = isBirth ? now : parseYmd(env.settings.firstDay ?? (await m.prayerDay(now)));
    const init = (isBirth ? birth : start) ?? last;
    DateTimePickerAndroid.open({
      value: init > last ? last : init,
      mode: 'date',
      minimumDate: new Date(1900, 0, 1),
      maximumDate: last,
      onChange: (e, d) => {
        if (e.type !== 'set' || !d) return;
        (isBirth ? setBirth : setStart)(d);
        setTooMany(false);
      },
    });
  };
  const date = (label: string, v: Date | undefined, isBirth: boolean) => (
    <Card style={{ marginBottom: 12 }}>
      <ListRow title={label} subtitle={v ? fullDate(t, ymd(v)) : undefined} right={<Icon name="calendar-today" />} onPress={() => pick(isBirth)} />
    </Card>
  );

  const apply = async () => {
    setBusy(true);
    try {
      await env.wrote(m.applyStartingQada(owed!, mode === 'age' ? start! : null, env.clock()));
      if (redo) await env.run();
      onDone();
    } catch (e) {
      if (e instanceof TooManyDays) setTooMany(true); // nothing written
    } finally {
      setBusy(false);
    }
  };

  return (
    <View style={{ flex: redo ? undefined : 1 }}>
      <ScrollView style={{ flex: redo ? undefined : 1 }} contentContainerStyle={{ padding: redo ? 0 : 16, gap: 8 }} keyboardShouldPersistTaps="handled">
        {redo ? <Txt v="titleMedium">{t('startingQada')}</Txt> : null}
        <Txt v="bodyMedium" muted>{t('startingHint')}</Txt>
        <View style={{ height: 8 }} />
        <Segmented
          options={[
            ['age', t('startingByAge')],
            ['years', t('startingYears')],
            ['days', t('startingDays')],
            ['custom', t('startingCustom')],
          ]}
          value={mode}
          onChange={(v) => {
            setMode(v);
            setTooMany(false);
          }}
        />
        <View style={{ height: 8 }} />
        {mode === 'years' && field('years', t('startingYears'))}
        {mode === 'days' && field('days', t('startingDays'))}
        {mode === 'age' && (
          <>
            {date(t('startingBirth'), birth, true)}
            {field('bulugh', t('startingBulugh'))}
            {date(t('startingPrayingStart'), start, false)}
          </>
        )}
        {mode === 'custom' && items.map((i) => field(i, prayerName(t, i)))}
        {owed && items.map((i) => <Txt key={i} v="bodyMedium">{t('startingPreview', { prayer: prayerName(t, i), n: owed[i] })}</Txt>)}
        {tooMany ? <Txt v="bodyMedium" color={c.error}>{t('startingTooMany')}</Txt> : null}
      </ScrollView>
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', justifyContent: redo ? 'flex-end' : 'space-between', alignItems: 'center', gap: 8, padding: 16 }}>
        {!redo ? <Btn kind="text" label={t('startingSkip')} onPress={busy ? undefined : onDone} /> : null}
        <View style={{ flexDirection: 'row', alignItems: 'center', gap: 16 }}>
          {busy ? <ActivityIndicator color={c.primary} /> : null}
          <Btn label={t('startingConfirm')} onPress={owed && !busy ? () => (redo ? setAsking(true) : apply()) : undefined} />
        </View>
      </View>
      <Confirm
        open={asking}
        title={t('startingRedoTitle')}
        body={t('startingRedoBody')}
        ok={t('startingConfirm')}
        cancel={t('cancel')}
        onAnswer={(yes) => {
          setAsking(false);
          if (yes) void apply();
        }}
      />
    </View>
  );
}
