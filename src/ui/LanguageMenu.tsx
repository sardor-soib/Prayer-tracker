import React, { useState } from 'react';
import { Pressable } from 'react-native';
import { useEnv } from './ctx';
import { Icon, ListRow, Picker } from './kit';

const label = (t: ReturnType<typeof useEnv>['t'], v: string) =>
  ({ en: t('langEn'), uz: t('langUz'), ru: t('langRu') })[v] ?? t('languagePhone');

/** Phone language or one of the app's languages. `row` = the Settings row; else a globe icon. */
export function LanguageMenu({ row }: { row?: boolean }) {
  const env = useEnv();
  const { t, settings: s } = env;
  const [open, setOpen] = useState(false);
  return (
    <>
      {row ? (
        <ListRow icon="language" title={t('language')} subtitle={label(t, s.locale ?? '')} onPress={() => setOpen(true)} />
      ) : (
        <Pressable accessibilityLabel={t('language')} onPress={() => setOpen(true)} style={{ padding: 12 }}>
          <Icon name="language" />
        </Pressable>
      )}
      <Picker
        open={open}
        onClose={() => setOpen(false)}
        options={['', 'en', 'uz', 'ru'].map((v) => [v, label(t, v)])}
        value={s.locale ?? ''}
        onPick={async (v) => {
          await s.setLocale(v || undefined);
          void env.run(); // reminder text in the new language
        }}
      />
    </>
  );
}
