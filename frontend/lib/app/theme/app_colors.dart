import 'package:flutter/material.dart';

/// Shared dark-purple palette for every SmartCar screen.
abstract final class AppColors {
  // Brand & Accent Colors
  static const primary = Color(0xFF7040C8);
  static const onPrimary = Color(0xFFFFFFFF);
  static const primaryContainer = Color(0xFF342248);
  static const onPrimaryContainer = Color(0xFFC6AAFF);
  static const inversePrimary = Color(0xFFC6AAFF);

  static const secondary = Color(0xFF9565F0);
  static const onSecondary = surface;
  static const secondaryContainer = Color(0xFF342248);
  static const onSecondaryContainer = Color(0xFFF5F0FF);

  static const tertiary = Color(0xFFC6AAFF);
  static const onTertiary = surface;
  static const tertiaryContainer = Color(0xFF45325B);
  static const onTertiaryContainer = Color(0xFFF5F0FF);

  // Surfaces & Backgrounds
  static const background = Color(0xFF160B24);
  static const onBackground = Color(0xFFF5F0FF);
  static const surface = Color(0xFF160B24);
  static const onSurface = Color(0xFFF5F0FF);
  static const onSurfaceVariant = Color(0xFFB9ADC9);

  static const surfaceDim = Color(0xFF10061B);
  static const surfaceBright = Color(0xFF160B24);
  static const surfaceContainerLowest = Color(0xFF1E1030);
  static const surfaceContainerLow = Color(0xFF28183B);
  static const surfaceContainer = Color(0xFF28183B);
  static const surfaceContainerHigh = Color(0xFF342248);
  static const surfaceContainerHighest = Color(0xFF45325B);
  static const surfaceVariant = Color(0xFF45325B);

  // Inverse Surfaces
  static const inverseSurface = Color(0xFFF5F0FF);
  static const inverseOnSurface = Color(0xFF160B24);

  // Outlines & Borders
  static const outline = Color(0xFFB9ADC9);
  static const outlineVariant = Color(0xFF45325B);
  static const surfaceStroke = Color(0xFF45325B);

  // Status & Error
  static const error = Color(0xFFFFB4AB);
  static const onError = surface;
  static const errorContainer = Color(0xFF43242D);
  static const onErrorContainer = Color(0xFFFFDAD6);
  static const success = Color(0xFF22C55E);
  static const warning = Color(0xFFF59E0B);

  // Fixed Tonal Colors
  static const primaryFixed = Color(0xFFC6AAFF);
  static const primaryFixedDim = Color(0xFFC6AAFF);
  static const onPrimaryFixed = Color(0xFF211137);
  static const onPrimaryFixedVariant = Color(0xFF45325B);

  static const secondaryFixed = Color(0xFFC6AAFF);
  static const secondaryFixedDim = Color(0xFFA986FF);
  static const onSecondaryFixed = Color(0xFF211137);
  static const onSecondaryFixedVariant = Color(0xFF45325B);

  static const tertiaryFixed = Color(0xFFC6AAFF);
  static const tertiaryFixedDim = Color(0xFFA986FF);
  static const onTertiaryFixed = Color(0xFF211137);
  static const onTertiaryFixedVariant = Color(0xFF45325B);

  // Canvas Mobile Gradient
  static const canvasGradientTop = Color(0xFF1E1030);
  static const canvasGradientMid = Color(0xFF160B24);
  static const canvasGradientBottom = Color(0xFF10061B);

  // Aliases for onboarding & components
  static const brandPurple = primary;
  static const brandIndigo = primary;
  static const gradientTop = canvasGradientTop;
  static const gradientMid = canvasGradientMid;
  static const gradientBottom = canvasGradientBottom;
  static const cardGradientStart = Color(0xFF28183B);
  static const cardGradientMid = Color(0xFF342248);
  static const cardGradientEnd = Color(0xFF28183B);
}
