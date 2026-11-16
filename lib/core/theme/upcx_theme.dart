import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

/// Stars, and nothing else.
const upcxAmber = Color(0xffb7791f);
const upcxHeroTop = Color(0xff360c16);
const upcxHeroBottom = Color(0xff641023);
const upcxHeroAccent = Color(0xffebbdba);
const upcxHeroSoft = Color(0xffedcdd1);

/// Dark clock and dark system buttons over whatever the screen draws under
/// them, instead of a black band that cuts the app.
const upcxSystemBars = SystemUiOverlayStyle(
  statusBarColor: Colors.transparent,
  statusBarIconBrightness: Brightness.dark,
  statusBarBrightness: Brightness.light,
  // The app draws under the bar; the system adds no veil of its own.
  systemNavigationBarColor: Colors.transparent,
  systemNavigationBarContrastEnforced: false,
  systemNavigationBarIconBrightness: Brightness.dark,
  systemNavigationBarDividerColor: Colors.transparent,
);

/// The side margin of every screen.
const upcxGutter = 16.0;

/// Buttons, fields and small boxes.
const upcxRadiusControl = 12.0;

/// Cards and panels.
const upcxRadiusCard = 16.0;

/// The rounded top of a sheet that rises over the screen.
const upcxRadiusSheet = 24.0;

const upcxRadiusChip = 10.0;
const upcxRadiusBadge = 8.0;

/// A dropdown's line is taller than a text field's; this evens out their height.
const upcxDropdownPadding = EdgeInsets.symmetric(horizontal: 16, vertical: 12);

/// For dropdowns, which would otherwise take the bold title style.
const upcxFieldText = TextStyle(
  fontFamily: 'Inter',
  fontSize: 14,
  height: 1.4,
  color: upcxInk,
);

/// Screen titles by default; tighter tracking only where the size can take it.
TextStyle displayStyle({
  double size = 22,
  Color color = upcxInk,
  double weight = 800,
}) => TextStyle(
  fontFamily: 'PlusJakartaSans',
  fontSize: size,
  color: color,
  height: size >= 24 ? 1.15 : 1.25,
  letterSpacing: size >= 24
      ? -0.5
      : size >= 18
      ? -0.3
      : -0.1,
  fontVariations: [FontVariation('wght', weight)],
  // Its «fi» joins into one letter: «Perfil» would read as «Perfl».
  fontFeatures: const [FontFeature.disable('liga')],
);

/// Inter needs no extra tracking: Material's defaults were made for Roboto.
TextTheme _textTheme(TextTheme base) {
  TextStyle inter(TextStyle? style, double size, {FontWeight? weight}) =>
      (style ?? const TextStyle()).copyWith(
        fontSize: size,
        height: size >= 14 ? 1.4 : 1.35,
        letterSpacing: 0,
        fontWeight: weight,
      );
  return base.copyWith(
    headlineLarge: displayStyle(size: 28),
    headlineMedium: displayStyle(size: 24),
    headlineSmall: displayStyle(),
    titleLarge: displayStyle(size: 16, weight: 700),
    titleMedium: displayStyle(size: 14, weight: 700),
    titleSmall: inter(base.titleSmall, 14, weight: FontWeight.w600),
    bodyLarge: inter(base.bodyLarge, 14),
    bodyMedium: inter(base.bodyMedium, 14),
    bodySmall: inter(base.bodySmall, 12),
    labelLarge: inter(base.labelLarge, 14, weight: FontWeight.w600),
    labelMedium: inter(base.labelMedium, 12, weight: FontWeight.w600),
    labelSmall: inter(base.labelSmall, 11, weight: FontWeight.w600),
  );
}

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
    // Dialogs, sheets and menus would otherwise come out pink from the seed.
    surfaceContainerLowest: Colors.white,
    surfaceContainerLow: Colors.white,
    surfaceContainer: Colors.white,
    surfaceContainerHigh: Colors.white,
    surfaceContainerHighest: upcxSand,
    inverseSurface: upcxInk,
    onInverseSurface: Colors.white,
    outline: upcxMuted,
    outlineVariant: upcxLine,
  );
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: upcxCream,
    fontFamily: 'Inter',
  );
  final text = _textTheme(base.textTheme);
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(upcxRadiusControl),
    borderSide: const BorderSide(color: upcxLine),
  );
  final controlShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(upcxRadiusControl),
  );
  const fieldIconBox = BoxConstraints(minWidth: 44, minHeight: 44);
  return base.copyWith(
    textTheme: text,
    buttonTheme: base.buttonTheme.copyWith(alignedDropdown: true),
    cardTheme: CardThemeData(
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(upcxRadiusCard),
      ),
    ),
    iconTheme: base.iconTheme.copyWith(size: 22),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(iconSize: 22),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: upcxCream,
      foregroundColor: upcxInk,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: 52,
      titleSpacing: 0,
      titleTextStyle: displayStyle(size: 18),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      hintStyle: text.bodyMedium?.copyWith(color: upcxMuted),
      labelStyle: text.bodyMedium?.copyWith(color: upcxMuted),
      helperStyle: text.bodySmall?.copyWith(color: upcxMuted),
      errorStyle: text.bodySmall?.copyWith(color: scheme.error),
      // Without a limit these are cut to one line, and they matter in full.
      helperMaxLines: 3,
      errorMaxLines: 3,
      prefixIconConstraints: fieldIconBox,
      suffixIconConstraints: fieldIconBox,
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: const BorderSide(color: upcxGranate, width: 1.5),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: upcxGranate,
        foregroundColor: Colors.white,
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        shape: controlShape,
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: upcxInk,
        backgroundColor: Colors.white,
        disabledBackgroundColor: Colors.transparent,
        minimumSize: const Size(64, 48),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        side: const BorderSide(color: upcxLine),
        shape: controlShape,
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: upcxGranate,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        shape: controlShape,
        textStyle: text.labelLarge,
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: Colors.white,
      selectedColor: upcxRose,
      side: const BorderSide(color: upcxLine),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(upcxRadiusChip),
      ),
      labelStyle: text.bodyMedium?.copyWith(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: upcxInk,
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
    ),
    listTileTheme: ListTileThemeData(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
      minTileHeight: 48,
      minVerticalPadding: 6,
      horizontalTitleGap: 12,
      minLeadingWidth: 22,
      iconColor: upcxMuted,
      titleTextStyle: text.bodyMedium?.copyWith(
        color: upcxInk,
        fontWeight: FontWeight.w500,
      ),
      subtitleTextStyle: text.bodySmall?.copyWith(color: upcxMuted),
    ),
    dividerTheme: const DividerThemeData(
      color: upcxLine,
      thickness: 1,
      space: 1,
    ),
    dialogTheme: DialogThemeData(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      titleTextStyle: displayStyle(size: 18),
      contentTextStyle: text.bodyMedium?.copyWith(color: upcxInk),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.white,
      modalBackgroundColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
    ),
  );
}
