import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'app_theme.dart';

/// Legacy booking aliases use the same palette as the rest of SmartCar.
abstract final class CampusTheme {
  static const primary = AppColors.primary;
  static const bright = AppColors.secondary;
  static const surface = AppColors.surface;
  static const ink = AppColors.onSurface;
  static const muted = AppColors.onSurfaceVariant;
  static const container = AppColors.surfaceContainerLow;
  static const containerHigh = AppColors.surfaceContainerHigh;
  static const stroke = AppColors.outlineVariant;
  static const error = AppColors.error;
  static ThemeData theme(Brightness brightness) => AppTheme.dark;
}
