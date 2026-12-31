import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class AppColors {
  static const primary = Color(0xFFC54B08); // workshop orange
  static const ink = Color(0xFF172638); // asphalt
  static const surface = Color(0xFFF3F5F8);
  static const used = Color(0xFF6C757D);
  static const fresh = Color(0xFF2B8A3E);
}

ThemeData buildTheme(Locale locale, {bool dark = false, Color? seasonColor}) {
  final surface = dark ? const Color(0xFF121820) : const Color(0xFFF5F6F8);
  final panel = dark ? const Color(0xFF202A35) : Colors.white;
  final ink = dark ? const Color(0xFFEDF2F8) : AppColors.ink;
  final border = dark ? const Color(0xFF3B4858) : const Color(0xFFE1E6EC);
  // A season (Christmas, New Year, Ramadan…) can tint the app from the server.
  final accent = seasonColor != null
      ? (dark ? Color.lerp(seasonColor, Colors.white, 0.35)! : seasonColor)
      : (dark ? const Color(0xFFFFB47A) : AppColors.primary);
  final scheme = ColorScheme.fromSeed(
    seedColor: seasonColor ?? AppColors.primary,
    primary: accent,
    surface: surface,
    onSurface: ink,
    surfaceContainer: panel,
    outlineVariant: border,
    brightness: dark ? Brightness.dark : Brightness.light,
  );
  // Cairo everywhere (also tab labels, chips and buttons that don't read the text theme).
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, fontFamily: GoogleFonts.cairo().fontFamily);
  // Cairo reads well in both Arabic and Latin scripts.
  final text = GoogleFonts.cairoTextTheme(base.textTheme).apply(bodyColor: ink, displayColor: ink);

  return base.copyWith(
    textTheme: text,
    primaryTextTheme: GoogleFonts.cairoTextTheme(base.primaryTextTheme),
    scaffoldBackgroundColor: surface,
    appBarTheme: AppBarTheme(
      backgroundColor: surface,
      foregroundColor: ink,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      centerTitle: false,
      titleTextStyle: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: panel,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: border)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: border)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide(color: accent, width: 1.5)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        textStyle: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    cardTheme: CardThemeData(
      color: panel,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: BorderSide(color: border)),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      side: BorderSide(color: border),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: panel,
      indicatorColor: accent.withValues(alpha: 0.14),
      height: 72,
      elevation: 0,
      labelTextStyle: WidgetStatePropertyAll(text.labelSmall?.copyWith(fontWeight: FontWeight.w600)),
    ),
  );
}
