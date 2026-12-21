import { BoxRepo } from './boxRepo';
import { addDays } from './dates';
import { TrackerModule } from './module';
import { Settings } from './settings';

/** Closes every finished day not yet closed, once. Safe to call on every app open. */
export async function runDayCheck(now: Date, mods: TrackerModule[], repo: BoxRepo, s: Settings) {
  for (const m of mods) {
    const today = await m.prayerDay(now);
    if (!s.firstDay) await s.setFirstDay(today);
    // A module never checked starts today, so one added later does not owe the days before it existed.
    if (!s.lastChecked(m.id)) await s.setLastChecked(m.id, addDays(today, -1));
    let d = addDays(s.lastChecked(m.id)!, 1);
    let closed: string | undefined;
    try {
      while (d < today) {
        await m.closeDay(d, repo, s);
        closed = d;
        d = addDays(d, 1);
      }
    } finally {
      if (closed) await s.setLastChecked(m.id, closed);
    }
  }
}
