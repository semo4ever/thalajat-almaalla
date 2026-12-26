import 'package:flutter/material.dart';

class AppTheme {
  static const royal = Color(0xff1769aa);
  static const deep = Color(0xff0d47a1);
  static const ice = Color(0xffdff3ff);
  static const pale = Color(0xfff5f9fd);
  static const ink = Color(0xff16324f);

  static ThemeData get theme => ThemeData(
        useMaterial3: true,
        fontFamily: null,
        scaffoldBackgroundColor: pale,
        colorScheme: ColorScheme.fromSeed(seedColor: royal, brightness: Brightness.light),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: deep,
          elevation: 0,
          centerTitle: true,
          titleTextStyle: TextStyle(color: deep, fontSize: 20, fontWeight: FontWeight.w800),
        ),
        cardTheme: CardThemeData(
          color: Colors.white,
          elevation: 2,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xffd5e5f3))),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: Color(0xffd5e5f3))),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: const BorderSide(color: royal, width: 2)),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: royal,
            foregroundColor: Colors.white,
            minimumSize: const Size(64, 52),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          ),
        ),
      );

  static BoxDecoration backgroundCard = const BoxDecoration(
    gradient: LinearGradient(colors: [deep, royal, Color(0xff54b8ff)], begin: Alignment.topRight, end: Alignment.bottomLeft),
  );
}
