import 'package:material_ui/material_ui.dart';

/// Mockup palette built around the green chosen by the project owner.
abstract final class ReresikColors {
  static const primary = Color(0xFF4F9318);

  /// Darker shade for small green text, where [primary] is hard to read.
  static const deepGreen = Color(0xFF3A6C11);
  static const background = Color(0xFFF7F9F4);
  static const outline = Color(0xFFDFE8D6);
  static const softGreen = Color(0xFFEBF4E0);
  static const softYellow = Color(0xFFFFF3D7);
  static const yellow = Color(0xFFFFB300);
  static const text = Color(0xFF1F2A17);
  static const mutedText = Color(0xFF5C6852);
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
      backgroundColor: ReresikColors.primary,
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
        foregroundColor: ReresikColors.deepGreen,
        shape: rounded,
        side: const BorderSide(color: ReresikColors.primary),
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: ReresikColors.deepGreen,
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
      linearTrackColor: ReresikColors.softGreen,
    ),
  );
}
