import { MaterialIcons } from '@expo/vector-icons';
import React, { ReactNode, useEffect, useState } from 'react';
import {
  Modal,
  Pressable,
  ScrollView,
  StyleProp,
  StyleSheet,
  Switch,
  Text,
  TextInput,
  TextInputProps,
  TextStyle,
  View,
  ViewStyle,
} from 'react-native';
import { useSafeAreaInsets } from 'react-native-safe-area-context';
import { useColors } from './ctx';
import { FONT, RADIUS } from './theme';

export type IconName = React.ComponentProps<typeof MaterialIcons>['name'];

type Variant = 'title' | 'titleMedium' | 'titleSmall' | 'body' | 'bodyMedium' | 'small';
const SIZES: Record<Variant, TextStyle> = {
  title: { fontSize: 22, fontFamily: FONT.medium },
  titleMedium: { fontSize: 16, fontFamily: FONT.medium },
  titleSmall: { fontSize: 14, fontFamily: FONT.medium },
  body: { fontSize: 16, fontFamily: FONT.regular },
  bodyMedium: { fontSize: 14, fontFamily: FONT.regular },
  small: { fontSize: 12, fontFamily: FONT.regular },
};

export function Txt({
  v = 'body',
  muted,
  color,
  style,
  children,
  lines,
}: {
  v?: Variant;
  muted?: boolean;
  color?: string;
  style?: StyleProp<TextStyle>;
  children: ReactNode;
  lines?: number;
}) {
  const c = useColors();
  return (
    <Text
      numberOfLines={lines}
      style={[SIZES[v], { color: color ?? (muted ? c.onSurfaceVariant : c.onSurface), fontVariant: ['tabular-nums'] }, style]}
    >
      {children}
    </Text>
  );
}

export const Icon = ({ name, color, size = 24 }: { name: IconName; color?: string; size?: number }) => {
  const c = useColors();
  return <MaterialIcons name={name} size={size} color={color ?? c.onSurfaceVariant} />;
};

export function Card({ children, style }: { children: ReactNode; style?: StyleProp<ViewStyle> }) {
  const c = useColors();
  return <View style={[{ backgroundColor: c.card, borderRadius: RADIUS, overflow: 'hidden' }, style]}>{children}</View>;
}

export function Divider() {
  const c = useColors();
  return <View style={{ height: StyleSheet.hairlineWidth * 2, backgroundColor: c.outlineVariant }} />;
}

/** Children with dividers between them. */
export const divided = (rows: ReactNode[]) =>
  rows.flatMap((r, i) => (i ? [<Divider key={`d${i}`} />, r] : [r]));

export function Btn({
  label,
  onPress,
  kind = 'filled',
  disabled,
  icon,
  color,
  testID,
}: {
  label: string;
  onPress?: () => void;
  kind?: 'filled' | 'text' | 'outlined';
  disabled?: boolean;
  icon?: ReactNode;
  color?: string;
  testID?: string;
}) {
  const c = useColors();
  const off = disabled || !onPress;
  const filled = kind === 'filled';
  const fg = filled ? c.onPrimary : (color ?? c.primary);
  return (
    <Pressable
      testID={testID}
      accessibilityRole="button"
      accessibilityState={{ disabled: off }}
      disabled={off}
      onPress={onPress}
      style={({ pressed }) => ({
        minHeight: 40,
        paddingHorizontal: filled || kind === 'outlined' ? 20 : 12,
        borderRadius: RADIUS,
        flexDirection: 'row',
        alignItems: 'center',
        justifyContent: 'center',
        gap: 8,
        opacity: off ? 0.4 : pressed ? 0.8 : 1,
        backgroundColor: filled ? c.primary : 'transparent',
        borderWidth: kind === 'outlined' ? 1 : 0,
        borderColor: c.outline,
      })}
    >
      {icon}
      <Txt v="titleSmall" color={fg}>
        {label}
      </Txt>
    </Pressable>
  );
}

