import { prayerDayOf, timeOf } from '../src/prayer/rules';
import { generateHistory, owedByAge, parseCount, TooManyDays } from '../src/prayer/startingQada';
import { parseMonth } from '../src/prayer/times';
import { reminderPlan } from '../src/prayer/reminders';
import { resolveLang, translator, headerDate } from '../src/core/i18n';

const day = (h: number) => {
  const t = (hh: number, mm = 0) => new Date(2026, 11, 21, hh, mm);
  return { date: '2026-12-21', fajr: t(h), sunrise: t(7), dhuhr: t(12), asr: t(15), maghrib: t(17), isha: t(19), lastThird: t(23) };
};

test('prayer day runs Fajr to Fajr', () => {
  expect(prayerDayOf(new Date(2026, 11, 21, 5), day(6))).toBe('2026-12-20');
  expect(prayerDayOf(new Date(2026, 11, 21, 6, 1), day(6))).toBe('2026-12-21');
  expect(prayerDayOf(new Date(2026, 11, 21, 1), null)).toBe('2026-12-21');
  expect(timeOf(day(6), 'qiyam')).toEqual(new Date(2026, 11, 22, 5));
  expect(timeOf(day(6), 'witr')).toBeNull();
});

test('starting qada helpers', () => {
  expect(parseCount(' 12 ')).toBe(12);
  expect(parseCount('-1')).toBeNull();
  expect(parseCount('1234567890')).toBeNull();
  expect(owedByAge(new Date(2000, 0, 1), 15, new Date(2015, 0, 11), ['fajr'])).toEqual({ fajr: 10 });
  const h = generateHistory({ fajr: 2 }, '2026-12-10', new Date(2026, 11, 8, 12));
  expect(h.map((b) => `${b.date}:${b.state}`)).toEqual([
    '2026-12-07:owed',
    '2026-12-06:owed',
    '2026-12-08:ada',
    '2026-12-09:ada',
  ]);
  expect(() => generateHistory({ fajr: 40000 }, '2026-12-10', null)).toThrow(TooManyDays);
});

test('aladhan month parse moves after-midnight Isha to the next day', () => {
  const json = JSON.stringify({
    code: 200,
    data: [
      {
        date: { gregorian: { date: '21-12-2026' } },
        timings: { Fajr: '06:10 (+05)', Sunrise: '07:40', Dhuhr: '12:30', Asr: '15:00', Maghrib: '17:00', Isha: '00:30', Lastthird: '01:00' },
      },
    ],
  });
  const [d] = parseMonth(json);
  expect(d.fajr).toEqual(new Date(2026, 11, 21, 6, 10));
  expect(d.isha).toEqual(new Date(2026, 11, 22, 0, 30));
  expect(() => parseMonth(json.replace('06:10', '6:10'))).toThrow();
});

test('reminder plan schedules fard after now with stable ids', () => {
  const plan = reminderPlan([day(6)], new Date(2026, 11, 21, 13));
  expect(plan.map((p) => p.item)).toEqual(['asr', 'maghrib', 'isha']);
  expect(plan[0].id).toBe('202612212');
});

test('i18n', () => {
  expect(resolveLang(undefined, ['de', 'ru'])).toBe('ru');
  expect(resolveLang('uz', ['ru'])).toBe('uz');
  const t = translator('en');
  expect(t('qadaLeft', { n: 3 })).toBe('3 left');
  expect(headerDate(t, '2026-12-21')).toBe('Monday, 21 December');
});

test('reminders reschedule only when days, times or language change', async () => {
  const { memDb } = require('./memDb');
  const { Settings } = require('../src/core/settings');
  const { scheduleReminders } = require('../src/prayer/reminders');
  const s = await Settings.load(await memDb());
  let scheduled = 0;
  let cancels = 0;
  const n = { cancelAll: async () => void cancels++, pending: async () => scheduled, requestPermission: async () => true, schedule: async () => void scheduled++ };
  const times = async (d: string) => (d === '2026-12-21' ? day(6) : null);
  const now = new Date(2026, 11, 21, 13);
  await scheduleReminders(s, times, n, translator('en'), now);
  expect([scheduled, cancels]).toEqual([3, 1]);
  await scheduleReminders(s, times, n, translator('en'), now);
  expect([scheduled, cancels]).toEqual([3, 1]); // unchanged: skipped
  await scheduleReminders(s, times, n, translator('ru'), now);
  expect([scheduled, cancels]).toEqual([6, 2]); // new language: rescheduled
  await scheduleReminders(s, times, n, translator('ru'), now, true);
  expect([scheduled, cancels]).toEqual([9, 3]); // new process after a force stop: rescheduled
});
