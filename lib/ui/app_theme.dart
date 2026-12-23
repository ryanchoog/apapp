import 'package:flutter/material.dart';

/// The app's colours (calm teal, with amber for warnings and coral for
/// overdue). Every screen reads its colours from the theme, so changing a
/// value here restyles the whole app in both light and dark mode.
ThemeData buildAppTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;

  final base = ColorScheme.fromSeed(
    seedColor: const Color(0xFF0F766E),
    brightness: brightness,
  );

  final scheme = dark
      ? base.copyWith(
          primary: const Color(0xFF2DD4BF),
          onPrimary: const Color(0xFF042F2E),
          primaryContainer: const Color(0xFF134E4A),
          onPrimaryContainer: const Color(0xFFCCFBF1),
          tertiary: const Color(0xFFFBBF24),
          onTertiary: const Color(0xFF422006),
          error: const Color(0xFFFB7185),
          onError: const Color(0xFF4C0519),
          surface: const Color(0xFF0F172A),
          onSurface: const Color(0xFFF1F5F9),
          onSurfaceVariant: const Color(0xFF94A3B8),
          outline: const Color(0xFF64748B),
          outlineVariant: const Color(0xFF334155),
          surfaceContainerLowest: const Color(0xFF0B1220),
          surfaceContainerLow: const Color(0xFF1E293B), // cards
          surfaceContainer: const Color(0xFF1E293B), // navigation bar
          surfaceContainerHigh: const Color(0xFF273449), // dialogs
          surfaceContainerHighest: const Color(0xFF334155), // progress tracks
        )
      : base.copyWith(
          primary: const Color(0xFF0F766E),
          onPrimary: const Color(0xFFFFFFFF),
          primaryContainer: const Color(0xFFCCFBF1),
          onPrimaryContainer: const Color(0xFF134E4A),
          // A dark amber, so amber text stays readable on a light background.
          tertiary: const Color(0xFFB45309),
          onTertiary: const Color(0xFFFFFFFF),
          error: const Color(0xFFE11D48),
          onError: const Color(0xFFFFFFFF),
          surface: const Color(0xFFF8FAFC),
          onSurface: const Color(0xFF0F172A),
          onSurfaceVariant: const Color(0xFF475569),
          outline: const Color(0xFF94A3B8),
          outlineVariant: const Color(0xFFE2E8F0),
          surfaceContainerLowest: const Color(0xFFFFFFFF),
          surfaceContainerLow: const Color(0xFFFFFFFF), // cards
          surfaceContainer: const Color(0xFFF1F5F9), // navigation bar
          surfaceContainerHigh: const Color(0xFFFFFFFF), // dialogs
          surfaceContainerHighest: const Color(0xFFE2E8F0), // progress tracks
        );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainer,
      indicatorColor: scheme.primaryContainer,
    ),
  );
}
