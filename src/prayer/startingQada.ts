import { Box } from '../core/box';
import { addDays, dayDiff, parseYmd, ymd } from '../core/dates';

/** Upper bound on days written by one generation: untrusted input must not build an unbounded list. */
export const MAX_STARTING_DAYS = 36500;

/** Text -> count. null for empty, non-digits, negative, or more than 9 digits. */
export const parseCount = (text: string) => (/^\d{1,9}$/.test(text.trim()) ? Number(text.trim()) : null);

export const owedByDays = (days: number, items: string[]) => Object.fromEntries(items.map((i) => [i, days]));
export const owedByYears = (years: number, items: string[]) => owedByDays(years * 365, items);

/** Days from (birth + bulugh years) to prayingStart, 0 if not positive. */
export function owedByAge(birth: Date, bulugh: number, prayingStart: Date, items: string[]) {
  const adult = new Date(birth.getFullYear() + bulugh, birth.getMonth(), birth.getDate(), 12);
  return owedByDays(Math.max(0, dayDiff(adult, prayingStart)), items);
}

export class TooManyDays extends Error {}

/**
 * Generated boxes ending the day before firstDay (or before prayingStart, followed by an ada region up to
 * firstDay-1). Per item the newest n days are owed, the rest of the span is qada.
 */
export function generateHistory(owed: Record<string, number>, firstDay: string, prayingStart: Date | null): Box[] {
  const start = prayingStart ? ymd(prayingStart) : null;
  if (start && start > firstDay) throw new Error('prayingStart after firstDay');
  const span = Math.max(0, ...Object.values(owed));
  const adaDays = start ? dayDiff(parseYmd(start), parseYmd(firstDay)) : 0;
  if (span + adaDays > MAX_STARTING_DAYS) throw new TooManyDays();
  const end = addDays(start ?? firstDay, -1);
  const out: Box[] = [];
  const dates = Array.from({ length: span }, (_, i) => addDays(end, -i));
  for (const [item, n] of Object.entries(owed)) {
    dates.forEach((date, i) =>
      out.push({ module: 'prayer', item, date, state: i < n ? 'owed' : 'qada', generated: true }),
    );
  }
  for (let d = start; d && d < firstDay; d = addDays(d, 1)) {
    for (const item of Object.keys(owed)) out.push({ module: 'prayer', item, date: d, state: 'ada', generated: true });
  }
  return out;
}
