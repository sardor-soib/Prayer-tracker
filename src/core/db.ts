export type Param = string | number | null;

/** The small SQL surface the app needs; expo-sqlite in the app, node:sqlite in tests. */
export interface Db {
  run(sql: string, params?: Param[]): Promise<{ changes: number }>;
  all<T = Record<string, unknown>>(sql: string, params?: Param[]): Promise<T[]>;
  /** Runs fn in one exclusive transaction; rolls back if it throws. */
  tx<T>(fn: (db: Db) => Promise<T>): Promise<T>;
}

/** v1 schema. A later change appends a step to UPGRADES; never edit a shipped step. */
const V1 = [
  `CREATE TABLE IF NOT EXISTS box(module TEXT NOT NULL, item TEXT NOT NULL, date TEXT NOT NULL,
    state TEXT NOT NULL, generated INTEGER NOT NULL DEFAULT 0, PRIMARY KEY(module, item, date))`,
  // day = the prayer day the fill happened on (the qada widget resets with it).
  `CREATE TABLE IF NOT EXISTS qada_log(id INTEGER PRIMARY KEY AUTOINCREMENT, module TEXT NOT NULL,
    item TEXT NOT NULL, box_date TEXT NOT NULL, at TEXT NOT NULL, day TEXT NOT NULL)`,
  'CREATE TABLE IF NOT EXISTS day(date TEXT PRIMARY KEY, menstrual INTEGER NOT NULL DEFAULT 0)',
  `CREATE TABLE IF NOT EXISTS times(date TEXT PRIMARY KEY, fajr TEXT NOT NULL, sunrise TEXT NOT NULL,
    dhuhr TEXT NOT NULL, asr TEXT NOT NULL, maghrib TEXT NOT NULL, isha TEXT NOT NULL, lastthird TEXT NOT NULL)`,
  'CREATE TABLE IF NOT EXISTS kv(k TEXT PRIMARY KEY, v TEXT NOT NULL)',
];

export const UPGRADES: string[][] = [];

/** Brings the schema to version UPGRADES.length + 1; a newer database than the app throws. */
export async function migrate(db: Db, upgrades = UPGRADES) {
  const target = upgrades.length + 1;
  const [{ user_version: v }] = await db.all<{ user_version: number }>('PRAGMA user_version');
  if (v > target) throw new Error(`database v${v} is newer than app v${target}`);
  if (v === target) return;
  const steps = v === 0 ? [V1, ...upgrades] : upgrades.slice(v - 1);
  await db.tx(async (t) => {
    for (const s of steps.flat()) await t.run(s);
  });
  await db.run(`PRAGMA user_version = ${target}`);
}
