import { Db } from './db';

type Value = string | number | boolean;

/** User settings in the kv table, loaded once; setters write through and notify listeners. */
export class Settings {
  private listeners = new Set<() => void>();
  private constructor(
    private db: Db,
    private v: Map<string, Value>,
  ) {}

  static async load(db: Db) {
    const rows = await db.all<{ k: string; v: string }>('SELECT k, v FROM kv');
    return new Settings(db, new Map(rows.map((r) => [r.k, JSON.parse(r.v) as Value])));
  }

  subscribe = (f: () => void) => {
    this.listeners.add(f);
    return () => void this.listeners.delete(f);
  };

  has = (k: string) => this.v.has(k);
  private get = <T extends Value>(k: string, d: T): T => (this.v.get(k) as T) ?? d;
  private opt = <T extends Value>(k: string) => this.v.get(k) as T | undefined;

  private async set(k: string, v: Value | null | undefined, notify = true) {
    if (v == null) {
      this.v.delete(k);
      await this.db.run('DELETE FROM kv WHERE k=?', [k]);
    } else {
      this.v.set(k, v);
      await this.db.run('INSERT OR REPLACE INTO kv(k, v) VALUES(?,?)', [k, JSON.stringify(v)]);
    }
    if (notify) this.listeners.forEach((f) => f());
  }

  get witr() { return this.get('witr', true); }
  setWitr = (v: boolean) => this.set('witr', v);
  get qiyam() { return this.get('qiyam', true); }
  setQiyam = (v: boolean) => this.set('qiyam', v);
  get female() { return this.get('female', false); }
  setFemale = (v: boolean) => this.set('female', v);
  get reminders() { return this.get('reminders', true); }
  setReminders = (v: boolean) => this.set('reminders', v);
  get remindersAsked() { return this.get('remindersAsked', false); }
  setRemindersAsked = (v: boolean) => this.set('remindersAsked', v);
  /** What reminders were last scheduled for (days, times, language). */
  get remindersSig() { return this.opt<string>('remindersSig'); }
  setRemindersSig = (v: string | undefined) => this.set('remindersSig', v, false);
  get method() { return this.opt<number>('method'); }
  setMethod = (v: number | undefined) => this.set('method', v);
  /** Custom method (Aladhan 99) angles; MWL-like defaults. */
  get fajrAngle() { return this.get('fajrAngle', 18); }
  setFajrAngle = (v: number) => this.set('fajrAngle', v);
  get ishaAngle() { return this.get('ishaAngle', 17); }
  setIshaAngle = (v: number) => this.set('ishaAngle', v);
  get school() { return this.get('school', 1); }
  setSchool = (v: number) => this.set('school', v);
  get lat() { return this.opt<number>('lat'); }
  get lng() { return this.opt<number>('lng'); }
  get city() { return this.opt<string>('city'); }
  get country() { return this.opt<string>('country'); }
  async setLocation(p: { lat?: number; lng?: number; city?: string; country?: string }) {
    await this.set('lat', p.lat, false);
    await this.set('lng', p.lng, false);
    await this.set('city', p.city, false);
    await this.set('country', p.country);
  }
  get locale() { return this.opt<string>('locale'); }
  setLocale = (v: string | undefined) => this.set('locale', v);
  get setupDone() { return this.get('setupDone', false); }
  setSetupDone = (v: boolean) => this.set('setupDone', v);
  get introSeen() { return this.get('introSeen', false); }
  setIntroSeen = (v: boolean) => this.set('introSeen', v);
  setLegacyChecked = () => this.set('legacyChecked', true, false);
  get firstDay() { return this.opt<string>('firstDay'); }
  setFirstDay = (v: string) => this.set('firstDay', v);
  lastChecked = (module: string) => this.opt<string>(`lastChecked.${module}`);
  setLastChecked = (module: string, date: string) => this.set(`lastChecked.${module}`, date);
}
