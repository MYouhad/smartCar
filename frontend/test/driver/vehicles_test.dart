import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:smartcar/features/vehicles/data/demo_vehicle_repository.dart';
import 'package:smartcar/features/vehicles/domain/vehicle.dart';
import 'package:smartcar/features/vehicles/presentation/vehicle_images.dart';
import 'package:smartcar/features/vehicles/presentation/vehicle_provider.dart';
import 'package:smartcar/features/vehicles/presentation/vehicles_page.dart';

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  Future<void> open(WidgetTester tester, VehicleRepository repository) =>
      tester.pumpWidget(ProviderScope(
        overrides: [vehicleRepositoryProvider.overrideWithValue(repository)],
        child: const MaterialApp(home: VehiclesPage(isDemo: true)),
      ));

  testWidgets('shows verification badges and the rejection reason in detail',
      (tester) async {
    final details = DemoVehicleRepository.samples.single.details;
    final repository = DemoVehicleRepository(initialVehicles: [
      Vehicle(
          id: 'pending',
          details: details,
          verificationStatus: VehicleVerificationStatus.pending),
      Vehicle(
          id: 'approved',
          details: details,
          verificationStatus: VehicleVerificationStatus.approved),
      Vehicle(
          id: 'rejected',
          details: details,
          verificationStatus: VehicleVerificationStatus.rejected,
          rejectionReason: 'Carte grise illisible'),
    ]);
    await open(tester, repository);
    await tester.pumpAndSettle();
    expect(find.text('Pending review'), findsOneWidget);
    expect(find.text('Approved'), findsOneWidget);
    expect(find.text('Carte grise illisible'), findsNothing);
    await tester.scrollUntilVisible(find.text('Declined'), 150);
    await tap(tester, find.text('Declined'));
    expect(find.text('Vehicle verification'), findsOneWidget);
    expect(find.text('Declined'), findsOneWidget);
    expect(find.text('Carte grise illisible'), findsOneWidget);
  });

  testWidgets('validates the Moroccan plate and saves and edits manual data',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 620);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final repository = DemoVehicleRepository(initialVehicles: []);
    await open(tester, repository);
    await tester.pumpAndSettle();
    expect(find.text('No vehicles yet'), findsOneWidget);
    await tap(tester, find.text('Add a vehicle'));
    final submit = find.text('Add vehicle');
    await tap(tester, submit);
    expect(find.text('Enter the registration number, letter, and region code.'),
        findsOneWidget);
    expect(await repository.list(), isEmpty);

    for (final (index, value) in ['Renault', 'Clio', '2021', 'Bleue'].indexed) {
      final field = find.byType(TextFormField).at(index);
      await tester.ensureVisible(field);
      await tester.enterText(field, value);
      await tester.pumpAndSettle();
    }
    await tester.enterText(find.byKey(const ValueKey('Number')), '12345');
    await tap(tester, find.byKey(const ValueKey('plate-letter')));
    await tap(tester, find.text('ب').last);
    await tester.enterText(find.byKey(const ValueKey('Region code')), '33');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tap(tester, submit);
    expect(find.text('Vehicle saved'), findsOneWidget);
    expect((await repository.list()).single.details.registrationNumber,
        '12345 | ب | 33');
    expect((await repository.list()).single.details.year, 2021);
    await tap(tester, find.text('Done'));
    await tap(tester, find.text('Renault Clio'));
    expect(find.text('4 places'), findsOneWidget);
    expect(find.text('Passenger capacity'), findsOneWidget);
    expect(find.text('Bleue'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tap(tester, find.text('Edit'));
    await tester.enterText(find.byType(TextFormField).at(1), 'Captur');
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tap(tester, find.byType(DropdownButton<int>));
    await tap(tester, find.text('5 places').last);
    await tap(tester, find.text('Save'));
    await tap(tester, find.text('Done'));
    expect((await repository.list()).single.details.passengerCapacity, 5);
    expect(find.text('Renault Captur'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Renault Captur'), findsOneWidget);
  });

  testWidgets('picks and replaces images without changing the vehicle fields',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final car = base64Decode(_pixel);
    final registration = base64Decode(_pixel);
    final replacement = base64Decode(_pixel);
    final images = [registration, replacement, car].iterator;
    final sources = <ImageSource>[];
    final scan = Completer<void>();
    final repository = DemoVehicleRepository();

    await tester.pumpWidget(ProviderScope(
      overrides: [
        vehicleRepositoryProvider.overrideWithValue(repository),
        vehicleImagePickerProvider.overrideWithValue(
          (source, {required maxDimension}) async {
            sources.add(source);
            if (sources.length == 1) await scan.future;
            return images.moveNext() ? images.current : null;
          },
        ),
      ],
      child: const MaterialApp(home: VehiclesPage(isDemo: true)),
    ));
    await tester.pumpAndSettle();

    await tap(tester, find.text('Dacia Logan'));
    await tap(tester, find.text('Edit'));
    final scanner = find.text('Scan');
    final gallery = find.text('Replace from gallery');
    expect(tester.getTopLeft(scanner).dy,
        lessThan(tester.getTopLeft(find.text('Make *')).dy));
    await tester.tap(scanner);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Preparing image…'), findsOneWidget);
    scan.complete();
    await tester.pumpAndSettle();
    expect(find.text('Scan again'), findsOneWidget);
    await tap(tester, gallery);
    await tap(tester, find.text('Take a photo'));
    await tap(tester, find.text('Save'));
    await tap(tester, find.text('Done'));

    expect(
        sources, [ImageSource.camera, ImageSource.gallery, ImageSource.camera]);
    final saved = (await repository.list()).single.details;
    expect(saved.make, 'Dacia');
    expect(saved.model, 'Logan');
    expect(saved.registrationNumber, '12345 | A | 1');
    expect(saved.year, isNull);
    expect(saved.photo, same(car));
    expect(saved.registrationPhoto, same(replacement));
    final enlarged = find.bySemanticsLabel('Agrandir : Vehicle registration');
    await tap(tester, enlarged);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tap(tester, find.byTooltip('Close preview'));

    await tap(tester, find.text('Edit'));
    await tap(tester, find.byTooltip('Remove vehicle registration'));
    await tap(tester, find.text('Save'));
    await tap(tester, find.text('Done'));
    expect((await repository.list()).single.details.registrationPhoto, isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Vehicle photo'), findsOneWidget);
  });

  testWidgets('deletes only after confirmation', (tester) async {
    await open(tester, DemoVehicleRepository());
    await tester.pumpAndSettle();
    await tap(tester, find.text('Dacia Logan'));
    await tap(tester, find.text('Delete'));
    await tap(tester, find.text('Cancel'));
    expect(find.text('Dacia Logan'), findsOneWidget);
    await tap(tester, find.text('Delete'));
    await tap(tester, find.text('Confirm deletion'));
    expect(find.text('No vehicles yet'), findsOneWidget);
  });

  testWidgets('shows loading, then error, and can retry', (tester) async {
    final repository = _RetryRepository();
    await open(tester, repository);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    repository.firstRequest.completeError(StateError('Demo failure'));
    await tester.pumpAndSettle();
    expect(find.text('Could not load your vehicles'), findsOneWidget);
    await tap(tester, find.text('Try again'));
    expect(find.text('Dacia Logan'), findsOneWidget);
  });
}

class _RetryRepository extends DemoVehicleRepository {
  final firstRequest = Completer<List<Vehicle>>();
  bool _first = true;

  @override
  Future<List<Vehicle>> list() {
    if (!_first) return super.list();
    _first = false;
    return firstRequest.future;
  }
}

const _pixel =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNgYAAAAAMAASsJTYQAAAAASUVORK5CYII=';
