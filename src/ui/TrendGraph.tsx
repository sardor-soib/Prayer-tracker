import React, { useState } from 'react';
import { View } from 'react-native';
import Svg, { Circle, Line as SvgLine, Path } from 'react-native-svg';
import { Line, linearTrend } from '../core/history';
import { useColors } from './ctx';
import { Txt } from './kit';

const H = 96;

/**
 * Weekly shares (0-100%) as one line per series (ada, qada, qiyam), each with a dashed least-squares trend line.
 * null weeks break a line; a lone week still shows as a dot.
 */
export function TrendGraph({ lines, colors, labels, note }: { lines: Line[]; colors: Record<Line['key'], string>; labels: Record<Line['key'], string>; note: string }) {
  const c = useColors();
  const [w, setW] = useState(0);
  const n = Math.max(0, ...lines.map((l) => l.series.length));
  const dx = n > 1 ? w / (n - 1) : 0;
  const y = (v: number) => 2 + (H - 4) * (1 - Math.min(100, Math.max(0, v)) / 100);
  return (
    <View>
      <View onLayout={(e) => setW(e.nativeEvent.layout.width)} style={{ height: H }}>
        {w > 0 ? (
          <Svg width={w} height={H}>
            {[0, 50, 100].map((g) => (
              <SvgLine key={g} x1={0} x2={w} y1={y(g)} y2={y(g)} stroke={c.outlineVariant} strokeWidth={1} />
            ))}
            {lines.map((l) => {
              let d = '';
              let pen = false;
              const dots: number[] = [];
              l.series.forEach((v, i) => {
                if (v == null) return void (pen = false);
                const isolated = !pen && l.series[i + 1] == null;
                if (isolated) dots.push(i);
                d += `${pen ? 'L' : 'M'}${i * dx},${y(v)} `;
                pen = true;
              });
              const tr = linearTrend(l.series);
              return (
                <React.Fragment key={l.key}>
                  {d ? <Path d={d} stroke={colors[l.key]} strokeWidth={2} fill="none" strokeLinejoin="round" /> : null}
                  {dots.map((i) => (
                    <Circle key={i} cx={i * dx} cy={y(l.series[i]!)} r={2.5} fill={colors[l.key]} />
                  ))}
                  {tr && n > 1 ? (
                    <SvgLine
                      x1={0}
                      y1={y(tr.a)}
                      x2={w}
                      y2={y(tr.a + tr.b * (n - 1))}
                      stroke={colors[l.key]}
                      strokeWidth={1.5}
                      strokeDasharray="5,4"
                      opacity={0.7}
                    />
                  ) : null}
                </React.Fragment>
              );
            })}
          </Svg>
        ) : null}
      </View>
      <View style={{ flexDirection: 'row', flexWrap: 'wrap', columnGap: 16, rowGap: 6, marginTop: 10 }}>
        {lines.map((l) => (
          <View key={l.key} style={{ flexDirection: 'row', alignItems: 'center', gap: 6 }}>
            <View style={{ width: 16, height: 3, borderRadius: 2, backgroundColor: colors[l.key] }} />
            <Txt v="small">{labels[l.key]}</Txt>
          </View>
        ))}
        {lines.length ? (
          <View style={{ flexDirection: 'row', alignItems: 'center', gap: 6 }}>
            <Svg width={16} height={3}>
              <SvgLine x1={0} x2={16} y1={1.5} y2={1.5} stroke={c.onSurfaceVariant} strokeWidth={1.5} strokeDasharray="4,3" />
            </Svg>
            <Txt v="small" muted>{note}</Txt>
          </View>
        ) : null}
      </View>
    </View>
  );
}
