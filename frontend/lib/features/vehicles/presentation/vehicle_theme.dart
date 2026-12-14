import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/app_typography.dart';

const driverSurface = AppColors.surface;
const driverText = AppColors.onSurface;
const driverAccent = AppColors.primary;
const driverOnAccent = AppColors.onPrimary;
const driverHighlight = AppColors.surfaceContainerHigh;
const driverOutline = AppColors.surfaceStroke;
const driverError = AppColors.error;
const driverPageMargin = 16.0;
const driverSectionGap = 12.0;
const driverActionHeight = 48.0;
const driverActionGradient =
    LinearGradient(colors: [Color(0xFF9344DB), driverAccent]);
const driverCanvasGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [
    AppColors.surfaceContainerLowest,
    driverSurface,
  ],
);
const driverFrostedSurface = driverSurface;

ThemeData driverTheme() {
  final theme = AppTheme.dark;
  final text = theme.textTheme;
  return theme.copyWith(
    scaffoldBackgroundColor: driverSurface,
    colorScheme: theme.colorScheme,
    cardTheme: theme.cardTheme.copyWith(
      elevation: 0,
      shadowColor: driverAccent.withValues(alpha: .15),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: driverOutline),
      ),
    ),
    appBarTheme: theme.appBarTheme.copyWith(
      backgroundColor: driverSurface,
      foregroundColor: driverText,
      centerTitle: true,
      scrolledUnderElevation: 0,
    ),
    textTheme: text.copyWith(
      displaySmall: text.displayLarge,
      titleLarge: text.headlineMedium,
      titleMedium: text.headlineSmall,
      titleSmall: text.headlineSmall,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        foregroundColor: driverOnAccent,
        backgroundColor: driverAccent,
        minimumSize: const Size(0, driverActionHeight),
        textStyle: AppTypography.labelMd.copyWith(fontWeight: FontWeight.w700),
      ).copyWith(
        backgroundBuilder: (context, states, child) =>
            states.contains(WidgetState.disabled)
                ? child!
                : DecoratedBox(
                    decoration: const BoxDecoration(
                      gradient: driverActionGradient,
                      borderRadius: BorderRadius.all(Radius.circular(32)),
                    ),
                    child: child,
                  ),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: driverText,
        backgroundColor: AppColors.surfaceContainerLowest,
        side: const BorderSide(color: driverOutline),
        shape: const StadiumBorder(),
      ),
    ),
  );
}

/// A compact title banner for Driver screens that already have their own navigation.
class DriverSectionHeader extends StatelessWidget {
  const DriverSectionHeader(this.title, {super.key});

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text(title, style: AppTypography.headlineMd),
      );
}

class DriverIconTile extends StatelessWidget {
  const DriverIconTile(this.icon, {super.key, this.size = 40});

  final IconData icon;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: driverHighlight,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(icon, color: AppColors.inversePrimary, size: 20),
      );
}

class DriverCard extends StatelessWidget {
  const DriverCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = 16,
    this.color,
  });

  final Widget child;
  final VoidCallback? onTap;
  final double padding;
  final Color? color;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        color: color,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: EdgeInsets.all(padding), child: child),
        ),
      );
}
