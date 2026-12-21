import { addDays, ymd } from '../core/dates';

export const ALL_PRAYERS = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha', 'witr', 'qiyam'];
export const FARD = ['fajr', 'dhuhr', 'asr', 'maghrib', 'isha'];
/** Aladhan's custom method: Fajr and Isha angles come from Settings. */
export const CUSTOM_METHOD = 99;

export interface DayTimes {
  date: string;
  fajr: Date;
  sunrise: Date;
  dhuhr: Date;
  asr: Date;
  maghrib: Date;
  isha: Date;
  lastThird: Date;
}

/** Start time shown for an item; Witr has none of its own. Qiyam = one hour before the next Fajr. */
export function timeOf(t: DayTimes, item: string): Date | null {
  switch (item) {
    case 'fajr':
    case 'dhuhr':
    case 'asr':
    case 'maghrib':
    case 'isha':
      return t[item];
    case 'qiyam': {
      const f = t.fajr;
      return new Date(f.getFullYear(), f.getMonth(), f.getDate() + 1, f.getHours() - 1, f.getMinutes());
    }
    default:
      return null;
  }
}

/** The prayer day runs Fajr to Fajr: before today's Fajr it is still yesterday. Without times, midnight. */
export function prayerDayOf(now: Date, today: DayTimes | null): string {
  const cal = ymd(now);
  return today && now < today.fajr ? addDays(cal, -1) : cal;
}
