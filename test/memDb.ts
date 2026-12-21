import { DatabaseSync } from 'node:sqlite';
import { Db, migrate } from '../src/core/db';

/** In-memory database for tests, same Db surface as the app's expo-sqlite adapter. */
export async function memDb(): Promise<Db> {
  const raw = new DatabaseSync(':memory:');
  const db: Db = {
    run: async (sql, params = []) => ({ changes: Number(raw.prepare(sql).run(...params).changes) }),
    all: async (sql, params = []) => raw.prepare(sql).all(...params) as any,
    tx: async (fn) => {
      raw.exec('BEGIN');
      try {
        const r = await fn(db);
        raw.exec('COMMIT');
        return r;
      } catch (e) {
        raw.exec('ROLLBACK');
        throw e;
      }
    },
  };
  await migrate(db);
  return db;
}
