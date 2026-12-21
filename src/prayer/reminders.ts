import { addDays, ymd } from '../core/dates';
import { prayerName, T } from '../core/i18n';
import { Settings } from '../core/settings';
import { DayTimes, FARD, timeOf } from './rules';

export const REMINDER_DAYS = 7;

/** Fard start times strictly after now; id = yyyyMMdd + index. */
export function reminderPlan(days: DayTimes[], now: Date) {
  return days.flatMap((d) =>
    FARD.flatMap((item, i) => {
      const at = timeOf(d, item)!;
      return at > now ? [{ id: `${d.date.replace(/-/g, '')}${i}`, at, item }] : [];
    }),
  );
}

/** Platform seam over expo-notifications; tests fake it. */
export interface Notifier {
  cancelAll(): Promise<void>;
  /** How many reminders are scheduled now. */
  pending(): Promise<number>;
  requestPermission(): Promise<boolean>;
  schedule(id: string, at: Date, title: string, body: string): Promise<void>;
}

/** Cancels and reschedules all reminders from the times cache. Idempotent, never throws. */
export async function scheduleReminders(
  s: Settings,
  timesFor: (d: string) => Promise<DayTimes | null>,
  n: Notifier,
  t: T,
  now: Date,
  force = false,
) {
  try {
    if (!s.reminders) {
      await n.cancelAll();
      await s.setRemindersSig(undefined);
      return;
    }
    const days: DayTimes[] = [];
    // From yesterday: a high-latitude Isha after midnight is stored on the previous date.
    for (let i = -1; i < REMINDER_DAYS; i++) {
      const d = await timesFor(addDays(ymd(now), i));
      if (d) days.push(d);
    }
    // Same days, times and language as last time: what is scheduled is still right, so skip the reschedule.
    const sig = JSON.stringify([t.lang, days.map((d) => FARD.map((i) => timeOf(d, i)!.getTime()))]);
    // A force stop clears the alarms but not the stored list, so a new process (force) always reschedules.
    if (!force && sig === s.remindersSig && (await n.pending()) > 0) return;
    await n.cancelAll();
    const plan = reminderPlan(days, now);
    if (!plan.length) return;
    if (!s.remindersAsked) {
      await s.setRemindersAsked(true); // set first: a kill during the request never loops
      await n.requestPermission();
    }
    for (const r of plan) await n.schedule(r.id, r.at, prayerName(t, r.item), t('reminderBody'));
    await s.setRemindersSig(sig);
  } catch (e) {
    console.warn('reminders failed', (e as Error)?.name); // no message: may hold dates
  }
}
