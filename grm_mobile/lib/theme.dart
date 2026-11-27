import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// ===== Brand palette (from the logo) =====
const kGold = Color(0xFFC9A227);
const kGoldDark = Color(0xFFA8851A);
const kBronze = Color(0xFF8B6B3E);

// ===== Old names, now remapped (do NOT delete) =====
const kBlue = kGold;
const kBlueDark = kGoldDark;
const kBlueSoft = Color(0xFFFAF6E6);
const kNavy = Color(0xFF14110D); // soft black
const kYellow = kGold;
const kYellowSoft = Color(0xFFFBF6E3);

// ===== Other purposes =====
const kInfo = Color(0xFF2F6FDB); // in progress
const kOk = Color(0xFF12A36B); // success
const kBad = Color(0xFFDC2626); // failed / delete / errors

const kInk = Color(0xFF1A1611);
const kMuted = Color(0xFF7A6F5D);
const kLine = Color(0xFFE6E0D2);
const kBg = Color(0xFFF5F5F5);

// Old name kept so the screens you didn't change follow the brand color.
const kOrange = kBlue;

const softShadow = [
  BoxShadow(color: Color(0x1214110D), blurRadius: 20, offset: Offset(0, 8)),
];

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: kGold).copyWith(
    primary: kGold,
    onPrimary: kNavy, // dark text on gold buttons
    secondary: kBronze,
    surface: Colors.white,
  );
  final r14 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c, width: w),
      );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: kBg,
    appBarTheme: const AppBarTheme(
      backgroundColor: kNavy,
      foregroundColor: Colors.white,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      systemOverlayStyle: SystemUiOverlayStyle.light,
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      border: border(kLine),
      enabledBorder: border(kLine),
      focusedBorder: border(kGold, 1.6),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 48),
        shape: r14,
        textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 46),
        shape: r14,
        foregroundColor: kInk,
        side: const BorderSide(color: kLine),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        shape: r14,
        foregroundColor: kBronze,
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    chipTheme: ChipThemeData(
      shape: const StadiumBorder(),
      side: const BorderSide(color: kLine),
      backgroundColor: Colors.white,
      selectedColor: kGold.withOpacity(0.25),
      showCheckmark: false,
      labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: kInk),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      elevation: 12,
      shadowColor: kNavy.withOpacity(0.25),
      height: 68,
      indicatorColor: kGold.withOpacity(0.3),
      labelBehavior: NavigationDestinationLabelBehavior.onlyShowSelected,
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: kGold,
      foregroundColor: kNavy,
      elevation: 4,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    dividerTheme: const DividerThemeData(color: kLine, thickness: 1),
  );
}