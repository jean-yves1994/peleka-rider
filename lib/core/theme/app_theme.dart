import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Monochrome palette — black primary, white surfaces, grey ramp for hierarchy.
///
/// Status keeps a *small* amount of colour: a rider glancing at a phone in
/// Kigali traffic needs "delivered" and "failed" to be distinguishable at a
/// glance, and pure greyscale makes those identical.
class AppColors {
  static const Color black = Color(0xFF0A0A0A);
  static const Color charcoal = Color(0xFF1C1C1E);
  static const Color graphite = Color(0xFF3A3A3C);
  static const Color ash = Color(0xFF6E6E73);
  static const Color silver = Color(0xFF9E9EA7);
  static const Color mist = Color(0xFFE3E3E6);
  static const Color cloud = Color(0xFFF2F2F4);
  static const Color snow = Color(0xFFFAFAFB);
  static const Color white = Color(0xFFFFFFFF);

  // Legacy aliases — keep existing widget code compiling against the new palette.
  static const Color navy = charcoal;
  static const Color navyDark = black;
  static const Color navyLight = cloud;
  static const Color orange = black;
  static const Color orangeDark = Color(0xFF000000);
  static const Color orangeLight = cloud;
  static const Color blue = graphite;
  static const Color blueDark = charcoal;
  static const Color blueLight = cloud;
  static const Color primary = black;
  static const Color accent = black;
  static const Color bg = snow;
  static const Color surface = white;
  static const Color ink900 = charcoal;
  static const Color ink800 = graphite;
  static const Color ink700 = graphite;
  static const Color ink500 = ash;
  static const Color ink400 = silver;
  static const Color ink200 = mist;
  static const Color ink100 = cloud;

  // Semantic — delivery outcome only
  static const Color success = Color(0xFF127A3D);
  static const Color successBg = Color(0xFFE8F3EC);
  static const Color error = Color(0xFFB3261E);
  static const Color errorBg = Color(0xFFFBEAE9);
  static const Color warning = Color(0xFF8A6100);
  static const Color warningBg = Color(0xFFFBF1DE);

  static const Color skeletonBase = Color(0xFFEDEDF0);
  static const Color skeletonHighlight = Color(0xFFF7F7F9);
}

class AppTheme {
  static ThemeData light() {
    final text = GoogleFonts.poppinsTextTheme();
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      scaffoldBackgroundColor: AppColors.snow,
      colorScheme: const ColorScheme.light(
        primary: AppColors.black, onPrimary: AppColors.white,
        secondary: AppColors.graphite, onSecondary: AppColors.white,
        surface: AppColors.white, onSurface: AppColors.charcoal,
        error: AppColors.error,
      ),
      textTheme: text.apply(bodyColor: AppColors.charcoal, displayColor: AppColors.charcoal),
      appBarTheme: AppBarTheme(
        backgroundColor: AppColors.snow, surfaceTintColor: Colors.transparent,
        elevation: 0, centerTitle: false,
        titleTextStyle: GoogleFonts.poppins(color: AppColors.charcoal, fontSize: 18, fontWeight: FontWeight.w700),
        iconTheme: const IconThemeData(color: AppColors.charcoal),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.black, foregroundColor: AppColors.white,
          disabledBackgroundColor: AppColors.mist, disabledForegroundColor: AppColors.silver,
          elevation: 0, padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: GoogleFonts.poppins(fontSize: 15, fontWeight: FontWeight.w700),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.charcoal, side: const BorderSide(color: AppColors.mist),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          textStyle: GoogleFonts.poppins(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: AppColors.charcoal,
          textStyle: GoogleFonts.poppins(fontWeight: FontWeight.w600)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true, fillColor: AppColors.white,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AppColors.mist)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AppColors.mist)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AppColors.black, width: 1.6)),
        errorBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: AppColors.error)),
        labelStyle: GoogleFonts.poppins(color: AppColors.ash, fontSize: 13),
        hintStyle: GoogleFonts.poppins(color: AppColors.silver, fontSize: 14),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.all(AppColors.white),
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? AppColors.black : AppColors.mist),
      ),
      dividerTheme: const DividerThemeData(color: AppColors.mist, thickness: 1),
      progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.black),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: AppColors.charcoal,
        contentTextStyle: GoogleFonts.poppins(color: AppColors.white, fontSize: 13),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
