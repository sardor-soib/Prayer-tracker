import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// "Emerald, sharp" design tokens (design-system/styles.css). The only place raw colours live.
const kRadius = 4.0;
const kTabular = [FontFeature.tabularFigures()];

/// Rubik's OFL text on Flutter's licence page (PLAN-008 D14). Call once from main().
void addFontLicense() => LicenseRegistry.addLicense(() async* {
  yield LicenseEntryWithLineBreaks(['Rubik'], await rootBundle.loadString('assets/fonts/OFL.txt'));
});

ThemeData appTheme(Brightness b) {
  final cs = b == Brightness.light ? _light : _dark;
  return ThemeData(
    useMaterial3: true,
    colorScheme: cs,
    fontFamily: 'Rubik',
    scaffoldBackgroundColor: cs.surface,
    extensions: [b == Brightness.light ? AppColors.light : AppColors.dark],
    cardTheme: CardThemeData(
      elevation: 0,
      color: cs.surfaceContainerLowest,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: cs.surfaceContainerLowest,
      indicatorColor: cs.secondaryContainer,
      indicatorShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
      height: 80,
    ),
    dividerTheme: DividerThemeData(color: cs.outlineVariant, thickness: 1, space: 1),
    textTheme: const TextTheme(titleLarge: TextStyle(fontWeight: FontWeight.w500)),
  );
}

const _light = ColorScheme(
  brightness: Brightness.light,
  primary: Color(0xFF0F7A63),
  onPrimary: Color(0xFFFFFFFF),
  primaryContainer: Color(0xFFCDEDE3),
  onPrimaryContainer: Color(0xFF04382C),
  secondary: Color(0xFF4F625B),
  onSecondary: Color(0xFFFFFFFF),
  secondaryContainer: Color(0xFFD3EFE6),
  onSecondaryContainer: Color(0xFF06372C),
  tertiary: Color(0xFF9E3F5C),
  onTertiary: Color(0xFFFFFFFF),
  tertiaryContainer: Color(0xFFF8E1E8),
  onTertiaryContainer: Color(0xFF3E1020),
  error: Color(0xFFB3261E),
  onError: Color(0xFFFFFFFF),
  errorContainer: Color(0xFFF9DEDC),
  onErrorContainer: Color(0xFF410E0B),
  surface: Color(0xFFEEF3F1),
  onSurface: Color(0xFF15201C),
  onSurfaceVariant: Color(0xFF56625D),
  surfaceContainerLowest: Color(0xFFFFFFFF),
  surfaceContainerLow: Color(0xFFF5F8F7),
  surfaceContainer: Color(0xFFE7EEEB),
  surfaceContainerHigh: Color(0xFFE1E9E5),
  surfaceContainerHighest: Color(0xFFDAE3DF),
  outline: Color(0xFF7F8C87),
  outlineVariant: Color(0xFFE3EAE6),
  inverseSurface: Color(0xFF26322E),
  onInverseSurface: Color(0xFFEAF2EE),
  inversePrimary: Color(0xFF5ED3B5),
  scrim: Color(0xFF000000),
  shadow: Color(0xFF0B0F1A),
);

// scrim/shadow are not overridden in the dark token block, so they keep the :root values.
const _dark = ColorScheme(
  brightness: Brightness.dark,
  primary: Color(0xFF5ED3B5),
  onPrimary: Color(0xFF00382C),
  primaryContainer: Color(0xFF0F5A48),
  onPrimaryContainer: Color(0xFFC8F2E4),
  secondary: Color(0xFFB3CCC3),
  onSecondary: Color(0xFF1F3530),
  secondaryContainer: Color(0xFF1F4A3E),
  onSecondaryContainer: Color(0xFFC8F2E4),
  tertiary: Color(0xFFE59AB2),
  onTertiary: Color(0xFF4A1529),
  tertiaryContainer: Color(0xFF6E2A42),
  onTertiaryContainer: Color(0xFFFBDCE6),
  error: Color(0xFFF2B8B5),
  onError: Color(0xFF601410),
  errorContainer: Color(0xFF8C1D18),
  onErrorContainer: Color(0xFFF9DEDC),
  surface: Color(0xFF0E1513),
  onSurface: Color(0xFFE4EEEA),
  onSurfaceVariant: Color(0xFF9DB0A8),
  surfaceContainerLowest: Color(0xFF16201C),
  surfaceContainerLow: Color(0xFF121A17),
  surfaceContainer: Color(0xFF1A2420),
  surfaceContainerHigh: Color(0xFF202B27),
  surfaceContainerHighest: Color(0xFF27332E),
  outline: Color(0xFF6F7F79),
  outlineVariant: Color(0xFF1E2A26),
  inverseSurface: Color(0xFFE4EEEA),
  onInverseSurface: Color(0xFF26322E),
  inversePrimary: Color(0xFF0F7A63),
  scrim: Color(0xFF000000),
  shadow: Color(0xFF0B0F1A),
);

/// Sky (prayer strip) and history day colours that ColorScheme has no role for.
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.skyFajr,
    required this.skyDhuhr,
    required this.skyAsr,
    required this.skyMaghrib,
    required this.skyNight,
    required this.skyIdle,
    required this.dayOntime,
    required this.dayMadeup,
    required this.daySome,
    required this.dayNone,
    required this.dayMenstrual,
    required this.dayEmpty,
  });
  final Color skyFajr, skyDhuhr, skyAsr, skyMaghrib, skyNight, skyIdle;
  final Color dayOntime, dayMadeup, daySome, dayNone, dayMenstrual, dayEmpty;

  static const light = AppColors(
    skyFajr: Color(0xFF6F7FB8),
    skyDhuhr: Color(0xFF3F93B8),
    skyAsr: Color(0xFFC98F2E),
    skyMaghrib: Color(0xFFB9506E),
    skyNight: Color(0xFF2F3A6B),
    skyIdle: Color(0xFFCBD6D1),
    dayOntime: Color(0xFF2979FF),
    dayMadeup: Color(0xFF00E676),
    daySome: Color(0xFFFFEA00),
    dayNone: Color(0xFFFF1744),
    dayMenstrual: Color(0xFF5F6B7A),
    dayEmpty: Color(0xFFDAE3DF),
  );

  static const dark = AppColors(
    skyFajr: Color(0xFF8C9BDB),
    skyDhuhr: Color(0xFF5FB2D6),
    skyAsr: Color(0xFFE0A84A),
    skyMaghrib: Color(0xFFD9738F),
    skyNight: Color(0xFF9AA6F0),
    skyIdle: Color(0xFF33433D),
    dayOntime: Color(0xFF2979FF),
    dayMadeup: Color(0xFF00E676),
    daySome: Color(0xFFFFEA00),
    dayNone: Color(0xFFFF1744),
    dayMenstrual: Color(0xFF5F6B7A),
    dayEmpty: Color(0xFF27332E),
  );

  static AppColors of(BuildContext c) => Theme.of(c).extension<AppColors>()!;

  @override
  AppColors copyWith() => this;

  // shortcut: no colour tween on theme switch; lerp per field if animated theme changes are wanted.
  @override
  AppColors lerp(ThemeExtension<AppColors>? other, double t) => t < .5 ? this : other as AppColors;
}
