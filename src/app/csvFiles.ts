import * as DocumentPicker from 'expo-document-picker';
import { File, Paths } from 'expo-file-system';
import * as Sharing from 'expo-sharing';
import { exportCsv, MAX_CSV_BYTES, parseCsv } from '../core/csv';
import { ymd } from '../core/dates';
import type { Env } from './env';

/** Share all history as one CSV. Throws on failure; a dismissed share sheet is fine. */
export async function exportHistory(env: Env) {
  const boxes = await env.repo.range(env.prayer.id, '0000-01-01', '9999-12-31');
  const menstrual = await env.repo.menstrualDates('0000-01-01', '9999-12-31');
  const f = new File(Paths.cache, `prayer-history-${ymd(env.clock())}.csv`);
  if (f.exists) f.delete();
  f.create();
  f.write(exportCsv(boxes, menstrual));
  await Sharing.shareAsync(f.uri, { mimeType: 'text/csv' });
}

/** Pick and validate a CSV. undefined = cancelled, null = invalid. */
export async function pickHistory(env: Env) {
  try {
    const r = await DocumentPicker.getDocumentAsync({ type: ['text/*', 'application/*'], copyToCacheDirectory: true });
    if (r.canceled) return undefined;
    const f = new File(r.assets[0].uri);
    if ((r.assets[0].size ?? f.size ?? 0) > MAX_CSV_BYTES) return null;
    return parseCsv(await f.text(), { [env.prayer.id]: env.prayer.allItems });
  } catch {
    return null; // exception text is never shown or logged
  }
}
