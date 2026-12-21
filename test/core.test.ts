import { BoxRepo } from '../src/core/boxRepo';
import { exportCsv, parseCsv } from '../src/core/csv';
import { addDays, parseYmd, ymd } from '../src/core/dates';
import { migrate } from '../src/core/db';
import { runDayCheck, settleImport } from '../src/core/dayCheck';
import { dayColor, linearTrend, trendLines } from '../src/core/history';
import { Settings } from '../src/core/settings';
import { PrayerModule } from '../src/prayer/prayerModule';
import { memDb } from './memDb';

const P = 'prayer';

async function setup() {
  const db = await memDb();
  const repo = new BoxRepo(db);
  const s = await Settings.load(db);
  const m = new PrayerModule(repo, s, async () => null);
  return { db, repo, s, m };
}

test('dates step across month ends and DST', () => {
  expect(addDays('2026-03-28', 2)).toBe('2026-03-30');
  expect(addDays('2026-12-31', 1)).toBe('2027-01-01');
  expect(ymd(parseYmd('2026-02-03'))).toBe('2026-02-03');
});

test('migrate is idempotent and refuses a newer database', async () => {
  const { db } = await setup();
  await migrate(db);
  await db.run('PRAGMA user_version = 5');
  await expect(migrate(db)).rejects.toThrow();
});

test('settings persist through the kv table', async () => {
  const { db, s } = await setup();
  await s.setWitr(false);
  await s.setLocation({ city: 'Tashkent', country: 'Uzbekistan' });
  const again = await Settings.load(db);
  expect(again.witr).toBe(false);
  expect(again.city).toBe('Tashkent');
  expect(again.lat).toBeUndefined();
});

test('fill and undo the newest owed box', async () => {
  const { repo } = await setup();
  await repo.set(P, 'fajr', '2026-12-01', 'owed');
  await repo.set(P, 'fajr', '2026-12-02', 'owed');
  expect(await repo.fillLatestOwed(P, 'fajr', '2026-12-05')).toBe(true);
  expect(await repo.get(P, 'fajr', '2026-12-02')).toBe('qada');
  expect((await repo.owedCounts(P, ['fajr'])).fajr).toBe(1);
  expect(await repo.undoLastFill(P, 'fajr')).toBe(true);
  expect((await repo.owedCounts(P, ['fajr'])).fajr).toBe(2);
});

test('qada widget toggle is per prayer day and starts unticked each day', async () => {
  const { repo } = await setup();
  for (const d of ['2026-12-01', '2026-12-02', '2026-12-03']) await repo.set(P, 'dhuhr', d, 'owed');
  expect(await repo.toggleDayFill(P, 'dhuhr', '2026-12-10')).toBe(true);
  expect(await repo.filledOn(P, '2026-12-10')).toEqual(new Set(['dhuhr']));
  // second tap the same day unticks: the made-up box is owed again
  await repo.toggleDayFill(P, 'dhuhr', '2026-12-10');
  expect(await repo.filledOn(P, '2026-12-10')).toEqual(new Set());
  expect((await repo.owedCounts(P, ['dhuhr'])).dhuhr).toBe(3);
  // made up on the 10th; the 11th starts unticked and a tap makes up the next one, never undoing the 10th
  await repo.toggleDayFill(P, 'dhuhr', '2026-12-10');
  expect(await repo.filledOn(P, '2026-12-11')).toEqual(new Set());
  await repo.toggleDayFill(P, 'dhuhr', '2026-12-11');
  expect((await repo.owedCounts(P, ['dhuhr'])).dhuhr).toBe(1);
  expect(await repo.filledOn(P, '2026-12-11')).toEqual(new Set(['dhuhr']));
});

test('qada widget toggle with nothing owed does nothing', async () => {
  const { repo } = await setup();
  expect(await repo.toggleDayFill(P, 'asr', '2026-12-10')).toBe(false);
});

test('day check closes each finished day once and marks unticked fard owed', async () => {
  const { repo, s, m } = await setup();
  await runDayCheck(new Date(2026, 11, 1, 9), [m], repo, s);
  expect(s.lastChecked(P)).toBe('2026-11-30');
  await m.setAda('fajr', '2026-12-01', true);
  await runDayCheck(new Date(2026, 11, 3, 9), [m], repo, s);
  expect(s.lastChecked(P)).toBe('2026-12-02');
  expect(await repo.get(P, 'fajr', '2026-12-01')).toBe('ada');
  expect(await repo.get(P, 'dhuhr', '2026-12-01')).toBe('owed');
  expect(await repo.get(P, 'witr', '2026-12-02')).toBe('owed');
  expect(await repo.get(P, 'qiyam', '2026-12-02')).toBeNull(); // qiyam is never owed
  // unticking on a closed day makes the box owed
  await m.setAda('fajr', '2026-12-01', false);
  expect(await repo.get(P, 'fajr', '2026-12-01')).toBe('owed');
});

