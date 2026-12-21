export const BOX_STATES = ['ada', 'qada', 'owed', 'menstrual', 'open'] as const;
export type BoxState = (typeof BOX_STATES)[number];

export interface Box {
  module: string;
  item: string;
  date: string;
  state: BoxState;
  generated?: boolean;
}

export const box = (module: string, item: string, date: string, state: BoxState, generated = false): Box => ({
  module,
  item,
  date,
  state,
  generated,
});
