import en from '../l10n/en.json';
import ru from '../l10n/ru.json';
import uz from '../l10n/uz.json';
import { isoWeekday, parseYmd } from './dates';

export type Key = keyof typeof en;
const TABLES: Record<string, Record<string, string>> = { en, uz, ru };
export const LANGS = ['en', 'uz', 'ru'] as const;

/** The setting if set, else the first supported phone language, else English. */
export function resolveLang(setting: string | undefined, phone: (string | null | undefined)[]) {
  if (setting && setting in TABLES) return setting;
  return phone.find((l) => l && l in TABLES) ?? 'en';
}

export type T = ((key: Key, params?: Record<string, string | number>) => string) & { lang: string };

/** Translator for lang: `{name}` placeholders are replaced from params. Missing keys fall back to English. */
export function translator(lang: string): T {
  const table = TABLES[lang] ?? en;
  const t = (key: Key, params: Record<string, string | number> = {}) =>
    (table[key] ?? en[key]).replace(/\{(\w+)\}/g, (m: string, k: string) => (k in params ? String(params[k]) : m));
  return Object.assign(t, { lang });
}

export const prayerName = (t: T, item: string) => (item in en ? t(item as Key) : item);
const weekday = (t: T, d: Date) => t(`weekday${isoWeekday(d)}` as Key);
const month = (t: T, m: number) => t(`month${m}` as Key);
export const monthShort = (t: T, m: number) => t(`monthShort${m}` as Key);
export const headerDate = (t: T, date: string) => {
  const d = parseYmd(date);
  return t('headerDate', { weekday: weekday(t, d), day: d.getDate(), month: month(t, d.getMonth() + 1) });
};
export const fullDate = (t: T, date: string) => {
  const d = parseYmd(date);
  return t('fullDate', {
    weekday: weekday(t, d),
    day: d.getDate(),
    month: month(t, d.getMonth() + 1),
    year: d.getFullYear(),
  });
};
export const monthYear = (t: T, date: string) => {
  const d = parseYmd(date);
  return t('monthYear', { month: monthShort(t, d.getMonth() + 1), year: d.getFullYear() });
};
