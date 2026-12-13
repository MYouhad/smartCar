import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/app/theme/app_colors.dart';
import 'package:smartcar/app/theme/app_theme.dart';
import 'package:smartcar/app/theme/campus_theme.dart';
import 'package:smartcar/features/vehicles/presentation/vehicle_theme.dart';

void main() {
  test('passenger, booking and driver themes share the dark purple surfaces',
      () {
    for (final theme in [
      AppTheme.dark,
      AppTheme.light,
      driverTheme(),
      CampusTheme.theme(Brightness.light),
      CampusTheme.theme(Brightness.dark)
    ]) {
      expect(theme.brightness, Brightness.dark);
      expect(theme.scaffoldBackgroundColor, AppColors.surface);
      expect(theme.colorScheme.surface, AppColors.surface);
      expect(theme.colorScheme.onSurface.computeLuminance(), greaterThan(.7));
      expect(theme.inputDecorationTheme.fillColor!.computeLuminance(),
          lessThan(.1));
      expect(theme.cardTheme.color!.computeLuminance(), lessThan(.1));
      expect(
          theme.dialogTheme.backgroundColor!.computeLuminance(), lessThan(.1));
      expect(theme.bottomSheetTheme.backgroundColor!.computeLuminance(),
          lessThan(.1));
    }
  });
  test('main text, muted labels and button labels remain readable', () {
    double contrast(Color a, Color b) {
      final x = a.computeLuminance(), y = b.computeLuminance();
      return ((x > y ? x : y) + .05) / ((x < y ? x : y) + .05);
    }

    expect(contrast(AppColors.onSurface, AppColors.surfaceContainerLow),
        greaterThanOrEqualTo(4.5));
    expect(contrast(AppColors.onSurfaceVariant, AppColors.surfaceContainerHigh),
        greaterThanOrEqualTo(4.5));
    expect(contrast(AppColors.onPrimary, AppColors.primary),
        greaterThanOrEqualTo(4.5));
    expect(contrast(AppColors.onSecondary, AppColors.secondary),
        greaterThanOrEqualTo(4.5));
  });
  for (final platform in Brightness.values) {
    testWidgets('common controls stay dark on a system using $platform',
        (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = platform;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.pumpWidget(MaterialApp(
          theme: AppTheme.dark,
          darkTheme: AppTheme.dark,
          themeMode: ThemeMode.dark,
          home: Scaffold(
              appBar: AppBar(title: const Text('SmartCar')),
              body: ListView(padding: const EdgeInsets.all(16), children: [
                const Card(
                    child: Padding(
                        padding: EdgeInsets.all(16), child: Text('Your trip'))),
                const TextField(
                    decoration: InputDecoration(labelText: 'Destination')),
                FilledButton(onPressed: () {}, child: const Text('Continue')),
                Builder(
                    builder: (context) => TextButton(
                        onPressed: () => showDialog<void>(
                            context: context,
                            builder: (_) => const AlertDialog(
                                title: Text('Confirm trip'),
                                content: TextField(
                                    decoration:
                                        InputDecoration(labelText: 'Notes')))),
                        child: const Text('Open dialog'))),
              ]))));
      await tester.pumpAndSettle();
      final context = tester.element(find.byType(Scaffold));
      expect(Theme.of(context).brightness, Brightness.dark);
      expect(Theme.of(context).appBarTheme.backgroundColor, AppColors.surface);
      await tester.tap(find.text('Open dialog'));
      await tester.pumpAndSettle();
      expect(
          Theme.of(tester.element(find.byType(AlertDialog)))
              .dialogTheme
              .backgroundColor,
          AppColors.surfaceContainerLow);
      expect(tester.takeException(), isNull);
    });
  }
}
