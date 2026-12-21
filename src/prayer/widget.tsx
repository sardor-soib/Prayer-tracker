import React from 'react';
import { FlexWidget, TextWidget, requestWidgetUpdate, type WidgetTaskHandlerProps } from 'react-native-android-widget';
import type { Env } from '../app/env';
import { hm } from '../app/time';
import { applyTap, Cell, WidgetModel, widgetModel } from './widgetData';

export const WIDGET_NAMES = ['Ada', 'Qada', 'Combined'] as const;
type Name = (typeof WIDGET_NAMES)[number];

type Hex = `#${string}`;
type Pal = Record<'bg' | 'off' | 'on' | 'cur' | 'text' | 'onText' | 'muted' | 'line', Hex>;

const PALETTE = {
  light: { bg: '#EEF3F1', off: '#FFFFFF', on: '#0F7A63', cur: '#D3EFE6', text: '#15201C', onText: '#FFFFFF', muted: '#56625D', line: '#DAE3DF' },
  dark: { bg: '#0E1513', off: '#16201C', on: '#5ED3B5', cur: '#1F4A3E', text: '#E4EEEA', onText: '#00382C', muted: '#9DB0A8', line: '#27332E' },
} satisfies Record<string, Pal>;

const GAP = 4;

/** Square side for n cells in a row, capped so `rows` rows fit; at least 24dp. */
const side = (w: number, h: number, n: number, rows: number, chrome: number) =>
  Math.max(24, Math.floor(Math.min((w - 16) / Math.max(n, 1), (h - chrome) / rows)) - GAP);

function Square({ c, size, p, action, day }: { c: Cell; size: number; p: Pal; action: string; day: string }) {
  const bg = c.done ? p.on : c.current ? p.cur : p.off;
  const fg = c.done ? p.onText : p.text;
  return (
    <FlexWidget
      clickAction={action}
      clickActionData={{ item: c.id, day }}
      accessibilityLabel={c.name}
      style={{
        width: size,
        height: size,
        marginHorizontal: GAP / 2,
        backgroundColor: bg,
        borderRadius: 6,
        borderWidth: c.current && !c.done ? 1 : 0,
        borderColor: p.on,
        alignItems: 'center',
        justifyContent: 'center',
      }}
    >
      <TextWidget text={c.name} maxLines={1} style={{ fontSize: Math.min(13, size / 4), color: fg, fontWeight: '500' }} />
      {c.time ? <TextWidget text={c.time} maxLines={1} style={{ fontSize: Math.min(11, size / 5), color: fg }} /> : null}
    </FlexWidget>
  );
}

function Row({ cells, size, p, action, day }: { cells: Cell[]; size: number; p: Pal; action: string; day: string }) {
  return (
    <FlexWidget style={{ flexDirection: 'row', justifyContent: 'center', width: 'match_parent', marginTop: GAP }}>
      {cells.map((c) => (
        <Square key={c.id} c={c} size={size} p={p} action={action} day={day} />
      ))}
    </FlexWidget>
  );
}

function Body({ name, m, w, h, p }: { name: Name; m: WidgetModel | null; w: number; h: number; p: Pal }) {
  const root = {
    width: 'match_parent' as const,
    height: 'match_parent' as const,
    backgroundColor: p.bg,
    borderRadius: 16,
    padding: 8,
    justifyContent: 'center' as const,
  };
  if (!m) {
    // Before setup or on error: a tap opens the app.
    return (
      <FlexWidget clickAction="OPEN_APP" style={{ ...root, alignItems: 'center' }}>
        <TextWidget text="☾ ✓" style={{ fontSize: 24, color: p.on }} />
      </FlexWidget>
    );
  }
  const header = (
    <FlexWidget clickAction="OPEN_APP" style={{ flexDirection: 'row', width: 'match_parent', paddingHorizontal: 4 }}>
      <TextWidget text={m.date} maxLines={1} style={{ fontSize: 13, color: p.text, fontWeight: '500' }} />
      <FlexWidget style={{ flex: 1 }} />
      {m.next ? <TextWidget text={`${m.next.name} ${m.next.time}`} style={{ fontSize: 13, color: p.muted }} /> : null}
    </FlexWidget>
  );
  const qadaTitle = (
    <TextWidget text={m.qadaTitle} style={{ fontSize: 12, color: p.muted, marginTop: 6, marginLeft: 4 }} />
  );
  if (name === 'Ada') {
    return (
      <FlexWidget style={root}>
        {header}
        <Row cells={m.ada} size={side(w, h, m.ada.length, 1, 30)} p={p} action="TICK" day={m.day} />
      </FlexWidget>
    );
  }
  if (name === 'Qada') {
    return (
      <FlexWidget style={root}>
        {qadaTitle}
        <Row cells={m.qada} size={side(w, h, m.qada.length, 1, 30)} p={p} action="FILL" day={m.day} />
      </FlexWidget>
    );
  }
  const s = Math.min(side(w, h, m.ada.length, 2, 60), side(w, h, m.qada.length, 2, 60));
  return (
    <FlexWidget style={root}>
      {header}
      <Row cells={m.ada} size={s} p={p} action="TICK" day={m.day} />
      {qadaTitle}
      <Row cells={m.qada} size={s} p={p} action="FILL" day={m.day} />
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
