import React from 'react';
import Svg, { Circle, ClipPath, Defs, G, Path, Polygon, Rect } from 'react-native-svg';
import { Colors } from './theme';

/** Shape cue of a history cell, so states differ by more than colour. */
export type Mark = 'fill' | 'dot' | 'half' | 'ring';

/** One cell at (x, y): a fill, a made-up dot, a half fill (some owed) or a ring (owed). */
export function CellShape({ x, y, s, color, mark, c, id }: { x: number; y: number; s: number; color: string; mark: Mark; c: Colors; id: string }) {
  switch (mark) {
    case 'fill':
      return <Rect x={x} y={y} width={s} height={s} rx={4} fill={color} />;
    case 'dot':
      return (
        <G>
          <Rect x={x} y={y} width={s} height={s} rx={4} fill={color} />
          <Circle cx={x + s / 2} cy={y + s / 2} r={s * 0.17} fill={c.dayOntime} />
        </G>
      );
    case 'half':
      return (
        <G>
          <Defs>
            <ClipPath id={id}>
              <Rect x={x} y={y} width={s} height={s} rx={4} />
            </ClipPath>
          </Defs>
          <Rect x={x} y={y} width={s} height={s} rx={4} fill={c.dayEmpty} />
          <Polygon points={`${x},${y} ${x + s},${y} ${x},${y + s}`} fill={color} clipPath={`url(#${id})`} />
        </G>
      );
    case 'ring':
      return <Rect x={x + 1} y={y + 1} width={s - 2} height={s - 2} rx={3} fill="none" stroke={color} strokeWidth={2} />;
  }
}

export function DayCell({ color, mark, c, size = 12 }: { color: string; mark: Mark; c: Colors; size?: number }) {
  return (
    <Svg width={size} height={size}>
      <CellShape x={0} y={0} s={size} color={color} mark={mark} c={c} id={`l${color}${mark}${size}`} />
    </Svg>
  );
}

const rr = (x: number, y: number, s: number, r: number) =>
  `M${x + r},${y}h${s - 2 * r}a${r},${r} 0 0 1 ${r},${r}v${s - 2 * r}a${r},${r} 0 0 1 ${-r},${r}h${-(s - 2 * r)}a${r},${r} 0 0 1 ${-r},${-r}v${-(s - 2 * r)}a${r},${r} 0 0 1 ${r},${-r}z`;

/**
 * The History grid as a handful of paths (one per colour and shape) instead of one element per day:
 * a year is ~370 cells, and separate SVG elements made the screen slow. Column-major, 7 rows (Mon..Sun).
 */
export const DayGrid = React.memo(function DayGrid({
  cells,
  today,
  width,
  height,
  cell: s,
  pitch,
  c,
}: {
  cells: { color: string; mark: Mark }[];
  today: number;
  width: number;
  height: number;
  cell: number;
  pitch: number;
  c: Colors;
}) {
  const fills = new Map<string, string>();
  const rings = new Map<string, string>();
  let dots = '';
  const add = (m: Map<string, string>, k: string, d: string) => m.set(k, (m.get(k) ?? '') + d);
  cells.forEach((x, i) => {
    if (i === today) return;
    const px = Math.floor(i / 7) * pitch;
    const py = (i % 7) * pitch;
    if (x.mark === 'ring') return add(rings, x.color, rr(px + 1, py + 1, s - 2, 3));
    add(fills, x.mark === 'half' ? c.dayEmpty : x.color, rr(px, py, s, 4));
    // Some owed: the top-left half in colour, corners trimmed to stay inside the rounded cell.
    if (x.mark === 'half') add(fills, `half${x.color}`, `M${px},${py + s - 1}L${px},${py + 4}Q${px},${py} ${px + 4},${py}L${px + s - 1},${py}z`);
    if (x.mark === 'dot') dots += `M${px + s / 2 - s * 0.17},${py + s / 2}a${s * 0.17},${s * 0.17} 0 1 0 ${s * 0.34},0a${s * 0.17},${s * 0.17} 0 1 0 ${-s * 0.34},0z`;
  });
  const tx = Math.floor(today / 7) * pitch;
  const ty = (today % 7) * pitch;
  return (
    <Svg width={width} height={height}>
      {[...fills].map(([k, d]) => (
        <Path key={k} d={d} fill={k.startsWith('half') ? k.slice(4) : k} />
      ))}
      {dots ? <Path d={dots} fill={c.dayOntime} /> : null}
      {[...rings].map(([k, d]) => (
        <Path key={`r${k}`} d={d} fill="none" stroke={k} strokeWidth={2} />
      ))}
      {today >= 0 ? (
        <Rect x={tx + 0.5} y={ty + 0.5} width={s - 1} height={s - 1} rx={4} fill="none" stroke={c.outline} strokeDasharray="3,2" />
      ) : null}
    </Svg>
  );
});