export function ListRow({
  icon,
  title,
  subtitle,
  onPress,
  right,
  testID,
}: {
  icon?: IconName;
  title: string;
  subtitle?: ReactNode;
  onPress?: () => void;
  right?: ReactNode;
  testID?: string;
}) {
  return (
    <Pressable
      testID={testID}
      onPress={onPress}
      disabled={!onPress}
      style={({ pressed }) => ({
        flexDirection: 'row',
        alignItems: 'center',
        gap: 16,
        paddingHorizontal: 16,
        paddingVertical: 12,
        minHeight: 56,
        opacity: pressed ? 0.7 : 1,
      })}
    >
      {icon ? <Icon name={icon} /> : null}
      <View style={{ flex: 1 }}>
        <Txt>{title}</Txt>
        {typeof subtitle === 'string' ? <Txt v="bodyMedium" muted>{subtitle}</Txt> : subtitle}
      </View>
      {right}
    </Pressable>
  );
}

export function SwitchRow({
  title,
  subtitle,
  value,
  onChange,
  icon,
}: {
  title: string;
  subtitle?: string;
  value: boolean;
  onChange: (v: boolean) => void;
  icon?: IconName;
}) {
  const c = useColors();
  return (
    <ListRow
      icon={icon}
      title={title}
      subtitle={subtitle}
      onPress={() => onChange(!value)}
      right={
        <Switch
          value={value}
          onValueChange={onChange}
          trackColor={{ true: c.primary, false: c.skyIdle }}
          thumbColor={c.card}
          accessibilityLabel={title}
        />
      }
    />
  );
}

/** Segmented choice; `value` undefined = nothing chosen yet. */
export function Segmented<T extends string | number | boolean>({
  options,
  value,
  onChange,
}: {
  options: [T, string][];
  value: T | undefined;
  onChange: (v: T) => void;
}) {
  const c = useColors();
  return (
    <View style={{ flexDirection: 'row', borderWidth: 1, borderColor: c.outline, borderRadius: RADIUS, overflow: 'hidden' }}>
      {options.map(([v, label], i) => {
        const on = v === value;
        return (
          <Pressable
            key={String(v)}
            accessibilityRole="radio"
            accessibilityState={{ selected: on }}
            onPress={() => onChange(v)}
            style={{
              flex: 1,
              minHeight: 40,
              paddingHorizontal: 8,
              justifyContent: 'center',
              alignItems: 'center',
              backgroundColor: on ? c.secondaryContainer : 'transparent',
              borderLeftWidth: i ? 1 : 0,
              borderColor: c.outline,
            }}
          >
            <Txt v="titleSmall" color={on ? c.onSecondaryContainer : c.onSurface} style={{ textAlign: 'center' }}>
              {label}
            </Txt>
          </Pressable>
        );
      })}
    </View>
  );
}

export function Field({ label, ...p }: TextInputProps & { label: string }) {
  const c = useColors();
  return (
    <View style={{ marginBottom: 12 }}>
      <Txt v="small" muted style={{ marginBottom: 4 }}>
        {label}
      </Txt>
      <TextInput
        accessibilityLabel={label}
        placeholderTextColor={c.onSurfaceVariant}
        {...p}
        style={{
          borderWidth: 1,
          borderColor: c.outline,
          borderRadius: RADIUS,
          paddingHorizontal: 12,
          minHeight: 48,
          color: c.onSurface,
          fontFamily: FONT.regular,
          fontSize: 16,
        }}
      />
    </View>
  );
}

