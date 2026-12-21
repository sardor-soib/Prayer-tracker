/** Dates are `yyyy-MM-dd` strings in local time everywhere in storage. */
const pad = (n: number, w = 2) => String(n).padStart(w, '0');

export const ymd = (d: Date) => `${pad(d.getFullYear(), 4)}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`;

/** Noon avoids DST edges when stepping whole days. */
export function parseYmd(s: string): Date {
  const [y, m, d] = s.split('-').map(Number);
  return new Date(y, m - 1, d, 12);
}

export function addDays(date: string, n: number): string {
  const d = parseYmd(date);
  return ymd(new Date(d.getFullYear(), d.getMonth(), d.getDate() + n, 12));
}

/** ISO weekday: Monday 1 .. Sunday 7. */
export const isoWeekday = (d: Date) => ((d.getDay() + 6) % 7) + 1;

/** Whole calendar days from a to b (UTC dates, so DST cannot shift it). */
export const dayDiff = (a: Date, b: Date) =>
  Math.round(
    (Date.UTC(b.getFullYear(), b.getMonth(), b.getDate()) - Date.UTC(a.getFullYear(), a.getMonth(), a.getDate())) /
      86400000,
  );
