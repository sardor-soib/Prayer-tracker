import { getLocales } from 'expo-localization';
import { BoxRepo } from '../core/boxRepo';
import { Db, migrate } from '../core/db';
import { runDayCheck } from '../core/dayCheck';
import { resolveLang, T, translator } from '../core/i18n';
import { Settings } from '../core/settings';
import { PrayerModule } from '../prayer/prayerModule';
import { scheduleReminders } from '../prayer/reminders';
import { TimesRepo } from '../prayer/times';
import { syncWidgets } from '../prayer/widget';
import { notifier } from './notifier';
import { importLegacyFile, openSqlite } from './sqlite';

/** Everything the app and the widget task share. Opened once per JS runtime. */
export class Env {
  readonly repo: BoxRepo;
  readonly times: TimesRepo;
  readonly prayer: PrayerModule;
  /** Bumped after each start chain and each write, so screens reload. */
  version = 0;
  timesOk = true;
  private force = false;
  private listeners = new Set<() => void>();
  private inFlight: Promise<void> | null = null;
  private again = false;
  private booted = false;

  constructor(
    readonly db: Db,
    readonly settings: Settings,
    readonly clock: () => Date = () => new Date(),
  ) {
    this.repo = new BoxRepo(db);
    this.times = new TimesRepo(db, settings);
    this.prayer = new PrayerModule(this.repo, settings, this.times.forDate);
    settings.subscribe(() => this.bump());
  }

  private phone = getLocales().map((l) => l.languageCode);
  private tr?: T;

  /** Translator for the chosen (else phone) language, cached: screens read it on every render. */
  get t(): T {
    const lang = resolveLang(this.settings.locale, this.phone);
    if (this.tr?.lang !== lang) this.tr = translator(lang);
    return this.tr;
  }

  subscribe = (f: () => void) => {
    this.listeners.add(f);
    return () => void this.listeners.delete(f);
  };

  bump() {
    this.version++;
    this.listeners.forEach((f) => f());
  }

  /** Location, method or school changed: the next chain refetches times. */
  timesChanged() {
    this.force = true;
  }

  /** After a write from a screen: reload screens and push the widgets. */
  async wrote<T>(p: Promise<T>): Promise<T> {
    const r = await p;
    this.bump();
    this.syncSoon();
    return r;
  }

  private syncTimer?: ReturnType<typeof setTimeout>;
  /** Widgets redraw once taps settle, so their queries never compete with the screen's reload. */
  syncSoon() {
    clearTimeout(this.syncTimer);
    this.syncTimer = setTimeout(() => void syncWidgets(this), 700);
  }

  /**
   * Start/resume work as one serialized chain: times refresh, day check, reminders, widgets.
   * A call during a run queues one rerun. No-op before setup. Never throws.
   */
  run(): Promise<void> {
    if (!this.settings.setupDone) return Promise.resolve();
    if (this.inFlight) {
      this.again = true;
      return this.inFlight;
    }
    return (this.inFlight = (async () => {
      do {
        this.again = false;
        const force = this.force;
        this.force = false; // a timesChanged() during the fetch sets it again for the queued rerun
        const ok = await this.times.refresh(this.clock(), force);
        if (!ok && force) this.force = true; // a failed forced refresh keeps the old cache and retries next chain
        this.timesOk = ok;
        this.phone = getLocales().map((l) => l.languageCode); // the phone language may have changed meanwhile
        try {
          await runDayCheck(this.clock(), [this.prayer], this.repo, this.settings);
          await scheduleReminders(this.settings, this.times.forDate, notifier(this.t('reminderChannel')), this.t, this.clock(), !this.booted);
          this.booted = true;
          await syncWidgets(this);
        } catch (e) {
          console.warn('start work failed', (e as Error)?.name);
        }
      } while (this.again);
      this.inFlight = null;
      this.bump();
    })());
  }
}

let env: Promise<Env> | null = null;

export function openEnv(): Promise<Env> {
  return (env ??= (async () => {
    const db = await openSqlite();
    await migrate(db);
    const settings = await Settings.load(db);
    // A failed copy is retried on the next start rather than lost.
    if (!settings.has('legacyChecked') && (await importLegacyFile(db, settings))) await settings.setLegacyChecked();
    return new Env(db, settings);
  })().catch((e) => {
    env = null; // retry on the next call instead of failing forever
    throw e;
  }));
}
