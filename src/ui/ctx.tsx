import { createContext, useContext, useEffect, useState, useSyncExternalStore } from 'react';
import { useColorScheme } from 'react-native';
import type { Env } from '../app/env';
import { palettes } from './theme';

export const EnvContext = createContext<Env>(null as unknown as Env);

/** The env, re-rendering on every bump (writes, settings changes, finished start chains). */
export function useEnv() {
  const env = useContext(EnvContext);
  useSyncExternalStore(env.subscribe, () => env.version);
  return env;
}

export const useColors = () => palettes[useColorScheme() === 'dark' ? 'dark' : 'light'];

/** Loads async data, reloading whenever env.version or deps change. */
export function useLoad<T>(load: () => Promise<T>, deps: unknown[] = []): T | null {
  const env = useEnv();
  const [v, setV] = useState<T | null>(null);
  useEffect(() => {
    let live = true;
    load().then(
      (x) => live && setV(x),
      (e) => console.warn('load failed', e?.name),
    );
    return () => {
      live = false;
    };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [env.version, ...deps]);
  return v;
}
