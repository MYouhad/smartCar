import 'package:flutter/material.dart';

abstract final class CampusTheme {
  static const primary = Color(0xff0061a7);
  static const bright = Color(0xff0096ff);
  static const surface = Color(0xfff4faff);
  static const ink = Color(0xff111d23);
  static const muted = Color(0xff3f4753);
  static const container = Color(0xffe9f6fd);
  static const containerHigh = Color(0xffddeaf2);
  static const stroke = Color(0xffbfc7d5);
  static const error = Color(0xffb3261e);

  static ThemeData theme(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final colors = ColorScheme.fromSeed(
      seedColor: bright,
      brightness: brightness,
      surface: dark ? const Color(0xff102433) : surface,
      error: dark ? const Color(0xffffb4ab) : error,
    );
    return ThemeData(
      colorScheme: colors,
      scaffoldBackgroundColor: colors.surface,
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surface,
        foregroundColor: dark ? colors.onSurface : ink,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark ? const Color(0xff19364c) : Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: stroke),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: stroke),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: const BorderSide(color: bright, width: 1.5),
        ),
      ),
    );
  }
}
