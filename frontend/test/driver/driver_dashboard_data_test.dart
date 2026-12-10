import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/driver/presentation/pages/driver_home_page.dart';
import 'package:smartcar/features/trips/data/repositories/demo_trip_repository.dart';
import 'package:smartcar/features/trips/domain/entities/publish_trip.dart';
import 'package:smartcar/features/trips/domain/entities/trip.dart';
import 'package:smartcar/features/trips/presentation/providers/trip_provider.dart';
import 'package:smartcar/features/vehicles/data/demo_vehicle_repository.dart';
import 'package:smartcar/features/vehicles/domain/vehicle.dart';
import 'package:smartcar/features/vehicles/presentation/vehicle_provider.dart';

class _VehiclesWithFirstAttempt extends DemoVehicleRepository {
  final firstAttempt = Completer<List<Vehicle>>();
  int attempts = 0;

  @override
  Future<List<Vehicle>> list() =>
      attempts++ == 0 ? firstAttempt.future : super.list();
}

void main() {
  testWidgets(
      'shows the active trip, the next countdown and the live vehicle count at 320 px',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 700);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    Trip trip(String id, TripStatus status, Duration offset) => Trip(
          id: id,
          status: status,
          availableSeats: 1,
          details: PublishTrip(
            origin: 'Départ $id',
            destination: 'Campus',
            departureAt: DateTime.now().add(offset),
            vehicleId: 'dacia',
            seats: 2,
          ),
        );

    final vehicles = _VehiclesWithFirstAttempt();
    await tester.pumpWidget(ProviderScope(
      overrides: [
        vehicleRepositoryProvider.overrideWithValue(vehicles),
        tripRepositoryProvider
            .overrideWithValue(DemoTripRepository(initialTrips: [
          trip('actif', TripStatus.inProgress, const Duration(hours: -1)),
          trip('suivant', TripStatus.published, const Duration(hours: 1)),
          trip('terminé', TripStatus.completed, const Duration(hours: -2)),
        ])),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: const DriverHomePage(driverName: 'Salma'),
      ),
    ));
    await tester.pump();
    expect(find.text('Loading vehicles…'), findsOneWidget);
    vehicles.firstAttempt.completeError(StateError('API indisponible'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Salam,'), findsNothing);
    expect(find.text('Départ actif'), findsOneWidget);
    expect(find.text('1 seat available'), findsOneWidget);
    expect(find.textContaining('Next departure in'), findsOneWidget);
    expect(find.text('Completed'), findsOneWidget);
    expect(find.text('Demo data'), findsNothing);
    final retry = find.text('Vehicles unavailable · Try again');
    await tester.ensureVisible(retry);
    await tester.tap(retry);
    await tester.pumpAndSettle();
    expect(find.text('1 vehicle'), findsOneWidget);

    final container =
        ProviderScope.containerOf(tester.element(find.byType(DriverHomePage)));
    await container.read(vehiclesProvider.notifier).delete('dacia');
    await tester.pumpAndSettle();
    expect(find.text('0 vehicles'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
