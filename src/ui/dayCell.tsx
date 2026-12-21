import React from 'react';
import Svg, { Circle, ClipPath, Defs, G, Polygon, Rect } from 'react-native-svg';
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
