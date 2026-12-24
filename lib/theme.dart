import 'package:flutter/material.dart';
import 'ui/motion.dart';

/// Paleta do Lunar.
const Color kBg = Color(0xff05060a); // fundo
const Color kCard = Color(0xff11131c); // cards e painéis
const Color kRim = Color(0x1fffffff); // borda sutil
const Color kInk = Color(0xffffffff); // texto
const Color kInkSoft = Color(0xffa3a7b5); // texto secundário
const Color kAccent = Color(0xff0a84ff); // destaque
const Color kOnline = Color(0xff30d158); // status online

ThemeData lunarTheme() => ThemeData(
      brightness: Brightness.dark,
      scaffoldBackgroundColor: kBg,
      pageTransitionsTheme: const PageTransitionsTheme(builders: {TargetPlatform.android: LunarTransitions()}),
      focusColor: const Color(0x22ffffff),
      colorScheme: const ColorScheme.dark(primary: kAccent, secondary: kAccent, surface: kCard),
      snackBarTheme: const SnackBarThemeData(
        backgroundColor: kCard,
        behavior: SnackBarBehavior.floating,
        contentTextStyle: TextStyle(color: kInk),
      ),
    );
