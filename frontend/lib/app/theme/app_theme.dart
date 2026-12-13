import 'package:flutter/material.dart';
import 'app_colors.dart';
import 'app_typography.dart';

/// One appearance across passenger, driver and account flows.
abstract final class AppTheme {
  // Compatibility for existing callers; SmartCar always uses the shared dark UI.
  static ThemeData get light => dark;
  static ThemeData get dark {
    const colors = ColorScheme(
      brightness: Brightness.dark,
      primary: AppColors.inversePrimary,
      onPrimary: AppColors.onPrimaryContainer,
      primaryContainer: AppColors.primaryContainer,
      onPrimaryContainer: AppColors.onPrimaryContainer,
      secondary: AppColors.secondary,
      onSecondary: AppColors.onSecondary,
      secondaryContainer: AppColors.secondaryContainer,
      onSecondaryContainer: AppColors.onSecondaryContainer,
      tertiary: AppColors.tertiary,
      onTertiary: AppColors.onTertiary,
      tertiaryContainer: AppColors.tertiaryContainer,
      onTertiaryContainer: AppColors.onTertiaryContainer,
      error: AppColors.error,
      onError: AppColors.surface,
      errorContainer: AppColors.errorContainer,
      onErrorContainer: AppColors.onErrorContainer,
      surface: AppColors.surface,
      onSurface: AppColors.onSurface,
      onSurfaceVariant: AppColors.onSurfaceVariant,
      outline: AppColors.outline,
      outlineVariant: AppColors.outlineVariant,
      surfaceContainerLowest: AppColors.surfaceContainerLowest,
      surfaceContainerLow: AppColors.surfaceContainerLow,
      surfaceContainer: AppColors.surfaceContainer,
      surfaceContainerHigh: AppColors.surfaceContainerHigh,
      surfaceContainerHighest: AppColors.surfaceContainerHighest,
      inverseSurface: AppColors.inverseSurface,
      onInverseSurface: AppColors.inverseOnSurface,
      inversePrimary: AppColors.primary,
    );
    final border = OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.surfaceStroke));
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colors,
      scaffoldBackgroundColor: AppColors.background,
      canvasColor: AppColors.surface,
      fontFamily: AppTypography.fontBody,
      textTheme: TextTheme(
        displayLarge: AppTypography.displayLg,
        headlineLarge: AppTypography.headlineLg,
        headlineMedium: AppTypography.headlineMd,
        headlineSmall: AppTypography.headlineSm,
        bodyLarge: AppTypography.bodyLg,
        bodyMedium: AppTypography.bodyMd,
        bodySmall: AppTypography.bodySm,
        labelLarge: AppTypography.labelMd,
        labelMedium: AppTypography.labelSm,
        labelSmall: AppTypography.caption,
      ).apply(
          bodyColor: AppColors.onSurface, displayColor: AppColors.onSurface),
      appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.onSurface,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0),
      cardTheme: CardThemeData(
          color: AppColors.surfaceContainerLow,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: const BorderSide(color: AppColors.surfaceStroke))),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.surfaceContainerHigh,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: border,
        enabledBorder: border,
        focusedBorder: border.copyWith(
            borderSide:
                const BorderSide(color: AppColors.inversePrimary, width: 1.5)),
        disabledBorder: border,
        errorBorder: border.copyWith(
            borderSide: const BorderSide(color: AppColors.error)),
        hintStyle:
            AppTypography.bodyMd.copyWith(color: AppColors.onSurfaceVariant),
        labelStyle:
            AppTypography.bodyMd.copyWith(color: AppColors.onSurfaceVariant),
        helperStyle: AppTypography.caption,
        counterStyle: AppTypography.caption,
        prefixIconColor: AppColors.onSurfaceVariant,
        suffixIconColor: AppColors.onSurfaceVariant,
      ),
      filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              disabledBackgroundColor: AppColors.surfaceContainerHigh,
              disabledForegroundColor: AppColors.onSurfaceVariant,
              minimumSize: const Size(0, 48),
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              shape: const StadiumBorder())),
      elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.onPrimary,
              elevation: 0,
              minimumSize: const Size(0, 48),
              shape: const StadiumBorder())),
      outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.inversePrimary,
              side: const BorderSide(color: AppColors.outlineVariant),
              minimumSize: const Size(0, 48),
              shape: const StadiumBorder())),
      textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
              foregroundColor: AppColors.inversePrimary,
              minimumSize: const Size(0, 44))),
      iconTheme: const IconThemeData(color: AppColors.onSurfaceVariant),
      dialogTheme: DialogThemeData(
          backgroundColor: AppColors.surfaceContainerLow,
          surfaceTintColor: Colors.transparent,
          titleTextStyle: AppTypography.headlineSm,
          contentTextStyle: AppTypography.bodyMd,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24))),
      bottomSheetTheme: const BottomSheetThemeData(
          backgroundColor: AppColors.surfaceContainerLow,
          modalBackgroundColor: AppColors.surfaceContainerLow,
          surfaceTintColor: Colors.transparent,
          showDragHandle: true),
      drawerTheme: const DrawerThemeData(
          backgroundColor: AppColors.surface,
          surfaceTintColor: Colors.transparent),
      popupMenuTheme: const PopupMenuThemeData(
          color: AppColors.surfaceContainerHigh,
          surfaceTintColor: Colors.transparent),
      dropdownMenuTheme: DropdownMenuThemeData(
          menuStyle: const MenuStyle(
              backgroundColor:
                  WidgetStatePropertyAll(AppColors.surfaceContainerHigh)),
          textStyle: AppTypography.bodyMd.copyWith(color: AppColors.onSurface)),
      snackBarTheme: const SnackBarThemeData(
          backgroundColor: AppColors.surfaceContainerHigh,
          contentTextStyle: TextStyle(color: AppColors.onSurface),
          actionTextColor: AppColors.inversePrimary,
          behavior: SnackBarBehavior.floating),
      dividerTheme:
          const DividerThemeData(color: AppColors.outlineVariant, thickness: 1),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
          color: AppColors.inversePrimary,
          linearTrackColor: AppColors.surfaceContainerHigh),
      textSelectionTheme: TextSelectionThemeData(
          cursorColor: AppColors.inversePrimary,
          selectionColor: AppColors.secondary.withValues(alpha: .35),
          selectionHandleColor: AppColors.inversePrimary),
      datePickerTheme: const DatePickerThemeData(
          backgroundColor: AppColors.surfaceContainerLow,
          surfaceTintColor: Colors.transparent,
          headerForegroundColor: AppColors.onSurface),
      timePickerTheme: const TimePickerThemeData(
          backgroundColor: AppColors.surfaceContainerLow,
          dialBackgroundColor: AppColors.surfaceContainerHigh,
          dialHandColor: AppColors.secondary,
          entryModeIconColor: AppColors.inversePrimary),
      chipTheme: ChipThemeData(
          backgroundColor: AppColors.surfaceContainerHigh,
          selectedColor: AppColors.primaryContainer,
          labelStyle: AppTypography.labelSm,
          side: const BorderSide(color: AppColors.outlineVariant)),
    );
  }
}
