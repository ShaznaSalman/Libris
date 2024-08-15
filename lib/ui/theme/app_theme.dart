import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'backdrop.dart';

/// Colour themes readers can pick in Settings → Appearance.
///
/// Every colour is chosen by hand: generating them from one seed colour made
/// similar themes come out identical. test/palette_test.dart checks that they
/// stay different and readable.
enum AppPalette {
  ember(
    'Ember',
    0xFFE4572E,
    0xFFC23B12,
    0xFFFF8A5C,
    'drifting sparks and flames',
  ),
  ocean('Ocean', 0xFF0E5A94, 0xFF0B4F86, 0xFF4FA0E6, 'rolling waves'),
  forest('Forest', 0xFF3F7D2E, 0xFF2F671F, 0xFF8FD16F, 'fern fronds'),
  rose('Rose', 0xFFC41E4A, 0xFFB3123E, 0xFFFF6F8B, 'scattered petals'),
  // Stored as 'violet' in older settings, so the id stays.
  violet(
    'Midnight',
    0xFF3A2E9E,
    0xFF37289C,
    0xFF9385FF,
    'a starry midnight sky',
  ),
  gold('Gold', 0xFFD9A514, 0xFF7E5F00, 0xFFF5C93B, 'soft sunburst rays'),
  teal('Teal', 0xFF00897B, 0xFF007265, 0xFF2FD0BC, 'rising bubbles'),
  slate('Slate', 0xFF5B6770, 0xFF4F5B63, 0xFFB4C0C8, 'layered mountain ridges'),
  sakura('Sakura', 0xFFF08CB4, 0xFFB84A80, 0xFFFFB8D4, 'cherry blossoms'),
  lavender('Lavender', 0xFF9B7FD1, 0xFF7A5BB8, 0xFFCDB5FF, 'lavender sprigs'),
  desert('Desert', 0xFFD2AE78, 0xFF8C6A48, 0xFFE3C9A0, 'rolling sand dunes'),
  autumn('Autumn', 0xFF96301A, 0xFF7D2412, 0xFFD9694A, 'falling leaves'),
  frost('Frost', 0xFF6CCFE6, 0xFF177690, 0xFF9BE7F7, 'snowflakes'),
  coffee('Coffee', 0xFF6F4E37, 0xFF523522, 0xFFBF9678, 'coffee beans'),
  sky('Sky', 0xFF4DA3FF, 0xFF1A6FD6, 0xFF8CC8FF, 'soft clouds');

  const AppPalette(
    this.label,
    this._seed,
    this._onLight,
    this._onDark,
    this.motif,
  );
  final String label;
  final int _seed;
  final int _onLight;
  final int _onDark;

  /// What the background pattern shows for this theme.
  final String motif;

  /// The theme's own colour: tints its backgrounds and its library card.
  Color get seed => Color(_seed);

  ColorScheme scheme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final accent = Color(dark ? _onDark : _onLight);
    final page = dark
        ? Color.lerp(const Color(0xFF0D0D0F), seed, 0.1)!
        : Color.lerp(Colors.white, seed, 0.07)!;
    // Cards and panels: the page, moved a little toward the theme's colour.
    Color panel(double amount) =>
        Color.lerp(page, dark ? accent : seed, amount)!;
    return ColorScheme.fromSeed(
      seedColor: accent,
      brightness: brightness,
    ).copyWith(
      primary: accent,
      onPrimary: dark ? page : Colors.white,
      primaryContainer: panel(dark ? 0.3 : 0.28),
      onPrimaryContainer: Color.lerp(
        accent,
        dark ? Colors.white : Colors.black,
        0.6,
      ),
      surface: page,
      surfaceContainerLowest: panel(0),
      surfaceContainerLow: panel(0.03),
      surfaceContainer: panel(0.05),
      surfaceContainerHigh: panel(0.08),
      surfaceContainerHighest: panel(0.13),
    );
  }
}

/// Light, dark, or pure black (saves battery on OLED phones).
enum Appearance {
  system('System', Icons.brightness_auto),
  light('Light', Icons.light_mode),
  dark('Dark', Icons.dark_mode),
  black('Black', Icons.contrast);

  const Appearance(this.label, this.icon);
  final String label;
  final IconData icon;

  ThemeMode get themeMode => switch (this) {
    Appearance.system => ThemeMode.system,
    Appearance.light => ThemeMode.light,
    _ => ThemeMode.dark,
  };
}

