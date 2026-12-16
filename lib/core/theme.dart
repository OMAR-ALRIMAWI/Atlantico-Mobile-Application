import 'package:flutter/material.dart';

class _QuickAndroidTransition extends PredictiveBackPageTransitionsBuilder {
  const _QuickAndroidTransition();

  @override
  Duration get transitionDuration => Duration.zero;

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 100);
}

abstract final class Tokens {
  static const primary = Color(0xFFFF8210);
  static const coral = primary;
  static const purple = Color(0xFF142D4E);
  static const purpleDark = Color(0xFF142D4E);
  static const teal = Color(0xFF142D4E);
  static const orange = Color(0xFFFF8210);
  static const ink = Color(0xFF142D4E);
  static const canvas = Colors.white;
  static const darkCanvas = Color(0xFF142D4E);
  static const darkCard = Color(0xFF10243E);
  static const muted = Color(0xFF52647B);
  static const darkMuted = Color(0xFFAAAAAA);
  static const white = Colors.white;
  static const gap = 16.0;
  static const radius = 18.0;
  static const categoryTints = [
    Color(0xFFEDF1F6),
    Color(0xFFFFEDCD),
    Color(0xFFEDF1F6),
    Color(0xFFFFEDCD),
  ];
  static const scrim = Color(0xB3000000);
}

ThemeData appTheme(bool dark) {
  // Dark surface values recovered from 51908d4.

  final primary = dark ? const Color(0xFFFF365B) : Tokens.primary;
  final surface = dark ? const Color(0xFF080808) : Tokens.white;
  final text = dark ? Tokens.white : Tokens.ink;
  final secondary = dark ? const Color(0xFFAAAAAA) : Tokens.muted;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: primary,
        brightness: dark ? Brightness.dark : Brightness.light,
      ).copyWith(
        primary: primary,
        secondary: Tokens.ink,
        onSecondary: Tokens.white,
        surfaceTint: Colors.transparent,
        onPrimary: dark ? Tokens.white : Tokens.ink,
        surface: surface,
        onSurface: text,
        onSurfaceVariant: secondary,
        surfaceContainerHighest: dark
            ? const Color(0xFF333333)
            : const Color(0xFFEBEBEF),
      );
  return ThemeData(
    useMaterial3: true,
    pageTransitionsTheme: PageTransitionsTheme(
      builders: {
        ...const PageTransitionsTheme().builders,
        TargetPlatform.android: const _QuickAndroidTransition(),
      },
    ),
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? const Color(0xFF242424) : Tokens.canvas,
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? const Color(0xFF242424) : Tokens.canvas,
      foregroundColor: text,
      centerTitle: true,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        color: text,
      ),
    ),
    dividerColor: secondary.withValues(alpha: .15),
    cardTheme: CardThemeData(
      color: surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Tokens.radius),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHighest,
      contentPadding: const EdgeInsets.all(16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: primary),
      ),
      errorMaxLines: 2,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: primary,
        foregroundColor: dark ? Tokens.white : Tokens.ink,
        minimumSize: const Size(0, 50),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(25)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: text,
        minimumSize: const Size(0, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    textTheme: TextTheme(
      headlineLarge: TextStyle(
        fontSize: 31,
        height: 1.15,
        fontWeight: FontWeight.w800,
        color: text,
        letterSpacing: -.8,
      ),
      headlineSmall: TextStyle(
        fontSize: 24,
        height: 1.2,
        fontWeight: FontWeight.w800,
        color: text,
      ),
      titleLarge: TextStyle(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        color: text,
      ),
      titleMedium: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: text,
      ),
      bodyMedium: TextStyle(fontSize: 14, color: text, height: 1.4),
      bodySmall: TextStyle(fontSize: 12, color: secondary, height: 1.4),
    ),
    tabBarTheme: TabBarThemeData(
      labelColor: primary,
      unselectedLabelColor: secondary,
      indicatorColor: primary,
      indicatorSize: TabBarIndicatorSize.tab,
      dividerColor: secondary.withValues(alpha: .12),
    ),
    chipTheme: ChipThemeData(
      selectedColor: primary.withValues(alpha: .14),
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
  );
}
