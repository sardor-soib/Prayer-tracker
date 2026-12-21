import { headerDate, prayerName, T } from '../core/i18n';
import { FARD, timeOf } from './rules';
import { PrayerModule } from './prayerModule';
import { addDays } from '../core/dates';

export type Cell = { id: string; name: string; time: string; done: boolean; current?: boolean };
export type WidgetModel = {
  day: string;
  date: string;
  next: { name: string; time: string } | null;
  ada: Cell[];
  qada: Cell[];
  qadaTitle: string;
};

/**
 * What the home widgets show for the current prayer day. Both rows reset when the prayer day changes:
 * Ada cells are that day's ticks, Qada cells are ticked when a prayer was made up from the widget or app that day.
 */
export async function widgetModel(m: PrayerModule, t: T, now: Date, hm: (d: Date) => string): Promise<WidgetModel> {
  const s = m.settings;
  const day = await m.prayerDay(now);
  const times = await m.timesFor(day);
  const done = new Set((await m.repo.range(m.id, day, day)).filter((b) => b.state === 'ada').map((b) => b.item));
  let cur = -1;
  FARD.forEach((i, k) => {
    const at = times && timeOf(times, i);
    if (at && at <= now) cur = k;
  });
  let next: WidgetModel['next'] = null;
  for (const i of FARD) {
    const at = times && timeOf(times, i);
    if (at && at > now) {
      next = { name: prayerName(t, i), time: hm(at) };
      break;
    }
  }
  if (!next) {
    const tomorrow = await m.timesFor(addDays(day, 1));
    if (tomorrow) next = { name: prayerName(t, 'fajr'), time: hm(tomorrow.fajr) };
  }
  const filled = await m.repo.filledOn(m.id, day);
  return {
    day,
    date: headerDate(t, day),
    next,
    ada: m.items(s).map((i, k) => {
      const at = times && timeOf(times, i);
      return { id: i, name: prayerName(t, i), time: at ? hm(at) : '', done: done.has(i), current: k === cur };
    }),
    qada: m.qadaList().map((i) => ({ id: i, name: prayerName(t, i), time: '', done: filled.has(i) })),
    qadaTitle: t('widgetQadaTitle'),
  };
}

/** Applies a widget tap. Only taps for the current prayer day write (a stale widget never edits another day). */
export async function applyTap(m: PrayerModule, action: string, item: string, day: string, now: Date) {
  if (!m.settings.setupDone || day !== (await m.prayerDay(now))) return false;
  if (action === 'TICK' && m.items(m.settings).includes(item)) {
    await m.setAda(item, day, (await m.repo.get(m.id, item, day)) !== 'ada');
    return true;
  }
  if (action === 'FILL' && m.qadaItems(m.settings).has(item)) {
    return m.repo.toggleDayFill(m.id, item, day);
  }
  return false;
}
