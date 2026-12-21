import { addDays } from './dates';
import { Db } from './db';
import { Settings } from './settings';

/**
 * One-time copy of the Flutter app's history (same package, old sqflite file) into the new database, so an
 * in-place update keeps it. Copies boxes, qada log, menstrual days and cached times; sets firstDay and lastChecked
 * from the copied boxes (closeDay is idempotent, so re-closing the last day is harmless). Settings are not
 * readable from here: the user runs setup again, and can Skip starting qada to keep the copied history.
 */
export async function importLegacy(db: Db, old: Db, s: Settings): Promise<number> {
  const boxes = await old.all<{ module: string; item: string; date: string; state: string; generated: number }>(
    'SELECT module, item, date, state, generated FROM box',
  );
  if (!boxes.length) return 0;
  const logs = await old.all<{ module: string; item: string; box_date: string; at: string }>(
    'SELECT module, item, box_date, at FROM qada_log ORDER BY id',
  );
  const days = await old.all<{ date: string }>('SELECT date FROM day WHERE menstrual=1');
  const times = await old.all<Record<string, string>>('SELECT * FROM times').catch(() => []);
  await db.tx(async (t) => {
    for (const b of boxes) {
      await t.run('INSERT OR REPLACE INTO box(module,item,date,state,generated) VALUES(?,?,?,?,?)', [
        b.module,
        b.item,
        b.date,
        b.state,
        b.generated,
      ]);
    }
    for (const l of logs) {
      // The old log has no prayer day; the fill's calendar date stands in for it.
      await t.run('INSERT INTO qada_log(module,item,box_date,at,day) VALUES(?,?,?,?,?)', [
        l.module,
        l.item,
        l.box_date,
        l.at,
        l.at.slice(0, 10),
      ]);
    }
    for (const d of days) await t.run('INSERT OR REPLACE INTO day(date, menstrual) VALUES(?,1)', [d.date]);
    for (const r of times) {
      await t.run(
        'INSERT OR REPLACE INTO times(date,fajr,sunrise,dhuhr,asr,maghrib,isha,lastthird) VALUES(?,?,?,?,?,?,?,?)',
        [r.date, r.fajr, r.sunrise, r.dhuhr, r.asr, r.maghrib, r.isha, r.lastthird],
      );
    }
  });
  const tracked = boxes.filter((b) => !b.generated).map((b) => b.date).sort();
  const all = boxes.map((b) => b.date).sort();
  if (!s.firstDay) await s.setFirstDay(tracked[0] ?? addDays(all[all.length - 1], 1));
  if (!s.lastChecked('prayer')) await s.setLastChecked('prayer', addDays(all[all.length - 1], -1));
  return boxes.length;
}
