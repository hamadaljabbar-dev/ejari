import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

const kYellow = Color(0xFFF5B800);
const kBlack = Color(0xFF111111);

ThemeData appTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(seedColor: kYellow, brightness: b).copyWith(
    primary: kYellow,
    onPrimary: kBlack,
    surface: dark ? const Color(0xFF121212) : const Color(0xFFF5F5F2),
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: b);
  // Same fonts as the site: IBM Plex Sans Arabic for text, Noto Kufi Arabic for headings.
  final body = base.textTheme.apply(fontFamily: GoogleFonts.ibmPlexSansArabic().fontFamily);
  final head = base.textTheme.apply(fontFamily: GoogleFonts.notoKufiArabic().fontFamily);
  final text = body.copyWith(
    displayLarge: head.displayLarge, displayMedium: head.displayMedium, displaySmall: head.displaySmall,
    headlineLarge: head.headlineLarge, headlineMedium: head.headlineMedium, headlineSmall: head.headlineSmall,
    titleLarge: head.titleLarge?.copyWith(fontWeight: FontWeight.w700),
  ).apply(bodyColor: dark ? const Color(0xFFF6F4EE) : const Color(0xFF121212), displayColor: dark ? const Color(0xFFF6F4EE) : const Color(0xFF121212));
  return ThemeData(
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: CupertinoPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
    }),
    useMaterial3: true,
    colorScheme: scheme,
    textTheme: text,
    fontFamily: GoogleFonts.ibmPlexSansArabic().fontFamily,
    dividerColor: dark ? const Color(0xFF2C2C2C) : const Color(0xFFE4E2DA),
    hintColor: dark ? const Color(0xFF9DA7B8) : const Color(0xFF5C636E),
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: dark ? Colors.white : kBlack,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: GoogleFonts.notoKufiArabic(fontSize: 19, fontWeight: FontWeight.w800, color: dark ? Colors.white : kBlack),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(backgroundColor: kYellow, foregroundColor: Color(0xFF121212), shape: StadiumBorder()),
    snackBarTheme: SnackBarThemeData(behavior: SnackBarBehavior.floating, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
    cardTheme: CardThemeData(
      color: dark ? const Color(0xFF1C1C1C) : Colors.white,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: dark ? const Color(0xFF2C2C2C) : const Color(0xFFE4E2DA)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: kYellow,
        foregroundColor: kBlack,
        minimumSize: const Size.fromHeight(48),
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    chipTheme: ChipThemeData(
      selectedColor: kYellow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF1A1A1A) : const Color(0xFFF2F3F5),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
    ),
  );
}
