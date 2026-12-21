/** "Emerald, sharp" design tokens (ported from the Flutter theme). The only place raw colours live. */
export const RADIUS = 4;

const light = {
  primary: '#0F7A63',
  onPrimary: '#FFFFFF',
  secondaryContainer: '#D3EFE6',
  onSecondaryContainer: '#06372C',
  error: '#B3261E',
  surface: '#EEF3F1',
  onSurface: '#15201C',
  onSurfaceVariant: '#56625D',
  card: '#FFFFFF',
  outline: '#7F8C87',
  outlineVariant: '#E3EAE6',
  inverseSurface: '#26322E',
  onInverseSurface: '#EAF2EE',
  inversePrimary: '#5ED3B5',
  scrim: 'rgba(0,0,0,0.4)',
  skyFajr: '#6F7FB8',
  skyDhuhr: '#3F93B8',
  skyAsr: '#C98F2E',
  skyMaghrib: '#B9506E',
  skyNight: '#2F3A6B',
  skyIdle: '#CBD6D1',
  dayOntime: '#0F7A63',
  dayMadeup: '#5ED3B5',
  daySome: '#D9A23A',
  dayNone: '#C2557A',
  dayMenstrual: '#8A95A0',
  dayEmpty: '#DAE3DF',
  lineAda: '#0F7A63',
  lineQada: '#D9A23A',
  lineQiyam: '#6F7FB8',
};

export type Colors = typeof light;

const dark: Colors = {
  ...light,
  primary: '#5ED3B5',
  onPrimary: '#00382C',
  secondaryContainer: '#1F4A3E',
  onSecondaryContainer: '#C8F2E4',
  error: '#F2B8B5',
  surface: '#0E1513',
  onSurface: '#E4EEEA',
  onSurfaceVariant: '#9DB0A8',
  card: '#16201C',
  outline: '#6F7F79',
  outlineVariant: '#1E2A26',
  inverseSurface: '#E4EEEA',
  onInverseSurface: '#26322E',
  inversePrimary: '#0F7A63',
  skyFajr: '#8C9BDB',
  skyDhuhr: '#5FB2D6',
  skyAsr: '#E0A84A',
  skyMaghrib: '#D9738F',
  skyNight: '#9AA6F0',
  skyIdle: '#33433D',
  dayEmpty: '#27332E',
  lineAda: '#5ED3B5',
  lineQada: '#E0A84A',
  lineQiyam: '#9AA6F0',
};

export const palettes = { light, dark };
export const FONT = { regular: 'Rubik-Regular', medium: 'Rubik-Medium', semibold: 'Rubik-SemiBold' };
