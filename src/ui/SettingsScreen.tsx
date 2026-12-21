import Constants from 'expo-constants';
import React, { ReactNode, useEffect, useState } from 'react';
import { Linking, Modal, ScrollView, View } from 'react-native';
import { notificationsEnabled } from '../app/notifier';
import { useColors, useEnv } from './ctx';
import { CsvRows } from './CsvButtons';
import { IntroScreen } from './IntroScreen';
import { Btn, Card, ListRow, Sheet, SwitchRow, toast, Txt } from './kit';
import { LanguageMenu } from './LanguageMenu';
import {
  ExtraPrayersSwitches,
  GenderChoice,
  LocationEditor,
  locationText,
  methodName,
  MethodSchoolFields,
  saveTypedLocation,
} from './prayerSettings';
import { StartingQadaForm } from './StartingQadaForm';

/** Settings tab: prayer settings, language, CSV, how it works, about. */
export function SettingsScreen() {
  const env = useEnv();
  const c = useColors();
  const { t, settings: s } = env;
  const [sheet, setSheet] = useState<'location' | 'method' | 'redo' | 'about' | null>(null);
  const [intro, setIntro] = useState(false);
  const [city, setCity] = useState('');
  const [country, setCountry] = useState('');
  const [notifOff, setNotifOff] = useState(false);
  const [before, setBefore] = useState('');

  useEffect(() => {
    notificationsEnabled().then((on) => setNotifOff(!on), () => {});
  }, [env.version]);

  const snapshot = () => JSON.stringify([s.lat, s.lng, s.city, s.country, s.method, s.school, s.fajrAngle, s.ishaAngle]);
  const open = (k: 'location' | 'method') => {
    setBefore(snapshot());
    setCity(s.city ?? '');
    setCountry(s.country ?? '');
    setSheet(k);
  };
  /** After a location/method sheet: refetch times if anything changed, and say if that failed. */
  const closed = async () => {
    setSheet(null);
    if (snapshot() === before) return;
    await env.run();
    if (!env.timesOk && s.method != null && (s.lat != null || s.city)) toast(t('timesFailed'));
  };
  const section = (children: ReactNode) => <Card style={{ marginHorizontal: 16, marginBottom: 16 }}>{children}</Card>;

  return (
    <ScrollView contentContainerStyle={{ paddingBottom: 16 }}>
      <View style={{ height: 56, justifyContent: 'center', paddingHorizontal: 16 }}>
        <Txt v="title">{t('tabSettings')}</Txt>
      </View>
      {section(
        <>
          <ListRow icon="place" title={t('location')} subtitle={locationText(t, s)} onPress={() => open('location')} />
          <ListRow icon="schedule" title={t('method')} subtitle={s.method == null ? t('notSet') : methodName(t, s.method)} onPress={() => open('method')} />
          <ExtraPrayersSwitches />
          <ListRow title={t('gender')} subtitle={<View style={{ marginTop: 8 }}><GenderChoice /></View>} />
          <SwitchRow icon="notifications" title={t('reminderChannel')} value={s.reminders} onChange={async (v) => { await s.setReminders(v); void env.run(); }} />
          {s.reminders && notifOff ? (
            <View style={{ flexDirection: 'row', alignItems: 'center', paddingLeft: 16, paddingRight: 8, paddingBottom: 8 }}>
              <Txt v="bodyMedium" muted style={{ flex: 1 }}>{t('notificationsOff')}</Txt>
              <Btn kind="text" label={t('openSettings')} onPress={() => Linking.openSettings()} />
            </View>
          ) : null}
          <ListRow icon="restart-alt" title={t('startingRedo')} onPress={() => setSheet('redo')} />
        </>,
      )}
      {section(
        <>
          <LanguageMenu row />
          <CsvRows />
          <ListRow icon="help-outline" title={t('howItWorks')} onPress={() => setIntro(true)} />
          <ListRow icon="info-outline" title={t('about')} onPress={() => setSheet('about')} />
        </>,
      )}
      <Sheet open={sheet === 'location'} onClose={closed}>
        <LocationEditor city={city} country={country} setCity={setCity} setCountry={setCountry} />
        <View style={{ alignItems: 'flex-end', marginTop: 16 }}>
          <Btn label={t('save')} onPress={async () => { await saveTypedLocation(env, city, country); await closed(); }} />
        </View>
      </Sheet>
      <Sheet open={sheet === 'method'} onClose={closed}>
        <MethodSchoolFields />
      </Sheet>
      <Sheet open={sheet === 'redo'} onClose={() => setSheet(null)}>
        <StartingQadaForm redo onDone={() => setSheet(null)} />
      </Sheet>
      <Sheet open={sheet === 'about'} onClose={() => setSheet(null)}>
        <Txt v="titleMedium">{t('appTitle')} {Constants.expoConfig?.version ?? ''}</Txt>
        <Txt v="bodyMedium" muted style={{ marginTop: 8 }}>{t('fontLicense')}</Txt>
      </Sheet>
      <Modal visible={intro} onRequestClose={() => setIntro(false)} animationType="slide">
        <View style={{ flex: 1, backgroundColor: c.surface }}>
          <IntroScreen onDone={() => setIntro(false)} />
        </View>
      </Modal>
    </ScrollView>
  );
}
