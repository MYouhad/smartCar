import 'dart:io';
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/app/theme/app_theme.dart';
import 'package:smartcar/app/theme/app_typography.dart';
import 'package:smartcar/features/authentication/presentation/pages/login_page.dart';
import 'package:smartcar/features/authentication/presentation/pages/register_page.dart';
import 'package:smartcar/features/ride_requests/ride_requests.dart';
import 'package:smartcar/features/vehicles/data/demo_vehicle_repository.dart';
import 'package:smartcar/features/vehicles/presentation/vehicle_provider.dart';
import 'package:smartcar/features/vehicles/presentation/vehicles_page.dart';

void main() {
  setUpAll(() async {
    if (const bool.fromEnvironment('SMARTCAR_CAPTURE_UI')) {
      final sdk = Platform.environment['FLUTTER_ROOT'];
      if (sdk != null) {
        final font = File([
          sdk,
          'bin',
          'cache',
          'artifacts',
          'material_fonts',
          'Roboto-Regular.ttf'
        ].join(Platform.pathSeparator));
        if (await font.exists()) {
          final bytes = ByteData.sublistView(await font.readAsBytes());
          for (final name in [
            'BeVietnamPro',
            'Be Vietnam Pro',
            'BricolageGrotesque',
            'Bricolage Grotesque',
            AppTypography.displayLg.fontFamily!,
            AppTypography.headlineLg.fontFamily!,
            AppTypography.headlineMd.fontFamily!,
            AppTypography.headlineSm.fontFamily!,
            AppTypography.bodyLg.fontFamily!,
            AppTypography.bodyMd.fontFamily!,
            AppTypography.bodySm.fontFamily!,
            AppTypography.labelMd.fontFamily!,
            AppTypography.labelSm.fontFamily!,
            AppTypography.caption.fontFamily!,
          ]) {
            await (FontLoader(name)..addFont(Future.value(bytes))).load();
          }
        }
        final icons = File([
          sdk,
          'bin',
          'cache',
          'artifacts',
          'material_fonts',
          'MaterialIcons-Regular.otf'
        ].join(Platform.pathSeparator));
        if (await icons.exists()) {
          await (FontLoader('MaterialIcons')
                ..addFont(Future.value(
                    ByteData.sublistView(await icons.readAsBytes()))))
              .load();
        }
      }
    }
  });
  for (final entry in <String, Widget>{
    'login': const LoginPage(),
    'register': const RegisterPage(),
    'request': const PublishRideRequestPage(),
    'vehicles': const VehiclesPage()
  }.entries) {
    testWidgets(['dark purple screen renders: ', entry.key].join(),
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(RepaintBoundary(
          key: const ValueKey('screen'),
          child: ProviderScope(
              overrides: [
                vehicleRepositoryProvider.overrideWithValue(
                    DemoVehicleRepository(initialVehicles: []))
              ],
              child: MaterialApp(
                  debugShowCheckedModeBanner: false,
                  theme: AppTheme.dark,
                  home: entry.value))));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final scaffold = find.byType(Scaffold).first;
      expect(Theme.of(tester.element(scaffold)).brightness, Brightness.dark);
      if (const bool.fromEnvironment('SMARTCAR_CAPTURE_UI')) {
        final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const ValueKey('screen')));
        await tester.runAsync(() async {
          final image = await boundary.toImage(pixelRatio: 1);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          await File(
                  ['../backend/.test-output/purple-', entry.key, '.png'].join())
              .writeAsBytes(data!.buffer.asUint8List());
          image.dispose();
        });
      }
      await tester.pumpWidget(const SizedBox());
    });
  }
}
