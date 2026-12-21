import React, { ReactNode, useEffect, useState } from 'react';
import { BackHandler, Pressable, ScrollView, View } from 'react-native';
import { useColors, useEnv } from './ctx';
import { IntroScreen } from './IntroScreen';
import { Btn, Icon, Txt } from './kit';
import { LanguageMenu } from './LanguageMenu';
import { ExtraPrayersSwitches, GenderChoice, genderChosen, LocationEditor, MethodSchoolFields, saveTypedLocation } from './prayerSettings';
import { StartingQadaForm } from './StartingQadaForm';

/** First-run setup. Each step saves as it goes, so a kill mid-setup keeps earlier answers. */
export function SetupFlow() {
  const env = useEnv();
  const c = useColors();
  const { t, settings: s } = env;
  const [i, setI] = useState(0);
  const [city, setCity] = useState(s.city ?? '');
  const [country, setCountry] = useState(s.country ?? '');

  useEffect(() => {
    const sub = BackHandler.addEventListener('hardwareBackPress', () => {
      if (i === 0) return false;
      setI(i - 1);
      return true;
    });
    return () => sub.remove();
  }, [i]);

  if (!s.introSeen) return <IntroScreen onDone={() => s.setIntroSeen(true)} />;

  const finish = async () => {
    await s.setSetupDone(true); // App swaps to the tabs
    void env.run();
  };
  const body = (children: ReactNode, next?: () => void) => (
    <View style={{ flex: 1 }}>
      <ScrollView contentContainerStyle={{ padding: 16 }} keyboardShouldPersistTaps="handled">{children}</ScrollView>
      <View style={{ padding: 16, alignItems: 'flex-end' }}>
        <Btn label={t('setupNext')} onPress={next} />
      </View>
    </View>
  );
  const steps: [string, () => ReactNode][] = [
    [
      t('location'),
      () =>
        body(<LocationEditor city={city} country={country} setCity={setCity} setCountry={setCountry} autoLocate />, async () => {
          await saveTypedLocation(env, city, country);
          setI(1);
        }),
    ],
    [t('method'), () => body(<MethodSchoolFields />, () => setI(2))],
    [t('gender'), () => body(<GenderChoice />, genderChosen(s) ? () => setI(3) : undefined)],
    [t('extraPrayers'), () => body(<ExtraPrayersSwitches />, () => setI(4))],
    [t('startingQada'), () => <StartingStep onDone={finish} />],
  ];
  return (
    <View style={{ flex: 1 }}>
      <View style={{ flexDirection: 'row', alignItems: 'center', height: 64, paddingLeft: i ? 4 : 16 }}>
        {i ? (
          <Pressable accessibilityLabel="back" onPress={() => setI(i - 1)} style={{ padding: 12 }}>
            <Icon name="arrow-back" color={c.onSurface} />
          </Pressable>
        ) : null}
        <Txt v="title" style={{ flex: 1 }}>{steps[i][0]}</Txt>
        <LanguageMenu />
      </View>
      <View style={{ height: 4, backgroundColor: c.secondaryContainer }}>
        <View style={{ height: 4, width: `${((i + 1) / steps.length) * 100}%`, backgroundColor: c.primary }} />
      </View>
      {steps[i][1]()}
    </View>
  );
}

/** Fetches times first, so the prayer day (and firstDay) is right before Fajr. */
function StartingStep({ onDone }: { onDone: () => void }) {
  const env = useEnv();
  const [ready, setReady] = useState(false);
  useEffect(() => {
    env.times.refresh(env.clock(), true).finally(() => setReady(true));
  }, [env]);
  return ready ? <StartingQadaForm onDone={onDone} /> : null;
}
