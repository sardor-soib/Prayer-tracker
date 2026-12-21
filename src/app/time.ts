import { getCalendars } from 'expo-localization';

const pad = (n: number) => String(n).padStart(2, '0');

/** Clock time in the phone's 12/24-hour preference. */
export function hm(d: Date) {
  const h24 = getCalendars()[0]?.uses24hourClock ?? true;
  if (h24) return `${pad(d.getHours())}:${pad(d.getMinutes())}`;
  const h = d.getHours() % 12 || 12;
  return `${h}:${pad(d.getMinutes())} ${d.getHours() < 12 ? 'AM' : 'PM'}`;
}
