import { BoxRepo } from './boxRepo';
import { Settings } from './settings';

/** A tracker feature (prayer now; fasting, reading later). */
export interface TrackerModule {
  id: string;
  /** Items shown, in order, given current settings. */
  items(s: Settings): string[];
  /** Every item id this module can store (CSV import validation). */
  allItems: Set<string>;
  /** Items whose missed boxes become owed. */
  qadaItems(s: Settings): Set<string>;
  /** The module's current day at now. */
  prayerDay(now: Date): Promise<string>;
  /** Finalize a past day; must be idempotent. */
  closeDay(date: string, repo: BoxRepo, s: Settings): Promise<void>;
  setMenstrual(date: string, on: boolean): Promise<void>;
}
