import 'package:flutter/material.dart';

const upcxGranate = Color(0xffa6192e);
const upcxGranateDeep = Color(0xff7c1022);
const upcxRose = Color(0xfff9ecee);
const upcxCream = Color(0xfff6f5f3);
const upcxSand = Color(0xffefe8df);
const upcxTeal = Color(0xff0b6b5b);
const upcxTealSoft = Color(0xffe8f3ef);
const upcxInk = Color(0xff1c1b1a);
const upcxMuted = Color(0xff68635f);
const upcxLine = Color(0xffe4e2dd);

TextStyle displayStyle({
  double size = 28,
  Color color = upcxInk,
  double weight = 800,
}) => TextStyle(
  fontFamily: 'PlusJakartaSans',
  fontSize: size,
  color: color,
  height: 1.15,
  letterSpacing: -0.5,
  fontVariations: [FontVariation('wght', weight)],
);

ThemeData buildUpcxTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: upcxGranate).copyWith(
    primary: upcxGranate,
    onPrimary: Colors.white,
    primaryContainer: upcxRose,
    onPrimaryContainer: upcxGranateDeep,
    secondary: upcxGranateDeep,
    onSecondary: Colors.white,
    tertiary: upcxTeal,
    onTertiary: Colors.white,
    tertiaryContainer: upcxTealSoft,
    onTertiaryContainer: upcxTeal,
    error: upcxGranateDeep,
    onError: Colors.white,
    surface: Colors.white,
    onSurface: upcxInk,
    onSurfaceVariant: upcxMuted,
    surfaceTint: Colors.transparent,
    outline: upcxMuted,
    outlineVariant: upcxLine,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: upcxCream,
    fontFamily: 'Inter',
  );
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(16),
    borderSide: const BorderSide(color: upcxLine),
  );
  return base.copyWith(
    textTheme: base.textTheme.copyWith(
      headlineLarge: displayStyle(size: 34),
      headlineSmall: displayStyle(size: 24),
      titleLarge: displayStyle(size: 20, weight: 700),
      titleMedium: displayStyle(size: 16, weight: 700),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: upcxCream,
      foregroundColor: upcxInk,
      elevation: 0,
      scrolledUnderElevation: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: upcxGranate, width: 2),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: upcxGranate,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(56),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: upcxGranate,
        minimumSize: const Size.fromHeight(52),
        side: const BorderSide(color: upcxGranate),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
    ),
  );
}
