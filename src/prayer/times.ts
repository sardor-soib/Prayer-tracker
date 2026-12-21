import { Db } from '../core/db';
import { ymd } from '../core/dates';
import { Settings } from '../core/settings';
import { CUSTOM_METHOD, DayTimes } from './rules';

const COLS = ['fajr', 'sunrise', 'dhuhr', 'asr', 'maghrib', 'isha', 'lastthird'] as const;
const daysIn = (y: number, m0: number) => new Date(y, m0 + 1, 0).getDate();

/** Prayer times from Aladhan, cached per month in the `times` table. */
// shortcut: old months are never pruned; prune in refresh if the table ever matters.
export class TimesRepo {
  constructor(
    private db: Db,
    private s: Settings,
    private fetchFn: typeof fetch = fetch,
  ) {}

  /** Cache only, never network. null when the date is not cached. */
  forDate = async (date: string): Promise<DayTimes | null> => {
    const [r] = await this.db.all<Record<string, string>>('SELECT * FROM times WHERE date=?', [date]);
    if (!r) return null;
    const [fajr, sunrise, dhuhr, asr, maghrib, isha, lastThird] = COLS.map((c) => new Date(r[c]));
    return { date, fajr, sunrise, dhuhr, asr, maghrib, isha, lastThird };
  };

  /** Never throws. false on any error (cache untouched); true when the needed months are cached. */
  async refresh(now: Date, force = false): Promise<boolean> {
    try {
      const months = [new Date(now.getFullYear(), now.getMonth(), 1)];
      if (now.getDate() > daysIn(now.getFullYear(), now.getMonth()) - 7) {
        months.push(new Date(now.getFullYear(), now.getMonth() + 1, 1));
      }
      if (!this.url(months[0])) return false;
      const days: DayTimes[] = [];
      for (const m of months) {
        const n = daysIn(m.getFullYear(), m.getMonth());
        const prefix = ymd(m).slice(0, 7);
        if (!force) {
          const [{ c }] = await this.db.all<{ c: number }>('SELECT COUNT(*) c FROM times WHERE date LIKE ?', [
            `${prefix}-%`,
          ]);
          if (c === n) continue;
        }
        const ctl = new AbortController();
        const timer = setTimeout(() => ctl.abort(), 10000);
        const res = await this.fetchFn(this.url(m)!, { signal: ctl.signal }).finally(() => clearTimeout(timer));
        if (res.status !== 200) return false;
        const month = parseMonth(await res.text());
        if (new Set(month.map((d) => d.date)).size !== n || !month.every((d) => d.date.startsWith(prefix))) return false;
        days.push(...month);
      }
      if (!days.length) return true;
      await this.db.tx(async (t) => {
        // Only after every fetch succeeded; older months stay, since the prayer day before Fajr on the 1st is still in one.
        if (force) await t.run('DELETE FROM times WHERE date >= ?', [ymd(months[0])]);
        for (const d of days) {
          await t.run(`INSERT OR REPLACE INTO times(date,${COLS.join(',')}) VALUES(?,?,?,?,?,?,?,?)`, [
            d.date,
            ...[d.fajr, d.sunrise, d.dhuhr, d.asr, d.maghrib, d.isha, d.lastThird].map((x) => x.toISOString()),
          ]);
        }
      });
      return true;
    } catch {
      return false;
    }
  }

  private url(m: Date): string | null {
    const { method, lat, lng, school } = this.s;
    const city = this.s.city ?? '';
    const country = this.s.country ?? '';
    if (method == null) return null;
    const q = new URLSearchParams({ method: `${method}`, school: `${school}` });
    if (method === CUSTOM_METHOD) q.set('methodSettings', `${this.s.fajrAngle},null,${this.s.ishaAngle}`);
    const ym = `${m.getFullYear()}/${m.getMonth() + 1}`;
    if (lat != null && lng != null) {
      // Rounded to 2 decimals (~1 km) so the exact position never leaves the device.
      q.set('latitude', lat.toFixed(2));
      q.set('longitude', lng.toFixed(2));
      return `https://api.aladhan.com/v1/calendar/${ym}?${q}`;
    }
    if (!city || !country) return null;
    q.set('city', city);
    q.set('country', country);
    return `https://api.aladhan.com/v1/calendarByCity/${ym}?${q}`;
  }
}

/** Strict: throws if any day is malformed. Times past midnight after Maghrib belong to the next day. */
export function parseMonth(json: string): DayTimes[] {
  const j = JSON.parse(json);
  if (j.code !== 200) throw new Error(`Aladhan code ${j.code}`);
  return (j.data as any[]).map((e) => {
    const raw: string = e.date.gregorian.date;
    const dm = /^(\d{2})-(\d{2})-(\d{4})$/.exec(raw);
    if (!dm) throw new Error('bad date');
    const [y, mo, d] = [+dm[3], +dm[2], +dm[1]];
    const date = `${dm[3]}-${dm[2]}-${dm[1]}`;
    if (ymd(new Date(y, mo - 1, d)) !== date) throw new Error('bad date');
    const at = (key: string, after?: Date) => {
      const tm = /^([01]\d|2[0-3]):([0-5]\d)/.exec(e.timings[key]);
      if (!tm) throw new Error(`bad ${key}`);
      const t = new Date(y, mo - 1, d, +tm[1], +tm[2]);
      return after && t < after ? new Date(y, mo - 1, d + 1, +tm[1], +tm[2]) : t;
    };
    const maghrib = at('Maghrib');
    return {
      date,
      fajr: at('Fajr'),
      sunrise: at('Sunrise'),
      dhuhr: at('Dhuhr'),
      asr: at('Asr'),
      maghrib,
      isha: at('Isha', maghrib),
      lastThird: at('Lastthird', maghrib),
    };
  });
}
