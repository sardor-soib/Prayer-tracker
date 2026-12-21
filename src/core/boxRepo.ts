import { Box, BoxState } from './box';
import { Db, Param } from './db';

type Row = { module: string; item: string; date: string; state: BoxState; generated: number };
const toBox = (r: Row): Box => ({ ...r, generated: r.generated === 1 });
const nowIso = () => new Date().toISOString();
const qs = (n: number) => Array(n).fill('?').join(',');

/** Inserts boxes in multi-row statements: one bridge call per 200 rows instead of one per row. */
export async function insertBoxes(t: Db, boxes: Box[], verb = 'INSERT') {
  for (let i = 0; i < boxes.length; i += 200) {
    const part = boxes.slice(i, i + 200);
    await t.run(
      `${verb} INTO box(module,item,date,state,generated) VALUES ${part.map(() => '(?,?,?,?,?)').join(',')}`,
      part.flatMap((x) => [x.module, x.item, x.date, x.state, x.generated ? 1 : 0]),
    );
  }
}

/** All reads and writes of history boxes. Qada counts are derived here, never stored. */
export class BoxRepo {
  constructor(readonly db: Db) {}

  set(module: string, item: string, date: string, s: BoxState, generated = false, db: Db = this.db) {
    return db.run('INSERT OR REPLACE INTO box(module,item,date,state,generated) VALUES(?,?,?,?,?)', [
      module,
      item,
      date,
      s,
      generated ? 1 : 0,
    ]);
  }

  /** Manual edit (History sheet): writes s and drops the box's qada_log rows. */
  setManual(module: string, item: string, date: string, s: BoxState) {
    return this.db.tx(async (t) => {
      await t.run('DELETE FROM qada_log WHERE module=? AND item=? AND box_date=?', [module, item, date]);
      await this.set(module, item, date, s, false, t);
    });
  }

  async get(module: string, item: string, date: string): Promise<BoxState | null> {
    const r = await this.db.all<{ state: BoxState }>('SELECT state FROM box WHERE module=? AND item=? AND date=?', [
      module,
      item,
      date,
    ]);
    return r[0]?.state ?? null;
  }

  async owedCounts(module: string, items: string[]): Promise<Record<string, number>> {
    const rows = await this.db.all<{ item: string; c: number }>(
      "SELECT item, COUNT(*) c FROM box WHERE module=? AND state='owed' GROUP BY item",
      [module],
    );
    const m = Object.fromEntries(rows.map((r) => [r.item, r.c]));
    return Object.fromEntries(items.map((i) => [i, m[i] ?? 0]));
  }

  /** Turns the newest owed box into qada and logs it under prayer day `day`. False if none is owed. */
  fillLatestOwed(module: string, item: string, day: string, db?: Db): Promise<boolean> {
    const go = async (t: Db) => {
      const r = await t.all<{ date: string }>(
        "SELECT date FROM box WHERE module=? AND item=? AND state='owed' ORDER BY date DESC LIMIT 1",
        [module, item],
      );
      if (!r.length) return false;
      await t.run("UPDATE box SET state='qada' WHERE module=? AND item=? AND date=?", [module, item, r[0].date]);
      await t.run('INSERT INTO qada_log(module,item,box_date,at,day) VALUES(?,?,?,?,?)', [
        module,
        item,
        r[0].date,
        nowIso(),
        day,
      ]);
      return true;
    };
    return db ? go(db) : this.db.tx(go);
  }

  /** Reverts the newest fill whose box is still qada (boxes edited since are skipped). Only fills of `day` if given. */
  undoLastFill(module: string, item: string, day?: string, db?: Db): Promise<boolean> {
    const go = async (t: Db) => {
      const logs = await t.all<{ id: number; box_date: string }>(
        `SELECT id, box_date FROM qada_log WHERE module=? AND item=?${day ? ' AND day=?' : ''} ORDER BY id DESC`,
        day ? [module, item, day] : [module, item],
      );
      for (const l of logs) {
        await t.run('DELETE FROM qada_log WHERE id=?', [l.id]);
        const { changes } = await t.run(
          "UPDATE box SET state='owed' WHERE module=? AND item=? AND date=? AND state='qada'",
          [module, item, l.box_date],
        );
        if (changes === 1) return true;
      }
      return false;
    };
    return db ? go(db) : this.db.tx(go);
  }

  /** Items with at least one fill on prayer day `day` (the qada widget shows those as done). */
  async filledOn(module: string, day: string): Promise<Set<string>> {
    const r = await this.db.all<{ item: string }>(
      `SELECT DISTINCT l.item FROM qada_log l JOIN box b ON b.module=l.module AND b.item=l.item
       AND b.date=l.box_date AND b.state='qada' WHERE l.module=? AND l.day=?`,
      [module, day],
    );
    return new Set(r.map((x) => x.item));
  }

