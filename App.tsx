import { useFonts } from 'expo-font';
import * as Notifications from 'expo-notifications';
import * as SplashScreen from 'expo-splash-screen';
import { StatusBar } from 'expo-status-bar';
import React, { useEffect, useState } from 'react';
import { AppState, Pressable, useColorScheme, View } from 'react-native';
import { SafeAreaProvider, SafeAreaView, useSafeAreaInsets } from 'react-native-safe-area-context';
import { Env, openEnv } from './src/app/env';
import { EnvContext, useColors, useEnv } from './src/ui/ctx';
import { HistoryScreen } from './src/ui/HistoryScreen';
import { Icon, IconName, ToastHost, Txt } from './src/ui/kit';
import { SettingsScreen } from './src/ui/SettingsScreen';
import { SetupFlow } from './src/ui/SetupFlow';
import { TodayScreen } from './src/ui/TodayScreen';

// The splash stays up until the database and fonts are ready, so the first open never shows a blank screen.
void SplashScreen.preventAutoHideAsync().catch(() => {});

Notifications.setNotificationHandler({
  handleNotification: async () => ({ shouldShowBanner: true, shouldShowList: true, shouldPlaySound: true, shouldSetBadge: false }),
});

function Shell() {
  const env = useEnv();
  const c = useColors();
  const insets = useSafeAreaInsets();
  const [tab, setTab] = useState(0);
  if (!env.settings.setupDone) return (
    <View style={{ flex: 1, paddingBottom: insets.bottom }}>
      <SetupFlow />
    </View>
  );
  const tabs: [string, IconName][] = [
    [env.t('tabToday'), 'check-circle-outline'],
    [env.t('tabHistory'), 'grid-view'],
    [env.t('tabSettings'), 'settings'],
  ];
  return (
    <View style={{ flex: 1 }}>
      <View style={{ flex: 1 }}>{[<TodayScreen />, <HistoryScreen />, <SettingsScreen />][tab]}</View>
      {/* The app draws behind the phone's navigation buttons (edge to edge), so the bar sits above them. */}
      <View accessibilityRole="tablist" style={{ flexDirection: 'row', height: 80 + insets.bottom, paddingBottom: insets.bottom, backgroundColor: c.card }}>
        {tabs.map(([label, icon], i) => (
          <Pressable
            key={label}
            accessibilityRole="tab"
            accessibilityState={{ selected: i === tab }}
            onPress={() => setTab(i)}
            style={{ flex: 1, alignItems: 'center', justifyContent: 'center', gap: 4 }}
          >
            <View style={{ paddingHorizontal: 20, paddingVertical: 4, borderRadius: 4, backgroundColor: i === tab ? c.secondaryContainer : undefined }}>
              <Icon name={icon} color={i === tab ? c.onSecondaryContainer : c.onSurfaceVariant} />
            </View>
            <Txt v="small" color={i === tab ? c.onSurface : c.onSurfaceVariant}>{label}</Txt>
          </Pressable>
        ))}
      </View>
    </View>
  );
}

export default function App() {
  const [env, setEnv] = useState<Env | null>(null);
  const [fonts] = useFonts({
    'Rubik-Regular': require('./assets/fonts/Rubik-Regular.ttf'),
    'Rubik-Medium': require('./assets/fonts/Rubik-Medium.ttf'),
    'Rubik-SemiBold': require('./assets/fonts/Rubik-SemiBold.ttf'),
  });
  const dark = useColorScheme() === 'dark';

  useEffect(() => {
    const open = () =>
      openEnv()
        .then((e) => {
          setEnv(e);
          return e.run();
        })
        .catch((e) => console.warn('open failed', (e as Error)?.name)); // retried on the next resume
    void open();
    // Each return to the app: refresh times, close finished days, reschedule, resync widgets.
    const sub = AppState.addEventListener('change', (st) => st === 'active' && void open());
    return () => sub.remove();
  }, []);

  const ready = !!env && fonts;
  useEffect(() => {
    if (ready) void SplashScreen.hideAsync().catch(() => {});
  }, [ready]);
  if (!ready) return null;
  return (
    <EnvContext.Provider value={env}>
      <SafeAreaProvider>
        <Root dark={dark} />
      </SafeAreaProvider>
    </EnvContext.Provider>
  );
}

function Root({ dark }: { dark: boolean }) {
  const c = useColors();
  return (
    <SafeAreaView style={{ flex: 1, backgroundColor: c.surface }} edges={['top', 'left', 'right']}>
      <StatusBar style={dark ? 'light' : 'dark'} />
      <Shell />
      <ToastHost />
    </SafeAreaView>
  );
}
