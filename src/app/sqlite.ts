import * as SQLite from 'expo-sqlite';
import { File } from 'expo-file-system';
import { Db } from '../core/db';
import { importLegacy } from '../core/legacy';
import { Settings } from '../core/settings';

/** expo-sqlite behind the Db surface. Transactions use their own exclusive connection. */
function wrap(c: SQLite.SQLiteDatabase, root: SQLite.SQLiteDatabase): Db {
  const db: Db = {
    run: async (sql, params = []) => ({ changes: (await c.runAsync(sql, params)).changes }),
    all: (sql, params = []) => c.getAllAsync(sql, params),
    tx: async (fn) => {
      if (c !== root) return fn(db); // already inside one
      let out: any;
      await root.withExclusiveTransactionAsync(async (txn) => {
        out = await fn(wrap(txn, root));
      });
      return out;
    },
  };
  return db;
}

export async function openSqlite(name = 'tracker.db'): Promise<Db> {
  const root = await SQLite.openDatabaseAsync(name);
  await root.execAsync('PRAGMA journal_mode = WAL; PRAGMA busy_timeout = 5000');
  return wrap(root, root);
}

/** The Flutter app kept tracker.db in the app's databases folder; copy its history once. Never throws; false = retry later. */
export async function importLegacyFile(db: Db, s: Settings): Promise<boolean> {
  try {
    const base = String(SQLite.defaultDatabaseDirectory).replace(/^file:\/\//, '');
    if (!/files\/SQLite\/?$/.test(base)) return true; // not Android's layout
    const dir = base.replace(/files\/SQLite\/?$/, 'databases');
    if (!new File(`file://${dir}/tracker.db`).exists) return true;
    const old = await SQLite.openDatabaseAsync('tracker.db', {}, dir);
    try {
      await importLegacy(db, wrap(old, old), s);
    } finally {
      await old.closeAsync();
    }
    return true;
  } catch (e) {
    console.warn('legacy import failed', (e as Error)?.name);
    return false;
  }
}