/** Bottom sheet: a modal sliding up with a scrim; tap outside or back closes. */
export function Sheet({ open, onClose, children }: { open: boolean; onClose: () => void; children: ReactNode }) {
  const c = useColors();
  const insets = useSafeAreaInsets();
  return (
    <Modal visible={open} transparent animationType="slide" onRequestClose={onClose} statusBarTranslucent>
      <Pressable style={{ flex: 1, backgroundColor: c.scrim }} onPress={onClose} accessibilityLabel="close" />
      <View
        style={{
          backgroundColor: c.surface,
          borderTopLeftRadius: 12,
          borderTopRightRadius: 12,
          maxHeight: '90%',
          paddingBottom: insets.bottom,
        }}
      >
        <View style={{ alignSelf: 'center', width: 32, height: 4, borderRadius: 2, backgroundColor: c.outline, marginVertical: 12 }} />
        <ScrollView keyboardShouldPersistTaps="handled" contentContainerStyle={{ paddingHorizontal: 16, paddingBottom: 16 }}>
          {children}
        </ScrollView>
      </View>
    </Modal>
  );
}

/** Pick one of options in a sheet. */
export function Picker<T>({
  open,
  onClose,
  title,
  options,
  value,
  onPick,
}: {
  open: boolean;
  onClose: () => void;
  title?: string;
  options: [T, string][];
  value?: T;
  onPick: (v: T) => void;
}) {
  const c = useColors();
  return (
    <Sheet open={open} onClose={onClose}>
      {title ? <Txt v="titleMedium" style={{ marginBottom: 8 }}>{title}</Txt> : null}
      {options.map(([v, label]) => (
        <ListRow
          key={String(v)}
          title={label}
          onPress={() => {
            onClose();
            onPick(v);
          }}
          right={v === value ? <Icon name="check" color={c.primary} /> : null}
        />
      ))}
    </Sheet>
  );
}

/** Confirm dialog. */
export function Confirm({
  open,
  title,
  body,
  ok,
  cancel,
  danger,
  onAnswer,
}: {
  open: boolean;
  title: string;
  body: ReactNode;
  ok: string;
  cancel: string;
  danger?: boolean;
  onAnswer: (yes: boolean) => void;
}) {
  const c = useColors();
  return (
    <Modal visible={open} transparent animationType="fade" onRequestClose={() => onAnswer(false)}>
      <View style={{ flex: 1, backgroundColor: c.scrim, justifyContent: 'center', padding: 32 }}>
        <View style={{ backgroundColor: c.card, borderRadius: 12, padding: 24, gap: 12 }}>
          <Txt v="title">{title}</Txt>
          {typeof body === 'string' ? <Txt v="bodyMedium" muted>{body}</Txt> : body}
          <View style={{ flexDirection: 'row', justifyContent: 'flex-end', gap: 8 }}>
            <Btn kind="text" label={cancel} onPress={() => onAnswer(false)} />
            <Btn kind="text" label={ok} color={danger ? c.error : undefined} onPress={() => onAnswer(true)} />
          </View>
        </View>
      </View>
    </Modal>
  );
}

type Toast = { text: string; action?: { label: string; run: () => void } } | null;
let showToast: (t: Toast) => void = () => {};
/** Show a short message (with an optional action) at the bottom. */
export const toast = (text: string, action?: { label: string; run: () => void }) => showToast({ text, action });

export function ToastHost() {
  const c = useColors();
  const [t, setT] = useState<Toast>(null);
  useEffect(() => {
    showToast = setT;
  }, []);
  useEffect(() => {
    if (!t) return;
    const id = setTimeout(() => setT(null), 4000);
    return () => clearTimeout(id);
  }, [t]);
  if (!t) return null;
  return (
    <View
      accessibilityLiveRegion="polite"
      style={{
        position: 'absolute',
        left: 16,
        right: 16,
        bottom: 96,
        backgroundColor: c.inverseSurface,
        borderRadius: RADIUS,
        paddingLeft: 16,
        paddingRight: 8,
        minHeight: 48,
        flexDirection: 'row',
        alignItems: 'center',
      }}
    >
      <Txt v="bodyMedium" color={c.onInverseSurface} style={{ flex: 1, paddingVertical: 12 }}>
        {t.text}
      </Txt>
      {t.action ? (
        <Btn
          kind="text"
          label={t.action.label}
          color={c.inversePrimary}
          onPress={() => {
            t.action!.run();
            setT(null);
          }}
        />
      ) : null}
    </View>
  );
}
