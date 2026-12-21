import { BoxRepo } from '../core/boxRepo';
import { ymd } from '../core/dates';
import { TrackerModule } from '../core/module';
import { Settings } from '../core/settings';
import { ALL_PRAYERS, DayTimes, FARD, prayerDayOf } from './rules';
import { generateHistory } from './startingQada';

export type TimesLookup = (date: string) => Promise<DayTimes | null>;

export class PrayerModule implements TrackerModule {
  readonly id = 'prayer';
  readonly allItems = new Set(ALL_PRAYERS);
  constructor(
    readonly repo: BoxRepo,
    readonly settings: Settings,
    readonly timesFor: TimesLookup,
  ) {}

  items = (s: Settings) => ALL_PRAYERS.filter((p) => (p !== 'witr' || s.witr) && (p !== 'qiyam' || s.qiyam));
  qadaItems = (s: Settings) => new Set([...FARD, ...(s.witr ? ['witr'] : [])]);
  /** qadaItems in display order. */
  qadaList = () => this.items(this.settings).filter((i) => this.qadaItems(this.settings).has(i));

  prayerDay = async (now: Date) => prayerDayOf(now, await this.timesFor(ymd(now)));

  async closeDay(date: string, repo: BoxRepo, s: Settings) {
    const menstrual = await repo.isMenstrual(date);
    for (const item of this.qadaItems(s)) {
      const st = await repo.get(this.id, item, date);
      if (st == null || st === 'open' || (menstrual && st === 'owed')) {
        await repo.set(this.id, item, date, menstrual ? 'menstrual' : 'owed');
      }
    }
  }

  isClosed = (date: string) => (this.settings.lastChecked(this.id) ?? '') >= date;

  /** Tick or untick a prayer prayed on time. Unticking a closed obligatory day makes it owed. */
  setAda = (item: string, date: string, on: boolean) =>
    this.repo.set(
      this.id,
      item,
      date,
      on ? 'ada' : this.isClosed(date) && this.qadaItems(this.settings).has(item) ? 'owed' : 'open',
    );

  /** Mark or unmark a menstrual day: missing/open/owed obligatory boxes become menstrual; ada/qada are kept. */
  async setMenstrual(date: string, on: boolean) {
    const witr = this.settings.witr || (await this.repo.get(this.id, 'witr', date)) != null;
    await this.repo.setMenstrual(
      date,
      on,
      this.id,
      [...FARD, ...(witr ? ['witr'] : [])],
      this.isClosed(date) ? 'owed' : 'open',
    );
  }

  /** Writes starting qada as generated history ending at firstDay-1. Redo-safe. */
  async applyStartingQada(owed: Record<string, number>, prayingStart: Date | null, now = new Date()) {
    let first = this.settings.firstDay;
    if (!first) await this.settings.setFirstDay((first = await this.prayerDay(now)));
    const items = this.qadaItems(this.settings);
    const kept = Object.fromEntries(Object.entries(owed).filter(([k]) => items.has(k)));
    await this.repo.replaceGenerated(
      this.id,
      generateHistory(kept, first, prayingStart),
      [...items],
      await this.prayerDay(now),
    );
  }
}
