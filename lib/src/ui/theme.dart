import 'package:flutter/services.dart' show SystemUiOverlayStyle;
import 'package:material_ui/material_ui.dart';

/// Colours for one brightness. Read it with `ReresikPalette.of(context)`.
@immutable
class ReresikPalette extends ThemeExtension<ReresikPalette> {
  const ReresikPalette._({
    required this.primary,
    required this.onPrimary,
    required this.background,
    required this.card,
    required this.cardBorder,
    required this.outline,
    required this.text,
    required this.mutedText,
    required this.shadow,
    required this.headerStart,
    required this.headerEnd,
    required this.softGreen,
    required this.onSoftGreen,
    required this.softYellow,
    required this.onSoftYellow,
    required this.softRed,
    required this.onSoftRed,
  });

  /// Report button and progress in both modes. Too light for small text.
  static const leaf = Color(0xFF4F9318);

  static const light = ReresikPalette._(
    primary: Color(0xFF216F07),
    onPrimary: Colors.white,
    background: Color(0xFFF5F8F2),
    card: Colors.white,
    cardBorder: Colors.transparent,
    outline: Color(0xFFDCE6D5),
    text: Color(0xFF1D302C),
    mutedText: Color(0xFF55655F),
    shadow: Color(0x331D302C),
    headerStart: Color(0xFF1D302C),
    headerEnd: Color(0xFF216F07),
    softGreen: Color(0xFFEAF5D8),
    onSoftGreen: Color(0xFF216F07),
    softYellow: Color(0xFFFFF3D7),
    onSoftYellow: Color(0xFF6B4A00),
    softRed: Color(0xFFFBE4E1),
    onSoftRed: Color(0xFF8C2F26),
  );

  static const dark = ReresikPalette._(
    primary: Color(0xFF9BCB6A),
    onPrimary: Color(0xFF031D04),
    background: Color(0xFF0E1714),
    card: Color(0xFF1D302C),
    // Shadows barely show on dark surfaces, so an edge separates cards.
    cardBorder: Color(0xFF2C423D),
    outline: Color(0xFF3D564F),
    text: Color(0xFFE8F0EA),
    mutedText: Color(0xFFA9BBB3),
    shadow: Color(0x66000000),
    headerStart: Color(0xFF031D04),
    headerEnd: Color(0xFF1D302C),
    softGreen: Color(0xFF2A4420),
    onSoftGreen: Color(0xFFCDEB86),
    softYellow: Color(0xFF45350F),
    onSoftYellow: Color(0xFFFFD98A),
    softRed: Color(0xFF4A201C),
    onSoftRed: Color(0xFFFFB9AF),
  );

  static ReresikPalette of(BuildContext context) =>
      Theme.of(context).extension<ReresikPalette>() ?? light;

  final Color primary;
  final Color onPrimary;
  final Color background;
  final Color card;
  final Color cardBorder;
  final Color outline;
  final Color text;
  final Color mutedText;
  final Color shadow;
  final Color headerStart;
  final Color headerEnd;
  final Color softGreen;
  final Color onSoftGreen;
  final Color softYellow;
  final Color onSoftYellow;
  final Color softRed;
  final Color onSoftRed;

  @override
  ReresikPalette copyWith() => this;

  // Both palettes are fixed, so switch halfway through the theme animation.
  @override
  ReresikPalette lerp(ReresikPalette? other, double t) =>
      t < .5 ? this : other ?? this;
}

ThemeData reresikTheme(Brightness brightness) {
  final palette = brightness == Brightness.dark
      ? ReresikPalette.dark
      : ReresikPalette.light;
  final colors =
      ColorScheme.fromSeed(
        seedColor: ReresikPalette.leaf,
        brightness: brightness,
      ).copyWith(
        primary: palette.primary,
        onPrimary: palette.onPrimary,
        secondaryContainer: palette.softGreen,
        onSecondaryContainer: palette.onSoftGreen,
        surface: palette.background,
        onSurface: palette.text,
        onSurfaceVariant: palette.mutedText,
        outlineVariant: palette.outline,
        // Map canvas; the generated dark tone leans brown.
        surfaceContainerHigh: brightness == Brightness.dark
            ? palette.card
            : null,
      );
  final base = ThemeData(
    colorScheme: colors,
    extensions: [palette],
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
    scaffoldBackgroundColor: palette.background,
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
      color: palette.card,
      elevation: 3,
      shadowColor: palette.shadow,
      surfaceTintColor: Colors.transparent,
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.cardBorder),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        elevation: 3,
        shadowColor: palette.shadow,
        shape: rounded,
        textStyle: buttonText,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: palette.primary,
        backgroundColor: palette.card,
        shape: rounded,
        side: BorderSide(color: palette.outline, width: 1.5),
        textStyle: buttonText,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: palette.primary,
        textStyle: buttonText,
      ),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: palette.card,
      border: inputBorder(palette.outline),
      enabledBorder: inputBorder(palette.outline),
      focusedBorder: inputBorder(palette.primary, 2),
      errorBorder: inputBorder(colors.error),
      focusedErrorBorder: inputBorder(colors.error, 2),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: ReresikPalette.leaf,
      linearTrackColor: palette.softGreen,
    ),
  );
}
