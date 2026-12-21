import { Box, BOX_STATES, BoxState } from './box';
import { parseYmd, ymd } from './dates';

export const CSV_HEADER = 'module,date,item,state,menstrual,generated';
export const MAX_CSV_BYTES = 10 * 1024 * 1024;

/** One row per box; `menstrual` is 1 on every row of a flagged date. Ends with a newline. */
export function exportCsv(boxes: Box[], menstrual: Set<string>) {
  return (
    [
      CSV_HEADER,
      ...boxes.map(
        (x) => `${x.module},${x.date},${x.item},${x.state},${menstrual.has(x.date) ? 1 : 0},${x.generated ? 1 : 0}`,
      ),
    ].join('\n') + '\n'
  );
}

/** null = invalid. Strict: the whole file is validated. known: module id -> all item ids. */
export function parseCsv(text: string, known: Record<string, Set<string>>) {
  if (text.startsWith('\uFEFF')) text = text.slice(1);
  const lines = text
    .split('\n')
    .map((l) => (l.endsWith('\r') ? l.slice(0, -1) : l))
    .filter((l) => l.length);
  if (!lines.length || lines[0] !== CSV_HEADER) return null;
  const boxes: Box[] = [];
  const flags = new Map<string, boolean>();
  const keys = new Set<string>();
  for (const l of lines.slice(1)) {
    const c = l.split(',');
    if (c.length !== 6) return null;
    const [module, date, item, s, m, g] = c;
    if (!known[module]?.has(item)) return null;
    if (!/^\d{4}-\d{2}-\d{2}$/.test(date) || ymd(parseYmd(date)) !== date) return null;
    if (!(BOX_STATES as readonly string[]).includes(s) || !['0', '1'].includes(m) || !['0', '1'].includes(g)) return null;
    const k = `${module}/${item}/${date}`;
    if (keys.has(k)) return null;
    keys.add(k);
    if (flags.has(date) && flags.get(date) !== (m === '1')) return null;
    flags.set(date, m === '1');
    boxes.push({ module, item, date, state: s as BoxState, generated: g === '1' });
  }
  return { boxes, menstrual: new Set([...flags].filter(([, v]) => v).map(([d]) => d)) };
}
