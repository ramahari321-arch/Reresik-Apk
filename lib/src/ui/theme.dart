import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

/// Greens chosen by the project owner, each with one job.
abstract final class ReresikColors {
  static const pine = Color(0xFF1D302C);

  /// Buttons, links and active icons.
  static const primary = Color(0xFF216F07);

  /// Report button and progress. Too light for small text.
  static const leaf = Color(0xFF4F9318);

  static const background = Color(0xFFF5F8F2);
  static const outline = Color(0xFFDCE6D5);
  static const softGreen = Color(0xFFEAF5D8);
  static const softYellow = Color(0xFFFFF3D7);
  static const yellow = Color(0xFFFFB300);
  static const text = pine;
  static const mutedText = Color(0xFF55655F);
  static const shadow = Color(0x331D302C);
}

ThemeData reresikTheme() {
  final colors = ColorScheme.fromSeed(seedColor: ReresikColors.primary)
      .copyWith(
        primary: ReresikColors.primary,
        onPrimary: Colors.white,
        surface: ReresikColors.background,
        onSurface: ReresikColors.text,
        onSurfaceVariant: ReresikColors.mutedText,
        outlineVariant: ReresikColors.outline,
      );
  final base = ThemeData(
    colorScheme: colors,
    fontFamily: 'Inter',
    // Browsers shrink tap targets by default, which makes stacked buttons touch.
    materialTapTargetSize: MaterialTapTargetSize.padded,
  );
  final text = base.textTheme;
  final rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
  );
  OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color, width: width),
      );
  const buttonText = TextStyle(
    fontFamily: 'Inter',
    fontSize: 14,
    fontWeight: FontWeight.w600,
  );

  return base.copyWith(
    scaffoldBackgroundColor: ReresikColors.background,
    textTheme: text.copyWith(
      headlineMedium: text.headlineMedium?.copyWith(
        fontWeight: FontWeight.w700,
      ),
      titleLarge: text.titleLarge?.copyWith(
        fontSize: 20,
        fontWeight: FontWeight.w600,
      ),
      titleMedium: text.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    ),
    appBarTheme: const AppBarTheme(
      // HeaderBackground paints the gradient behind the transparent bar.
      backgroundColor: Colors.transparent,
      foregroundColor: Colors.white,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      toolbarHeight: 72,
      titleTextStyle: TextStyle(
        fontFamily: 'Inter',
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: Colors.white,
      ),
    ),
    cardTheme: CardThemeData(
      color: Colors.white,
      elevation: 3,
      shadowColor: ReresikColors.shadow,
      surfaceTintColor: Colors.transparent,
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        elevation: 3,
        shadowColor: const Color(0x66216F07),
        shape: rounded,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: ReresikColors.primary,
        backgroundColor: Colors.white,
        shape: rounded,
        side: const BorderSide(color: ReresikColors.outline, width: 1.5),
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: ReresikColors.primary,
        textStyle: buttonText,
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: Colors.white,
      border: inputBorder(ReresikColors.outline),
      enabledBorder: inputBorder(ReresikColors.outline),
      focusedBorder: inputBorder(ReresikColors.primary, 2),
      errorBorder: inputBorder(colors.error),
      focusedErrorBorder: inputBorder(colors.error, 2),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: ReresikColors.leaf,
      linearTrackColor: ReresikColors.softGreen,
    ),
  );
}
