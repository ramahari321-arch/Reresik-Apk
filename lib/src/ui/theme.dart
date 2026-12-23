import 'package:material_ui/material_ui.dart';

/// Colours taken from the proposal mockups.
abstract final class ReresikColors {
  static const header = Color(0xFF216B27);
  static const primary = Color(0xFF2E7D32);
  static const background = Color(0xFFF4F7F4);
  static const outline = Color(0xFFDDE8DE);
  static const softGreen = Color(0xFFE3F2E5);
  static const softYellow = Color(0xFFFFF3D7);
  static const yellow = Color(0xFFFFB300);
  static const text = Color(0xFF1C2B1E);
  static const mutedText = Color(0xFF5B6B5E);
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
      backgroundColor: ReresikColors.header,
      foregroundColor: Colors.white,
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
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: ReresikColors.outline),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        shape: rounded,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: rounded,
        side: const BorderSide(color: ReresikColors.primary),
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(textStyle: buttonText),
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
      linearTrackColor: ReresikColors.softGreen,
    ),
  );
}
