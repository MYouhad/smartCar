import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/trips/data/repositories/demo_trip_repository.dart';
import 'package:smartcar/features/trips/presentation/pages/publish_trip_page.dart';
import 'package:smartcar/features/trips/presentation/providers/trip_provider.dart';
import 'package:smartcar/features/vehicles/data/demo_vehicle_repository.dart';
import 'package:smartcar/features/vehicles/domain/vehicle.dart';
import 'package:smartcar/features/vehicles/presentation/vehicle_provider.dart';

const compact = Vehicle(
  id: 'compact',
  details: (
    make: 'Renault',
    model: 'Clio',
    color: 'Bleue',
    year: null,
    registrationNumber: '67890 | ب | 33',
    passengerCapacity: 2,
    photo: null,
    registrationPhoto: null,
  ),
);

Future<void> tap(WidgetTester tester, Finder target) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<DemoTripRepository> open(WidgetTester tester, List<Vehicle> vehicles,
    {bool isPreview = true}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 620);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final trips = DemoTripRepository();
  await tester.pumpWidget(ProviderScope(
    overrides: [
      vehicleRepositoryProvider
          .overrideWithValue(DemoVehicleRepository(initialVehicles: vehicles)),
      tripRepositoryProvider.overrideWithValue(trips),
    ],
    child: MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: PublishTripPage(isPreview: isPreview),
    ),
  ));
  await tester.pumpAndSettle();
  return trips;
}

void main() {
  testWidgets('only allows approved vehicles for publication in the Driver app',
      (tester) async {
    final details = DemoVehicleRepository.samples.single.details;
    final pending = Vehicle(
        id: 'pending',
        details: details,
        verificationStatus: VehicleVerificationStatus.pending);
    final rejected = Vehicle(
        id: 'rejected',
        details: details,
        verificationStatus: VehicleVerificationStatus.rejected);
    await open(tester, [pending, rejected], isPreview: false);
    expect(find.text('No approved vehicles available'), findsOneWidget);
    expect(find.text('Dacia Logan'), findsNothing);
  });

  testWidgets('validates, swaps locations and publishes with vehicle capacity',
      (tester) async {
    final repository =
        await open(tester, [...DemoVehicleRepository.samples, compact]);
    final publish = find.text('Publish trip');
    final origin = find.byKey(const ValueKey('Departure'));
    final destination = find.byKey(const ValueKey('Destination'));

    await tap(tester, publish);
    expect(find.text('Departure is required.'), findsOneWidget);
    expect(repository.publishedTrips, isEmpty);
    await tester.ensureVisible(origin);
    await tester.enterText(origin, 'Campus');
    await tester.enterText(destination, 'campus');
    await tap(tester, publish);
    expect(find.text('Choose a different destination.'), findsOneWidget);
    expect(repository.publishedTrips, isEmpty);

    await tester.ensureVisible(destination);
    await tester.enterText(destination, 'Gare');
    await tap(tester, find.byTooltip('Swap locations'));
    expect(tester.widget<TextFormField>(origin).controller?.text, 'Gare');
    await tap(tester, find.byTooltip('Add 15 minutes'));
    expect(find.text('08:15'), findsOneWidget);
    await tap(tester, find.byTooltip('Choose a date'));
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tap(tester, find.text('Cancel'));

    await tap(tester, find.text('Changer ⇄'));
    await tap(tester, find.text('Renault Clio'));
    expect(find.text('Up to 30 DH for this trip'), findsOneWidget);
    final slider = find.byType(Slider);
    tester.widget<Slider>(slider).onChanged!(0);
    await tester.pumpAndSettle();
    expect(find.text('Free'), findsOneWidget);
    await tap(tester, publish);

    final saved = repository.publishedTrips.single.details;
    expect(saved.origin, 'Gare');
    expect(saved.destination, 'Campus');
    expect(saved.vehicleId, 'compact');
    expect(saved.seats, 2);
    expect(saved.departureAt.hour, 8);
    expect(saved.departureAt.minute, 15);
    expect(saved.contributionDh, isNull);
    expect(find.text('Saved to the local preview'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('selects exact minutes, keeps the steps and revalidates the date',
      (tester) async {
    await open(tester, DemoVehicleRepository.samples);
    await tap(tester, find.text('08:00'));
    expect(find.byType(TimePickerDialog), findsOneWidget);
    await tap(tester, find.byIcon(Icons.keyboard_outlined));
    final inputs = find.descendant(
      of: find.byType(TimePickerDialog),
      matching: find.byType(TextField),
    );
    await tester.enterText(inputs.at(0), '14');
    await tester.enterText(inputs.at(1), '37');
    await tap(tester, find.text('Select'));
    expect(find.text('14:37'), findsOneWidget);

    await tap(tester, find.byTooltip('Add 15 minutes'));
    expect(find.text('14:52'), findsOneWidget);
    await tap(tester, find.byTooltip('Subtract 15 minutes'));
    expect(find.text('14:37'), findsOneWidget);
    await tap(tester, find.text('14:37'));
    await tap(tester, find.text('Cancel'));
    expect(find.text('14:37'), findsOneWidget);

    await tap(tester, find.text('Today'));
    await tap(tester, find.text('14:37'));
    await tap(tester, find.byIcon(Icons.keyboard_outlined));
    await tester.enterText(inputs.at(0), '00');
    await tester.enterText(inputs.at(1), '00');
    await tap(tester, find.text('Select'));
    const invalid = 'Choose a future departure date and time.';
    expect(find.text(invalid), findsOneWidget);
    await tap(tester, find.text('Tomorrow'));
    expect(find.text(invalid), findsNothing);
  });
  testWidgets('requires a vehicle and opens its management in the preview',
      (tester) async {
    final repository = await open(tester, []);
    await tester.enterText(find.byKey(const ValueKey('Departure')), 'Gare');
    await tester.enterText(find.byKey(const ValueKey('Destination')), 'Campus');
    await tap(tester, find.text('Publish trip'));
    expect(find.text('Select a vehicle with available seats.'),
        findsOneWidget);
    expect(repository.publishedTrips, isEmpty);
    await tap(tester, find.text('Add'));
    expect(find.text('My Vehicles'), findsOneWidget);
  });
}
