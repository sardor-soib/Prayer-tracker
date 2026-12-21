import React from 'react';
import { ScrollView, View } from 'react-native';
import { useColors, useEnv } from './ctx';
import { Btn, Icon, IconName, Txt } from './kit';
import { LanguageMenu } from './LanguageMenu';

/** Short "how it works" page: shown once before setup, and again from Settings. */
export function IntroScreen({ onDone }: { onDone: () => void }) {
  const { t } = useEnv();
  const c = useColors();
  const point = (icon: IconName, text: string) => (
    <View key={icon} style={{ flexDirection: 'row', gap: 16, marginBottom: 16 }}>
      <Icon name={icon} color={c.primary} />
      <Txt style={{ flex: 1 }}>{text}</Txt>
    </View>
  );
  return (
    <View style={{ flex: 1 }}>
      <View style={{ flexDirection: 'row', alignItems: 'center', paddingLeft: 16, height: 64 }}>
        <Txt v="title" style={{ flex: 1 }}>{t('introTitle')}</Txt>
        <LanguageMenu />
      </View>
      <ScrollView contentContainerStyle={{ padding: 16 }}>
        <Txt v="titleMedium" style={{ marginBottom: 24 }}>{t('introLead')}</Txt>
        {point('check-circle-outline', t('introAda'))}
        {point('history-toggle-off', t('introQada'))}
        {point('grid-view', t('introHistory'))}
        {point('widgets', t('introWidgets'))}
        {point('lock-outline', t('introPrivacy'))}
      </ScrollView>
      <View style={{ padding: 16 }}>
        <Btn label={t('introStart')} onPress={onDone} />
      </View>
    </View>
  );
}
