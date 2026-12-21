import { act, fireEvent, render, screen } from '@testing-library/react-native';
import React from 'react';
import { Env } from '../src/app/env';
import { Settings } from '../src/core/settings';
import { EnvContext } from '../src/ui/ctx';
import { HistoryScreen } from '../src/ui/HistoryScreen';
import { SettingsScreen } from '../src/ui/SettingsScreen';
import { SetupFlow } from '../src/ui/SetupFlow';
import { TodayScreen } from '../src/ui/TodayScreen';
import { memDb } from './memDb';

jest.mock('../src/app/sqlite', () => ({}));
jest.mock('../src/app/notifier', () => ({
  notifier: () => ({ cancelAll: async () => {}, pending: async () => 0, requestPermission: async () => true, schedule: async () => {} }),
  notificationsEnabled: async () => true,
}));
jest.mock('react-native-safe-area-context', () => ({ useSafeAreaInsets: () => ({ top: 0, bottom: 0, left: 0, right: 0 }) }));

const NOW = new Date(2026, 11, 21, 13, 0);

async function env(setup = true) {
  const db = await memDb();
  const s = await Settings.load(db);
  await s.setLocale('en');
  if (setup) await s.setSetupDone(true);
  const e = new Env(db, s, () => NOW);
  await e.times.refresh(NOW).catch(() => {}); // no method: no network
  return e;
}

const mount = async (e: Env, ui: React.ReactElement) => {
  await render(<EnvContext.Provider value={e}>{ui}</EnvContext.Provider>);
  await act(async () => {}); // let the first load settle
};

test('Today ticks a prayer and shows qada counts', async () => {
  const e = await env();
  await e.run();
  await e.repo.set('prayer', 'asr', '2026-12-01', 'owed');
  e.bump();
  await mount(e, <TodayScreen />);
  expect(screen.getByText('Monday, 21 December')).toBeTruthy();
  expect(screen.getByText('1 left')).toBeTruthy();
  await fireEvent.press(screen.getByLabelText('Fajr'));
  expect(await e.repo.get('prayer', 'fajr', '2026-12-21')).toBe('ada');
});

test('History renders the grid and the three trend lines', async () => {
  const e = await env();
  await e.run();
  await mount(e, <HistoryScreen />);
  expect(screen.getByText('Weekly trend')).toBeTruthy();
  expect(screen.getByText(/^On time (–|\d+%)$/)).toBeTruthy();
  expect(screen.getByText(/^Made up (–|\d+%)$/)).toBeTruthy();
  expect(screen.getByText(/^Qiyam (–|\d+%)$/)).toBeTruthy();
});

test('Settings and setup render', async () => {
  await mount(await env(), <SettingsScreen />);
  expect(screen.getByText('Redo starting qada')).toBeTruthy();
  await mount(await env(false), <SetupFlow />);
  expect(screen.getByText('Welcome')).toBeTruthy();
});

test('a times change made while a refresh is in flight still forces the rerun', async () => {
  const e = await env();
  const forced: boolean[] = [];
  jest.spyOn(e.times, 'refresh').mockImplementation(async (_d, force) => {
    forced.push(!!force);
    await Promise.resolve(); // the chain is now in flight
    if (forced.length === 1) {
      e.timesChanged(); // second settings change lands mid-fetch
      void e.run();
    }
    return true;
  });
  e.timesChanged();
  await e.run();
  expect(forced).toEqual([true, true]);
});
