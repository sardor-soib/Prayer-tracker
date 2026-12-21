import React, { useEffect, useRef, useState } from 'react';
import { ActivityIndicator, View } from 'react-native';
import type { Env } from '../app/env';
import { locate, nameOf, Place, searchPlaces } from '../app/locator';
import { Key, T } from '../core/i18n';
import { Settings } from '../core/settings';
import { CUSTOM_METHOD } from '../prayer/rules';
import { useColors, useEnv } from './ctx';
import { Btn, Field, Icon, ListRow, Picker, Segmented, SwitchRow, Txt } from './kit';

/** Every Aladhan method id, in id order. 6 does not exist; 99 Custom sends Settings angles. */
export const ALADHAN_METHODS = [0, 1, 2, 3, 4, 5, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18, 19, 20, 21, 22, 23, CUSTOM_METHOD];
export const methodName = (t: T, id: number) => t(`method${id}` as Key);

/** `female` has a default, so "chosen" means the key was written. */
export const genderChosen = (s: Settings) => s.has('female');

/** "City, Country", "41.31, 69.28" or Not set. */
export function locationText(t: T, s: Settings) {
  if (s.city && s.country) return `${s.city}, ${s.country}`;
  if (s.lat != null && s.lng != null) return `${s.lat.toFixed(2)}, ${s.lng.toFixed(2)}`;
  return t('notSet');
}

/** Saves typed city/country when both are non-empty and changed; drops lat/lng. True if saved. */
export async function saveTypedLocation(env: Env, city: string, country: string) {
  const s = env.settings;
  const c = city.trim();
  const k = country.trim();
  if (!c || !k || (c === s.city && k === s.country)) return false;
  await s.setLocation({ city: c, country: k });
  env.timesChanged();
  return true;
}

/** GPS button, City/Country with suggestions, the current value and the privacy note. */
export function LocationEditor({
  city,
  country,
  setCity,
  setCountry,
  autoLocate,
}: {
  city: string;
  country: string;
  setCity: (v: string) => void;
  setCountry: (v: string) => void;
  autoLocate?: boolean;
}) {
  const env = useEnv();
  const c = useColors();
  const { t, settings: s } = env;
  const [busy, setBusy] = useState(false);
  const [failed, setFailed] = useState(false);
  const [places, setPlaces] = useState<Place[]>([]);
  const searched = useRef(city.trim());
  const typed = useRef(city);
  typed.current = city;

  const use = async (p: Place) => {
    await s.setLocation(p);
    env.timesChanged();
    searched.current = p.city;
    setCity(p.city);
    setCountry(p.country);
    setPlaces([]);
  };

  const detect = async () => {
    setBusy(true);
    const before = typed.current;
    const fix = await locate();
    if (fix && typed.current === before) {
      const named = await nameOf(fix.lat, fix.lng);
      if (typed.current === before) {
        if (named) await use(named);
        else {
          await s.setLocation(fix);
          env.timesChanged();
          searched.current = '';
          setCity('');
          setCountry('');
        }
      }
    }
    setBusy(false);
    setFailed(!fix);
  };

  useEffect(() => {
    if (autoLocate && s.lat == null && !s.city) void detect();
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  useEffect(() => {
    const q = city.trim();
    if (q === searched.current) return;
    searched.current = q;
    const id = setTimeout(async () => {
      const found = await searchPlaces(q, t.lang);
      if (typed.current.trim() === q) setPlaces(found);
    }, 400);
    return () => clearTimeout(id);
  }, [city, t.lang]);

  return (
    <View style={{ gap: 12 }}>
      <Txt v="titleMedium">{locationText(t, s)}</Txt>
      <Btn
        kind="outlined"
        label={t('locationUseGps')}
        onPress={busy ? undefined : detect}
        icon={busy ? <ActivityIndicator size="small" color={c.primary} /> : <Icon name="my-location" size={18} color={c.primary} />}
      />
      {failed ? <Txt v="bodyMedium" color={c.error}>{t('locationFailed')}</Txt> : null}
      <View style={{ height: 4 }} />
      <Field label={t('locationCity')} value={city} onChangeText={setCity} maxLength={64} autoCapitalize="words" />
      {places.map((p, i) => (
        <ListRow key={i} icon="place" title={p.city} subtitle={p.country} onPress={() => use(p)} />
      ))}
      <Field label={t('locationCountry')} value={country} onChangeText={setCountry} maxLength={64} autoCapitalize="words" />
      <Txt v="small" muted>{t('locationPrivacy')}</Txt>
    </View>
  );
}

/** Calculation method (no pre-selection) and Asr school. Changes mark times for a forced refresh. */
export function MethodSchoolFields() {
  const env = useEnv();
  const { t, settings: s } = env;
  const [open, setOpen] = useState(false);
  const angle = (label: string, v: number, save: (v: number) => Promise<void>) => (
    <View style={{ flex: 1 }}>
      <Field
        label={`${label}, °`}
        defaultValue={String(v)}
        keyboardType="decimal-pad"
        onChangeText={async (x) => {
          const n = Number(x.replace(',', '.'));
          if (!Number.isFinite(n) || n < 10 || n > 25) return; // others are typos
          await save(n);
          env.timesChanged();
        }}
      />
    </View>
  );
  return (
    <View style={{ gap: 16 }}>
      <ListRow
        icon="schedule"
        title={t('method')}
        subtitle={s.method == null ? t('notSet') : methodName(t, s.method)}
        onPress={() => setOpen(true)}
        right={<Icon name="expand-more" />}
      />
      <Picker
        open={open}
        onClose={() => setOpen(false)}
        title={t('method')}
        options={ALADHAN_METHODS.map((id) => [id, methodName(t, id)])}
        value={s.method}
        onPick={async (v) => {
          await s.setMethod(v);
          env.timesChanged();
        }}
      />
      <Txt v="titleSmall">{t('school')}</Txt>
      <Segmented
        options={[
          [1, t('schoolHanafi')],
          [0, t('schoolStandard')],
        ]}
        value={s.school}
        onChange={async (v) => {
          await s.setSchool(v);
          env.timesChanged();
        }}
      />
      {s.method === CUSTOM_METHOD ? (
        <View style={{ flexDirection: 'row', gap: 16 }}>
          {angle(t('fajrAngle'), s.fajrAngle, s.setFajrAngle)}
          {angle(t('ishaAngle'), s.ishaAngle, s.setIshaAngle)}
        </View>
      ) : null}
    </View>
  );
}

/** Man / Woman, nothing selected until chosen. */
export function GenderChoice() {
  const { t, settings: s } = useEnv();
  return (
    <View style={{ gap: 12 }}>
      <Segmented
        options={[
          [false, t('genderMale')],
          [true, t('genderFemale')],
        ]}
        value={genderChosen(s) ? s.female : undefined}
        onChange={s.setFemale}
      />
      <Txt v="bodyMedium" muted>{t('genderHint')}</Txt>
    </View>
  );
}

/** Witr and Qiyam switches. */
export function ExtraPrayersSwitches() {
  const env = useEnv();
  const { t, settings: s } = env;
  return (
    <View>
      <SwitchRow title={t('witr')} subtitle={t('witrNote')} value={s.witr} onChange={(v) => env.wrote(s.setWitr(v))} />
      <SwitchRow title={t('qiyam')} subtitle={t('qiyamNote')} value={s.qiyam} onChange={(v) => env.wrote(s.setQiyam(v))} />
    </View>
  );
}