test('menstrual day keeps ada and turns owed grey, unmark restores owed', async () => {
  const { repo, s, m } = await setup();
  await s.setLastChecked(P, '2026-12-05');
  await repo.set(P, 'fajr', '2026-12-04', 'ada');
  await repo.set(P, 'dhuhr', '2026-12-04', 'owed');
  await m.setMenstrual('2026-12-04', true);
  expect(await repo.get(P, 'fajr', '2026-12-04')).toBe('ada');
  expect(await repo.get(P, 'dhuhr', '2026-12-04')).toBe('menstrual');
  expect(await repo.get(P, 'asr', '2026-12-04')).toBe('menstrual');
  await m.setMenstrual('2026-12-04', false);
  expect(await repo.get(P, 'asr', '2026-12-04')).toBe('owed');
});

test('starting qada generates history and a redo keeps made-up progress', async () => {
  const { repo, s, m } = await setup();
  await s.setFirstDay('2026-12-10');
  await m.applyStartingQada({ fajr: 3, dhuhr: 1, asr: 1, maghrib: 1, isha: 1, witr: 1 }, null);
  expect((await repo.owedCounts(P, ['fajr', 'dhuhr'])).fajr).toBe(3);
  expect(await repo.get(P, 'dhuhr', '2026-12-07')).toBe('qada');
  expect((await repo.range(P, '2026-12-07', '2026-12-07', true)).map((b) => b.item)).toEqual(['fajr']); // filler qada hidden
  await repo.fillLatestOwed(P, 'fajr', '2026-12-10');
  await m.applyStartingQada({ fajr: 5, dhuhr: 1, asr: 1, maghrib: 1, isha: 1, witr: 1 }, null);
  expect((await repo.owedCounts(P, ['fajr'])).fajr).toBe(4);
  expect(await repo.filledOn(P, '2026-12-10')).toEqual(new Set(['fajr'])); // the make-up keeps its own day
});

test('csv round trip and strict parse', () => {
  const boxes = [
    { module: P, item: 'fajr', date: '2026-12-01', state: 'ada' as const, generated: false },
    { module: P, item: 'dhuhr', date: '2026-12-01', state: 'owed' as const, generated: true },
  ];
  const text = exportCsv(boxes, new Set(['2026-12-01']));
  const known = { prayer: new Set(['fajr', 'dhuhr']) };
  expect(parseCsv(text, known)).toEqual({ boxes, menstrual: new Set(['2026-12-01']) });
  expect(parseCsv(text.replace('owed', 'nope'), known)).toBeNull();
  expect(parseCsv(text.replace('2026-12-01,dhuhr', '2026-02-30,dhuhr'), known)).toBeNull();
  expect(parseCsv('\uFEFF' + text.replace(/\n/g, '\r\n'), known)).not.toBeNull();
});

test('import replaces all history', async () => {
  const { repo } = await setup();
  await repo.set(P, 'fajr', '2026-01-01', 'owed');
  await repo.replaceAll([{ module: P, item: 'isha', date: '2026-02-02', state: 'ada' }], new Set(['2026-02-02']));
  expect(await repo.get(P, 'fajr', '2026-01-01')).toBeNull();
  expect(await repo.isMenstrual('2026-02-02')).toBe(true);
});

test('day colours', () => {
  expect(dayColor(['ada', 'ada'], false, true)).toBe('blue');
  expect(dayColor(['ada', 'qada'], false, true)).toBe('green');
  expect(dayColor(['ada', 'owed'], false, true)).toBe('yellow');
  expect(dayColor(['owed', 'owed'], false, true)).toBe('red');
  expect(dayColor([], false, true)).toBe('empty');
  expect(dayColor(['owed'], true, true)).toBe('grey');
});

test('trend lines: ada, qada and qiyam weekly shares', () => {
  const states = new Map<string, any>();
  // week 1: fajr on time, dhuhr made up later, qiyam prayed on 3 of 7 nights
  for (let i = 0; i < 7; i++) {
    const d = addDays('2026-11-02', i);
    states.set(`${d}/fajr`, 'ada');
    states.set(`${d}/dhuhr`, i < 4 ? 'qada' : 'owed');
    if (i < 3) states.set(`${d}/qiyam`, 'ada');
  }
  const lines = trendLines(states, ['fajr', 'dhuhr'], true, '2026-11-02', '2026-11-15', () => true);
  expect(lines.map((l) => l.key)).toEqual(['ada', 'qada', 'qiyam']);
  expect(lines[0].series[0]).toBe(50);
  expect(lines[1].series[0]).toBe(29); // 4 of 14
  expect(lines[2].series[0]).toBe(43); // 3 of 7
  expect(lines[0].series[1]).toBe(0); // tracked days with no box count as missed
  expect(trendLines(states, [], false, '2026-11-02', '2026-11-08', () => true)).toEqual([]);
});

