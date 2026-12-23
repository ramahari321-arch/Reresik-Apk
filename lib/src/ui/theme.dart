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
    required this.field,
    required this.text,
    required this.mutedText,
    required this.shadow,
    required this.softGreen,
    required this.onSoftGreen,
    required this.softYellow,
    required this.onSoftYellow,
    required this.softRed,
    required this.onSoftRed,
  });

  /// Progress bars in both modes. Too light for small text.
  static const leaf = Color(0xFF4F9318);

  static const light = ReresikPalette._(
    primary: Color(0xFF217006),
    onPrimary: Colors.white,
    background: Color(0xFFF3F5F0),
    card: Colors.white,
    cardBorder: Color(0xFFE4E9DF),
    outline: Color(0xFFDCE3D6),
    field: Color(0xFFF1F4EE),
    text: Color(0xFF18241F),
    mutedText: Color(0xFF5F6B65),
    shadow: Color(0x331C2B27),
    softGreen: Color(0xFFE8F5D8),
    onSoftGreen: Color(0xFF1F6E08),
    softYellow: Color(0xFFFDF0CF),
    onSoftYellow: Color(0xFF6B4A00),
    softRed: Color(0xFFFDE2E1),
    onSoftRed: Color(0xFF9B2C2C),
  );

  static const dark = ReresikPalette._(
    primary: Color(0xFF9CCC6A),
    onPrimary: Color(0xFF10210A),
    background: Color(0xFF0F1715),
    card: Color(0xFF18241F),
    // Shadows barely show on dark surfaces, so an edge separates cards.
    cardBorder: Color(0xFF2A3A34),
    outline: Color(0xFF3D564F),
    field: Color(0xFF142019),
    text: Color(0xFFE6EFE9),
    mutedText: Color(0xFFA7B4AE),
    shadow: Color(0x66000000),
    softGreen: Color(0xFF2A3F22),
    onSoftGreen: Color(0xFF9CCC6A),
    softYellow: Color(0xFF3F3214),
    onSoftYellow: Color(0xFFF5D48A),
    softRed: Color(0xFF44201F),
    onSoftRed: Color(0xFFF4B4B0),
  );

  static ReresikPalette of(BuildContext context) =>
      Theme.of(context).extension<ReresikPalette>() ?? light;

  final Color primary;
  final Color onPrimary;
  final Color background;
  final Color card;
  final Color cardBorder;
  final Color outline;

  /// Fill for inputs placed on a card.
  final Color field;
  final Color text;
  final Color mutedText;
  final Color shadow;
  final Color softGreen;
  final Color onSoftGreen;
  final Color softYellow;
  final Color onSoftYellow;
  final Color softRed;
  final Color onSoftRed;

  /// Dot beside a report status. The text beside it carries the meaning.
  Color statusDot(String status) {
    final dark = identical(this, ReresikPalette.dark);
    return switch (status) {
      'Dilaporkan' => dark ? const Color(0xFF8FA8C0) : const Color(0xFF5F7C99),
      'Aksi Berjalan' =>
        dark ? const Color(0xFFCFAE6A) : const Color(0xFFB08A3E),
      'Menunggu Verifikasi' =>
        dark ? const Color(0xFFAA9CC6) : const Color(0xFF8A7AA8),
      'Bukti Ditolak' =>
        dark ? const Color(0xFFD98A80) : const Color(0xFFB4554B),
      'Selesai' => dark ? const Color(0xFF8CC061) : leaf,
      _ => mutedText,
    };
  }

  @override
  ReresikPalette copyWith() => this;

  // Both palettes are fixed, so switch halfway through the theme animation.
  @override
  ReresikPalette lerp(ReresikPalette? other, double t) =>
      t < .5 ? this : other ?? this;
}

/// Main action of a full-screen step, such as login and onboarding.
final largeButtonStyle = ButtonStyle(
  minimumSize: const WidgetStatePropertyAll(Size(64, 52)),
  padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 24)),
  shape: WidgetStatePropertyAll(
    RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
  ),
  textStyle: const WidgetStatePropertyAll(
    TextStyle(fontFamily: 'Inter', fontSize: 16, fontWeight: FontWeight.w600),
  ),
);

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
    fontSize: 15,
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
    appBarTheme: AppBarTheme(
      backgroundColor: palette.background,
      foregroundColor: palette.text,
      systemOverlayStyle: brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 20,
      toolbarHeight: 76,
      titleTextStyle: TextStyle(
        fontFamily: 'Inter',
        fontSize: 18,
        fontWeight: FontWeight.w600,
        color: palette.text,
      ),
    ),
    cardTheme: CardThemeData(
      color: palette.card,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.cardBorder),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: palette.card,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: TextStyle(
        fontFamily: 'Inter',
        fontSize: 19,
        fontWeight: FontWeight.w700,
        color: palette.text,
      ),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: palette.card,
      surfaceTintColor: Colors.transparent,
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: palette.card,
      dialBackgroundColor: palette.field,
      hourMinuteColor: WidgetStateColor.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? palette.softGreen
            : palette.field,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 48),
        elevation: 1,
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
