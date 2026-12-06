import 'package:flutter/material.dart';
import '../design_system/sky_tokens.dart';

ThemeData messengerTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: SkyTokens.accent,
        brightness: brightness,
      ).copyWith(
        primary: dark ? const Color(0xff89ceff) : const Color(0xff006591),
        onPrimary: dark ? const Color(0xff00344d) : Colors.white,
        primaryContainer: dark ? const Color(0xff234b64) : SkyTokens.mist,
        onPrimaryContainer: dark
            ? const Color(0xffc7e8ff)
            : const Color(0xff003751),
        secondaryContainer: dark
            ? const Color(0xff234b64)
            : const Color(0xffb8dffe),
        onSecondaryContainer: dark
            ? const Color(0xff94bad7)
            : const Color(0xff3d637d),
        surface: dark ? SkyTokens.darkSurface : SkyTokens.lightSurface,
        surfaceContainerLowest: dark ? const Color(0xff171c20) : Colors.white,
        surfaceContainerLow: dark
            ? const Color(0xff171c20)
            : const Color(0xfff0f4fa),
        surfaceContainer: dark
            ? const Color(0xff1b2024)
            : const Color(0xffeaeef4),
        surfaceContainerHigh: dark
            ? const Color(0xff252b2f)
            : const Color(0xffe4e8ee),
        surfaceContainerHighest: dark
            ? const Color(0xff30353a)
            : const Color(0xffdee3e9),
        onSurface: dark ? const Color(0xffdee3e9) : const Color(0xff171c20),
        onSurfaceVariant: dark
            ? const Color(0xffbec8d2)
            : const Color(0xff3e4850),
        outline: dark ? const Color(0xff88929b) : const Color(0xff6e7881),
        outlineVariant: dark
            ? const Color(0xff3e4850)
            : const Color(0xffbec8d2),
        error: dark ? const Color(0xffffb4ab) : const Color(0xffba1a1a),
        errorContainer: dark
            ? const Color(0xff93000a)
            : const Color(0xffffdad6),
        onErrorContainer: dark
            ? const Color(0xffffdad6)
            : const Color(0xff93000a),
      );
  TextStyle type(
    double size,
    double line,
    int weight, {
    bool display = false,
    double spacing = 0,
  }) => TextStyle(
    fontFamily: display ? SkyTokens.displayFont : SkyTokens.bodyFont,
    fontSize: size,
    height: line / size,
    letterSpacing: spacing,
    fontWeight: FontWeight.values[weight ~/ 100 - 1],
    fontVariations: [FontVariation.weight(weight.toDouble())],
    color: scheme.onSurface,
  );
  final text = TextTheme(
    displaySmall: type(30, 36, 700, display: true, spacing: -.5),
    headlineMedium: type(28, 34, 700, display: true, spacing: -.4),
    headlineSmall: type(22, 28, 600, display: true, spacing: -.25),
    titleLarge: type(18, 24, 600, spacing: -.15),
    titleMedium: type(16, 22, 600, spacing: -.1),
    titleSmall: type(14, 20, 600),
    bodyLarge: type(16, 22, 400),
    bodyMedium: type(14, 20, 400),
    bodySmall: type(12, 16, 400),
    labelLarge: type(14, 18, 600),
    labelMedium: type(12, 16, 500, spacing: .1),
    labelSmall: type(12, 15, 500, spacing: .1),
  );
  final cardShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(SkyTokens.card),
  );
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(SkyTokens.field),
    borderSide: BorderSide(color: scheme.outlineVariant.withValues(alpha: .6)),
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    fontFamily: SkyTokens.bodyFont,
    textTheme: text,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      foregroundColor: scheme.onSurface,
      titleTextStyle: text.titleLarge,
      elevation: 0,
    ),
    cardTheme: CardThemeData(
      color: scheme.surfaceContainerLowest.withValues(alpha: .88),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: cardShape.copyWith(
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: .42)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLowest.withValues(alpha: .86),
      border: border,
      enabledBorder: border,
      focusedBorder: border.copyWith(
        borderSide: BorderSide(color: scheme.primary),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: const StadiumBorder(),
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: scheme.surfaceContainerLowest.withValues(alpha: .78),
        foregroundColor: scheme.primary,
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: .65)),
        minimumSize: const Size(48, 48),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        shape: const StadiumBorder(),
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(textStyle: text.labelLarge),
    ),
    listTileTheme: ListTileThemeData(
      titleTextStyle: text.titleMedium,
      subtitleTextStyle: text.bodyMedium?.copyWith(
        color: scheme.onSurfaceVariant,
      ),
      iconColor: scheme.primary,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 2),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: scheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: scheme.surfaceContainerLowest.withValues(alpha: .96),
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      showDragHandle: true,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
  );
}
