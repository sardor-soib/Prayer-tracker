import { BoxState } from './box';
import { addDays } from './dates';

export type DayColor = 'grey' | 'blue' | 'green' | 'yellow' | 'red' | 'empty';

/** Colour of one day from its obligatory boxes. menstrual = female and the day is flagged. */
export function dayColor(obligatory: BoxState[], menstrual: boolean, closed: boolean): DayColor {
  if (menstrual) return 'grey';
  if (!closed) return 'empty';
  const s = obligatory.filter((x) => x !== 'menstrual' && x !== 'open');
  if (!s.length) return 'empty'; // a closed day before history started is not "all on time"
  if (s.every((x) => x === 'ada')) return 'blue';
  if (!s.includes('owed')) return 'green';
  if (s.every((x) => x === 'owed')) return 'red';
  return 'yellow';
}

type States = Map<string, BoxState>; // '<date>/<item>'

/**
 * Share (0-100) of (day, item) pairs whose state passes `hit`, over from..to on days where `days` holds.
 * Menstrual boxes are skipped; no box counts as a miss. null with no data.
 */
export function share(
  states: States,
  items: string[],
  from: string,
  to: string,
  days: (d: string) => boolean,
  hit: (s: BoxState | undefined) => boolean = (s) => s === 'ada',
): number | null {
  let n = 0;
  let ok = 0;
  for (let d = from; d <= to; d = addDays(d, 1)) {
    if (!days(d)) continue;
    for (const it of items) {
      const st = states.get(`${d}/${it}`);
      if (st === 'menstrual') continue;
      n++;
      if (hit(st)) ok++;
    }
  }
  return n === 0 ? null : Math.round((100 * ok) / n);
}

/** share per 7-day bucket from `from` (the last bucket may be shorter). */
export function weekly(
  states: States,
  items: string[],
  from: string,
  to: string,
  days: (d: string) => boolean,
  hit?: (s: BoxState | undefined) => boolean,
): (number | null)[] {
  const out: (number | null)[] = [];
  for (let w = from; w <= to; w = addDays(w, 7)) {
    const end = addDays(w, 6) < to ? addDays(w, 6) : to;
    out.push(share(states, items, w, end, days, hit));
  }
  return out;
}

export type Line = { key: 'ada' | 'qada' | 'qiyam'; series: (number | null)[] };

/**
 * Trend lines for the History graph, each a weekly share of tracked prayers:
 * ada = prayed on time, qada = missed then made up, qiyam = nights Qiyam was prayed.
 * obligatory: fard (+ Witr) items in view; qiyam: whether Qiyam is in view.
 */
export function trendLines(
  states: States,
  obligatory: string[],
  qiyam: boolean,
  from: string,
  to: string,
  days: (d: string) => boolean,
): Line[] {
  const lines: Line[] = [];
  if (obligatory.length) {
    lines.push({ key: 'ada', series: weekly(states, obligatory, from, to, days) });
    lines.push({ key: 'qada', series: weekly(states, obligatory, from, to, days, (s) => s === 'qada') });
  }
  if (qiyam) lines.push({ key: 'qiyam', series: weekly(states, ['qiyam'], from, to, days) });
  return lines;
}

/** Least-squares line y = a + b*i over the non-null points; null with fewer than two. */
export function linearTrend(series: (number | null)[]): { a: number; b: number } | null {
  const pts = series.flatMap((y, i) => (y == null ? [] : [[i, y] as const]));
  if (pts.length < 2) return null;
  const n = pts.length;
  const mx = pts.reduce((s, [x]) => s + x, 0) / n;
  const my = pts.reduce((s, [, y]) => s + y, 0) / n;
  const sxx = pts.reduce((s, [x]) => s + (x - mx) ** 2, 0);
  const b = sxx === 0 ? 0 : pts.reduce((s, [x, y]) => s + (x - mx) * (y - my), 0) / sxx;
  return { a: my - b * mx, b };
}
