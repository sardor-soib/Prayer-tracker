import React from 'react';
import { FlexWidget, TextWidget, requestWidgetUpdate, type WidgetTaskHandlerProps } from 'react-native-android-widget';
import type { Env } from '../app/env';
import { hm } from '../app/time';
import { applyTap, Cell, WidgetModel, widgetModel } from './widgetData';

export const WIDGET_NAMES = ['Ada', 'Qada', 'Combined'] as const;
type Name = (typeof WIDGET_NAMES)[number];

type Color = `#${string}` | `rgba(${number}, ${number}, ${number}, ${number})`;
type Pal = Record<'bg' | 'off' | 'on' | 'text' | 'onText' | 'muted', Color>;

// The 1.x widget colours; the background is slightly see-through, as it was.
const PALETTE = {
  light: { bg: 'rgba(255, 255, 255, 0.88)', off: '#DAE3DF', on: '#0F7A63', text: '#15201C', onText: '#FFFFFF', muted: '#56625D' },
  dark: { bg: 'rgba(22, 32, 28, 0.88)', off: '#27332E', on: '#5ED3B5', text: '#E4EEEA', onText: '#00382C', muted: '#9DB0A8' },
} satisfies Record<string, Pal>;

const MARGIN = 2; // around each cell
const PAD = 6; // widget padding

/** Cell height in dp, as in 1.x: square by width, capped so `rows` rows fit under `chrome` dp of text. */
const side = (w: number, h: number, n: number, rows: number, chrome: number) =>
  Math.max(24, Math.floor(Math.min((w - 2 * PAD) / Math.max(n, 1), h > 0 ? (h - chrome) / rows : Infinity)) - 2 * MARGIN);

function Cellv({ c, size, p, action, day }: { c: Cell; size: number; p: Pal; action: string; day: string }) {
  const fg = c.done ? p.onText : p.text;
  const font = Math.max(9, Math.min(14, size / 3.6));
  return (
    <FlexWidget
      clickAction={action}
      clickActionData={{ item: c.id, day }}
      accessibilityLabel={c.name}
      style={{
        flex: 1,
        height: size,
        margin: MARGIN,
        backgroundColor: c.done ? p.on : p.off,
        borderRadius: 4,
        borderWidth: c.current && !c.done ? 2 : 0,
        borderColor: p.on,
        alignItems: 'center',
        justifyContent: 'center',
      }}
    >
      <TextWidget text={c.name} maxLines={1} style={{ fontSize: font, color: fg, fontWeight: '500' }} />
      {c.time ? <TextWidget text={c.time} maxLines={1} style={{ fontSize: font, color: fg }} /> : null}
    </FlexWidget>
  );
}

function Row({ cells, size, p, action, day }: { cells: Cell[]; size: number; p: Pal; action: string; day: string }) {
  return (
    <FlexWidget style={{ flexDirection: 'row', width: 'match_parent' }}>
      {cells.map((c) => (
        <Cellv key={c.id} c={c} size={size} p={p} action={action} day={day} />
      ))}
    </FlexWidget>
  );
}

function Body({ name, m, w, h, p }: { name: Name; m: WidgetModel | null; w: number; h: number; p: Pal }) {
  // A tap anywhere outside a button opens the app.
  const root = {
    width: 'match_parent' as const,
    height: 'match_parent' as const,
    backgroundColor: p.bg,
    borderRadius: 16,
    padding: PAD,
    justifyContent: 'center' as const,
  };
  if (!m) {
    // Before setup or on error.
    return (
      <FlexWidget clickAction="OPEN_APP" style={{ ...root, alignItems: 'center' }}>
        <TextWidget text="☾ ✓" style={{ fontSize: 24, color: p.on }} />
      </FlexWidget>
    );
  }
  const header = (
    <FlexWidget style={{ flexDirection: 'row', width: 'match_parent', paddingHorizontal: 2, paddingBottom: 2 }}>
      <TextWidget text={m.date} maxLines={1} style={{ fontSize: 14, color: p.text, fontWeight: '500' }} />
      <FlexWidget style={{ flex: 1 }} />
      {m.next ? <TextWidget text={m.next.name} style={{ fontSize: 14, color: p.muted }} /> : null}
      {m.next ? <TextWidget text={` ${m.next.time}`} style={{ fontSize: 14, color: p.on, fontWeight: '500' }} /> : null}
    </FlexWidget>
  );
  const qadaTitle = (
    <TextWidget text={m.qadaTitle} maxLines={1} style={{ fontSize: 14, color: p.text, fontWeight: '500', paddingHorizontal: 2, paddingBottom: 2 }} />
  );
  const one = (cells: Cell[]) => side(w, h, cells.length, 1, 34);
  const two = (cells: Cell[]) => side(w, h, cells.length, 2, 65);
  return (
    <FlexWidget clickAction="OPEN_APP" style={root}>
      {name !== 'Qada' ? header : null}
      {name !== 'Qada' ? (
        <Row cells={m.ada} size={name === 'Ada' ? one(m.ada) : two(m.ada)} p={p} action="TICK" day={m.day} />
      ) : null}
      {name !== 'Ada' ? qadaTitle : null}
      {name !== 'Ada' ? (
        <Row cells={m.qada} size={name === 'Qada' ? one(m.qada) : two(m.qada)} p={p} action="FILL" day={m.day} />
      ) : null}
    </FlexWidget>
  );
}

async function model(env: Env): Promise<WidgetModel | null> {
  if (!env.settings.setupDone) return null;
  try {
    return await widgetModel(env.prayer, env.t, env.clock(), hm);
  } catch (e) {
    console.warn('widget model failed', (e as Error)?.name);
    return null;
  }
}

const render = (name: Name, m: WidgetModel | null, w: number, h: number) => ({
  light: <Body name={name} m={m} w={w} h={h} p={PALETTE.light} />,
  dark: <Body name={name} m={m} w={w} h={h} p={PALETTE.dark} />,
});

/** Pushes fresh data to every placed widget. Never throws. */
export async function syncWidgets(env: Env) {
  const m = await model(env);
  for (const name of WIDGET_NAMES) {
    try {
      await requestWidgetUpdate({ widgetName: name, renderWidget: (i) => render(name, m, i.width, i.height) });
    } catch {
      // no widget module (tests, iOS) or none placed
    }
  }
}

/** Headless entry: renders on add/update/resize, applies taps, then re-renders every widget. */
export async function widgetTaskHandler(props: WidgetTaskHandlerProps) {
  const { openEnv } = await import('../app/env');
  const env = await openEnv();
  const name = props.widgetInfo.widgetName as Name;
  if (props.widgetAction === 'WIDGET_DELETED') return;
  // The periodic update is the only wake-up without opening the app: close days and keep reminders scheduled.
  if (props.widgetAction === 'WIDGET_UPDATE') await env.run();
  if (props.widgetAction === 'WIDGET_CLICK' && props.clickAction && props.clickActionData) {
    const { item, day } = props.clickActionData as { item: string; day: string };
    try {
      if (await applyTap(env.prayer, props.clickAction, item, day, env.clock())) env.bump();
    } catch (e) {
      console.warn('widget tap failed', (e as Error)?.name);
    }
  }
  props.renderWidget(render(name, await model(env), props.widgetInfo.width, props.widgetInfo.height));
  if (props.widgetAction === 'WIDGET_CLICK') void syncWidgets(env); // the other widget kinds follow
}
