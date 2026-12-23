import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

// ===== Brand: black and gold =====
const kGold = Color(0xFFC9A227);
const kGoldDark = Color(0xFFA8851A);
const kBronze = Color(0xFF8B6B3E);
const kNavy = Color(0xFF14110D); // soft black

// ===== Neutral surfaces =====
const kInk = Color(0xFF18181B);
const kMuted = Color(0xFF71717A);
const kLine = Color(0xFFE8E8EB);
const kBg = Color(0xFFFFFFFF);
const kSurface2 = Color(0xFFF6F6F7);

// ===== Old names, remapped (do NOT delete) =====
const kBlue = kGold;
const kBlueDark = kInk;
const kBlueSoft = kSurface2;
const kYellow = kGold;
const kYellowSoft = Color(0xFFFBF6E3);
const kOrange = kGold;

// ===== Status =====
const kInfo = Color(0xFF2F6FDB);
const kOk = Color(0xFF12A36B);
const kBad = Color(0xFFDC2626);

const softShadow = <BoxShadow>[]; // flat design: borders only

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(seedColor: kGold).copyWith(
    primary: kGold,
    onPrimary: kNavy,
    secondary: kBronze,
    surface: Colors.white,
    onSurface: kInk,
  );
  final r8 = RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));
  OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide(color: c, width: w),
      );

  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: kBg,
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.white,
      foregroundColor: kInk,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: Colors.transparent,
      centerTitle: false,
      shape: Border(bottom: BorderSide(color: kLine)),
      systemOverlayStyle: SystemUiOverlayStyle.dark,
    ),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: Colors.white,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      border: border(kLine),
      enabledBorder: border(kLine),
      focusedBorder: border(kGold, 1.6),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 44),
        shape: r8,
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 44),
        shape: r8,
        foregroundColor: kInk,
        side: const BorderSide(color: kLine),
        textStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(shape: r8, foregroundColor: kBronze),
    ),
    chipTheme: ChipThemeData(
      shape: r8,
      side: const BorderSide(color: kLine),
      backgroundColor: Colors.white,
      selectedColor: kGold,
      showCheckmark: false,
      labelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: kInk),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: kGold,
      foregroundColor: kNavy,
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dividerTheme: const DividerThemeData(color: kLine, thickness: 1),
  );
}