test('linear trend', () => {
  expect(linearTrend([10, null, 30])).toEqual({ a: 10, b: 10 });
  expect(linearTrend([null, 5])).toBeNull();
});

test('legacy Flutter history is copied once into the new schema', async () => {
  const { DatabaseSync } = require('node:sqlite');
  const raw = new DatabaseSync(':memory:');
  raw.exec(`CREATE TABLE box(module TEXT, item TEXT, date TEXT, state TEXT, generated INTEGER);
    CREATE TABLE qada_log(id INTEGER PRIMARY KEY AUTOINCREMENT, module TEXT, item TEXT, box_date TEXT, at TEXT);
    CREATE TABLE day(date TEXT PRIMARY KEY, menstrual INTEGER);
    CREATE TABLE times(date TEXT PRIMARY KEY, fajr TEXT, sunrise TEXT, dhuhr TEXT, asr TEXT, maghrib TEXT, isha TEXT, lastthird TEXT);
    INSERT INTO box VALUES('prayer','fajr','2026-11-01','qada',1),('prayer','fajr','2026-12-01','ada',0),('prayer','dhuhr','2026-12-04','open',0);
    INSERT INTO qada_log(module,item,box_date,at) VALUES('prayer','fajr','2026-11-01','2026-12-02T10:00:00');
    INSERT INTO day VALUES('2026-12-03',1);`);
  const old = {
    run: async () => ({ changes: 0 }),
    all: async (sql: string) => raw.prepare(sql).all(),
    tx: async (f: any) => f(old),
  } as any;
  const { importLegacy } = require('../src/core/legacy');
  const { repo, s, db } = await setup();
  expect(await importLegacy(db, old, s)).toBe(3);
  expect(await repo.get(P, 'fajr', '2026-12-01')).toBe('ada');
  expect(await repo.isMenstrual('2026-12-03')).toBe(true);
  expect(s.firstDay).toBe('2026-12-01');
  expect(s.lastChecked(P)).toBe('2026-12-03');
  expect(await repo.undoLastFill(P, 'fajr')).toBe(true);
});

test('widget: qada cells reset each prayer day, taps only write for the current day', async () => {
  const { widgetModel, applyTap } = require('../src/prayer/widgetData');
  const { translator } = require('../src/core/i18n');
  const { repo, s, m } = await setup();
  await s.setSetupDone(true);
  await repo.set(P, 'isha', '2026-12-01', 'owed');
  await repo.set(P, 'isha', '2026-12-02', 'owed');
  const t = translator('en');
  const hm = () => '';
  const day1 = new Date(2026, 11, 10, 12);
  expect(await applyTap(m, 'FILL', 'isha', '2026-12-09', day1)).toBe(false); // stale widget day
  expect(await applyTap(m, 'FILL', 'isha', '2026-12-10', day1)).toBe(true);
  let w = await widgetModel(m, t, day1, hm);
  expect(w.qada.find((c: any) => c.id === 'isha').done).toBe(true);
  const day2 = new Date(2026, 11, 11, 12);
  w = await widgetModel(m, t, day2, hm);
  expect(w.qada.find((c: any) => c.id === 'isha').done).toBe(false);
  await applyTap(m, 'TICK', 'fajr', '2026-12-11', day2);
  w = await widgetModel(m, t, day2, hm);
  expect(w.ada.find((c: any) => c.id === 'fajr').done).toBe(true);
});

test('import closes past open days and moves firstDay to the first real day', async () => {
  const { repo, s, m } = await setup();
  await s.setFirstDay('2026-12-10');
  await s.setLastChecked(P, '2026-12-20');
  await repo.replaceAll(
    [
      { module: P, item: 'fajr', date: '2026-11-01', state: 'owed', generated: true },
      { module: P, item: 'fajr', date: '2026-12-01', state: 'ada', generated: false },
      { module: P, item: 'fajr', date: '2026-12-05', state: 'open', generated: false },
    ],
    new Set(),
  );
  await settleImport([m], repo, s);
  expect(s.firstDay).toBe('2026-12-01');
  expect(await repo.get(P, 'fajr', '2026-12-01')).toBe('ada');
  expect(await repo.get(P, 'fajr', '2026-12-05')).toBe('owed');
  expect(await repo.get(P, 'dhuhr', '2026-12-01')).toBe('owed');
});
