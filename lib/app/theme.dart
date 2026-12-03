import 'package:flutter/material.dart';

/// Harmonia's colour palette: deep ink, warm gold accent, violet secondary.
abstract final class HarmoniaColors {
  static const Color ink = Color(0xFF0B0B10);
  static const Color surface = Color(0xFF141319);
  static const Color surfaceHigh = Color(0xFF1C1A23);
  static const Color accent = Color(0xFFE9B872);
  static const Color violet = Color(0xFF8C6BFF);
  static const Color textMuted = Color(0xFF9C97A8);
}

ThemeData buildHarmoniaTheme() {
  final ColorScheme scheme =
      ColorScheme.fromSeed(
        seedColor: HarmoniaColors.violet,
        brightness: Brightness.dark,
      ).copyWith(
        primary: HarmoniaColors.accent,
        onPrimary: HarmoniaColors.ink,
        secondary: HarmoniaColors.violet,
        surface: HarmoniaColors.ink,
        surfaceContainerHighest: HarmoniaColors.surfaceHigh,
        onSurface: Colors.white,
        onSurfaceVariant: HarmoniaColors.textMuted,
      );

  final TextTheme text = ThemeData.dark().textTheme.apply(
    bodyColor: Colors.white,
    displayColor: Colors.white,
  );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: HarmoniaColors.ink,
    textTheme: text,
    // iOS-style feedback: a soft highlight instead of Material ripples.
    splashFactory: NoSplash.splashFactory,
    highlightColor: Colors.white.withValues(alpha: 0.06),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: <TargetPlatform, PageTransitionsBuilder>{
        TargetPlatform.android: CupertinoPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux: CupertinoPageTransitionsBuilder(),
      },
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(
        color: Colors.white,
        fontSize: 22,
        fontWeight: FontWeight.w600,
        letterSpacing: -0.2,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 64,
      backgroundColor: HarmoniaColors.ink,
      surfaceTintColor: Colors.transparent,
      indicatorColor: HarmoniaColors.accent.withValues(alpha: 0.16),
      elevation: 0,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      iconTheme: WidgetStateProperty.resolveWith<IconThemeData>((
        Set<WidgetState> states,
      ) {
        final bool selected = states.contains(WidgetState.selected);
        return IconThemeData(
          size: 24,
          color: selected ? HarmoniaColors.accent : HarmoniaColors.textMuted,
        );
      }),
      labelTextStyle: WidgetStateProperty.resolveWith<TextStyle>((
        Set<WidgetState> states,
      ) {
        final bool selected = states.contains(WidgetState.selected);
        return TextStyle(
          fontSize: 11,
          fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
          color: selected ? HarmoniaColors.accent : HarmoniaColors.textMuted,
        );
      }),
    ),
    dividerTheme: const DividerThemeData(
      color: Color(0xFF232028),
      thickness: 1,
      space: 1,
    ),
    snackBarTheme: const SnackBarThemeData(
      backgroundColor: HarmoniaColors.surfaceHigh,
      contentTextStyle: TextStyle(color: Colors.white),
      behavior: SnackBarBehavior.floating,
    ),
    listTileTheme: const ListTileThemeData(
      iconColor: HarmoniaColors.textMuted,
      textColor: Colors.white,
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: HarmoniaColors.accent,
      thumbColor: HarmoniaColors.accent,
      inactiveTrackColor: Color(0xFF2A2731),
      trackHeight: 3,
    ),
  );
}