  /**
   * Qada widget button: like the Ada buttons, it is per prayer day. Unticked: make up the newest owed one
   * and tick it for today. Ticked today: undo today's fill. A new prayer day starts unticked.
   */
  toggleDayFill(module: string, item: string, day: string): Promise<boolean> {
    return this.db.tx(async (t) =>
      (await this.undoLastFill(module, item, day, t)) ? true : this.fillLatestOwed(module, item, day, t),
    );
  }

  async range(module: string, from: string, to: string): Promise<Box[]> {
    const r = await this.db.all<Row>(
      'SELECT * FROM box WHERE module=? AND date>=? AND date<=? ORDER BY date, item',
      [module, from, to],
    );
    return r.map(toBox);
  }

  /** Fills per prayer day of `module` in [from, to], per item (history trend). */
  async fillsByDay(module: string, from: string, to: string): Promise<{ day: string; item: string; n: number }[]> {
    return this.db.all(
      'SELECT day, item, COUNT(*) n FROM qada_log WHERE module=? AND day>=? AND day<=? GROUP BY day, item',
      [module, from, to],
    );
  }

  /** Flags or unflags date; with items also moves those boxes (on: missing/open/owed -> menstrual; off: menstrual -> restore). */
  setMenstrual(date: string, on: boolean, module = '', items: string[] = [], restore: BoxState = 'open') {
    return this.db.tx(async (t) => {
      if (on) await t.run('INSERT OR REPLACE INTO day(date, menstrual) VALUES(?,1)', [date]);
      else await t.run('DELETE FROM day WHERE date=?', [date]);
      for (const item of items) {
        const args: Param[] = [module, item, date];
        if (on) {
          await t.run("INSERT OR IGNORE INTO box(module,item,date,state,generated) VALUES(?,?,?,'menstrual',0)", args);
          await t.run("UPDATE box SET state='menstrual' WHERE module=? AND item=? AND date=? AND state IN ('open','owed')", args);
        } else {
          await t.run("UPDATE box SET state=? WHERE module=? AND item=? AND date=? AND state='menstrual'", [
            restore,
            ...args,
          ]);
        }
      }
    });
  }

  async isMenstrual(date: string) {
    return (await this.db.all('SELECT 1 FROM day WHERE date=? AND menstrual=1', [date])).length > 0;
  }

  async menstrualDates(from: string, to: string): Promise<Set<string>> {
    const r = await this.db.all<{ date: string }>('SELECT date FROM day WHERE menstrual=1 AND date>=? AND date<=?', [
      from,
      to,
    ]);
    return new Set(r.map((x) => x.date));
  }

  /** Redo of starting qada: keeps made-up progress as a count and menstrual flags. items limits the redo. */
  replaceGenerated(module: string, boxes: Box[], items: string[] | null, day: string) {
    return this.db.tx(async (t) => {
      const only = (col: string) => (items ? ` AND ${col} IN (${qs(items.length)})` : '');
      const args: Param[] = [module, ...(items ?? [])];
      const made = await t.all<{ item: string; c: number }>(
        `SELECT b.item, COUNT(DISTINCT b.date) c FROM box b JOIN qada_log l
         ON l.module=b.module AND l.item=b.item AND l.box_date=b.date
         WHERE b.module=? AND b.generated=1 AND b.state='qada'${only('b.item')} GROUP BY b.item`,
        args,
      );
      await t.run(
        `DELETE FROM qada_log WHERE module=? AND EXISTS (SELECT 1 FROM box b WHERE b.module=qada_log.module
         AND b.item=qada_log.item AND b.date=qada_log.box_date AND b.generated=1)${only('item')}`,
        args,
      );
      await t.run(`DELETE FROM box WHERE module=? AND generated=1${only('item')}`, args);
      await insertBoxes(t, boxes, 'INSERT OR IGNORE');
      await t.run(
        `UPDATE box SET state='menstrual' WHERE module=? AND generated=1 AND state='owed'
         AND date IN (SELECT date FROM day WHERE menstrual=1)${only('item')}`,
        args,
      );
      const newest =
        "SELECT date FROM box WHERE module=? AND item=? AND generated=1 AND state='owed' ORDER BY date DESC LIMIT ?";
      for (const r of made) {
        const a: Param[] = [module, r.item, r.c];
        await t.run(`INSERT INTO qada_log(module,item,box_date,at,day) SELECT ?, ?, date, ?, ? FROM (${newest})`, [
          module,
          r.item,
          nowIso(),
          day,
          ...a,
        ]);
        await t.run(`UPDATE box SET state='qada' WHERE module=? AND item=? AND date IN (${newest})`, [
          module,
          r.item,
          ...a,
        ]);
      }
    });
  }

  /** CSV import: replaces all history atomically. */
  replaceAll(boxes: Box[], menstrual: Set<string>) {
    return this.db.tx(async (t) => {
      await t.run('DELETE FROM box');
      await t.run('DELETE FROM qada_log');
      await t.run('DELETE FROM day');
      await insertBoxes(t, boxes);
      for (const d of menstrual) await t.run('INSERT INTO day(date, menstrual) VALUES(?,1)', [d]);
    });
  }
}