/// The typeface used for the app's interface (the reader has its own).
enum UiFont {
  modern('Modern', 'Inter', 'Fraunces'),
  classic('Classic', 'Source Serif 4', 'Playfair Display'),
  friendly('Friendly', 'Nunito', 'Nunito'),
  legible('Legible', 'Atkinson Hyperlegible', 'Atkinson Hyperlegible');

  const UiFont(this.label, this.body, this.display);
  final String label;

  /// Font for body text, buttons and labels.
  final String body;

  /// Font for headings and book titles.
  final String display;
}

enum CoverSize {
  small('Small', 120),
  medium('Medium', 150),
  large('Large', 190);

  const CoverSize(this.label, this.width);
  final String label;
  final double width;
}

/// Builds the app's Material 3 theme from the reader's choices.
ThemeData buildAppTheme({
  required AppPalette palette,
  required Brightness brightness,
  required UiFont font,
  bool trueBlack = false,
  PatternStrength pattern = PatternStrength.subtle,
}) {
  var scheme = palette.scheme(brightness);
  if (trueBlack && brightness == Brightness.dark) {
    scheme = scheme.copyWith(
      surface: Colors.black,
      surfaceContainerLowest: Colors.black,
      surfaceContainerLow: const Color(0xFF0A0A0A),
      surfaceContainer: const Color(0xFF111111),
      surfaceContainerHigh: const Color(0xFF181818),
      surfaceContainerHighest: const Color(0xFF222222),
    );
  }

  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: brightness,
  );
  final body = GoogleFonts.getTextTheme(font.body, base.textTheme);
  TextStyle? display(TextStyle? s) => GoogleFonts.getFont(
    font.display,
    textStyle: s,
    fontWeight: FontWeight.w700,
  );
  final text = body.copyWith(
    displayLarge: display(body.displayLarge),
    displayMedium: display(body.displayMedium),
    displaySmall: display(body.displaySmall),
    headlineLarge: display(body.headlineLarge),
    headlineMedium: display(body.headlineMedium),
    headlineSmall: display(body.headlineSmall),
    titleLarge: display(body.titleLarge),
  );

  final rounded = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(18),
  );
  return base.copyWith(
    textTheme: text,
    // Pages are transparent: PageBackdrop paints the themed pattern behind
    // each reader page.
    scaffoldBackgroundColor: Colors.transparent,
    extensions: [BackdropStyle(palette: palette, strength: pattern)],
    appBarTheme: AppBarTheme(
      centerTitle: false,
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: text.titleLarge?.copyWith(color: scheme.onSurface),
    ),
    cardTheme: CardThemeData(
      shape: rounded,
      elevation: 0,
      color: scheme.surfaceContainerHigh,
      margin: EdgeInsets.zero,
    ),
    chipTheme: ChipThemeData(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      side: BorderSide(color: scheme.outlineVariant),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        textStyle: text.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerHigh,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
          color: scheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: scheme.primary, width: 2),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainer,
      indicatorColor: scheme.primaryContainer,
      labelTextStyle: WidgetStatePropertyAll(
        text.labelMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
    ),
    navigationRailTheme: NavigationRailThemeData(
      backgroundColor: scheme.surfaceContainerLow.withValues(alpha: 0.82),
      indicatorColor: scheme.primaryContainer,
    ),
    searchBarTheme: SearchBarThemeData(
      elevation: const WidgetStatePropertyAll(0),
      backgroundColor: WidgetStatePropertyAll(scheme.surfaceContainerHigh),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 16),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dividerTheme: DividerThemeData(
      color: scheme.outlineVariant.withValues(alpha: 0.5),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
      },
    ),
  );
}

/// The admin portal's look: neutral and businesslike, so it never feels
/// like part of the reader app.
ThemeData buildAdminTheme(Brightness brightness) {
  final t = buildAppTheme(
    palette: AppPalette.slate,
    brightness: brightness,
    font: UiFont.modern,
  );
  return t.copyWith(
    // The portal is plain and opaque: no themed backdrop.
    scaffoldBackgroundColor: t.colorScheme.surface,
    appBarTheme: t.appBarTheme.copyWith(backgroundColor: t.colorScheme.surface),
    colorScheme: t.colorScheme.copyWith(
      primary: brightness == Brightness.dark
          ? const Color(0xFF8AB4F8)
          : const Color(0xFF1A56DB),
      primaryContainer: brightness == Brightness.dark
          ? const Color(0xFF1E3A6E)
          : const Color(0xFFDCE7FD),
      onPrimaryContainer: brightness == Brightness.dark
          ? const Color(0xFFDCE7FD)
          : const Color(0xFF0B2A6B),
    ),
  );
}
