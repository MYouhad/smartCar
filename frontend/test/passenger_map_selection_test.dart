import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/maps/data/datasources/mock_passenger_map_trips_data_source.dart';
import 'package:smartcar/features/maps/domain/entities/map_location.dart';
import 'package:smartcar/features/maps/domain/entities/passenger_map_selection.dart';

void main() {
  group('PassengerMapSelection', () {
    const pickup = MapLocation(latitude: 31.63, longitude: -7.98);
    const destination = MapLocation(latitude: 31.65, longitude: -8.0);
    const selection = PassengerMapSelection(
      pickupLabel: 'Pickup',
      pickupLocation: pickup,
      destinationLabel: 'Destination',
      destinationLocation: destination,
    );

    test('swaps pickup and destination labels and coordinates together', () {
      final swapped = selection.swapped();

      expect(swapped.pickupLabel, 'Destination');
      expect(swapped.pickupLocation?.latitude, destination.latitude);
      expect(swapped.pickupLocation?.longitude, destination.longitude);
      expect(swapped.destinationLabel, 'Pickup');
      expect(swapped.destinationLocation?.latitude, pickup.latitude);
      expect(swapped.destinationLocation?.longitude, pickup.longitude);
    });

    test('manual pickup entry clears only the pickup coordinate', () {
      final edited = selection.withPickup(
        label: 'Typed pickup',
        location: null,
      );

      expect(edited.pickupLabel, 'Typed pickup');
      expect(edited.pickupLocation, isNull);
      expect(edited.destinationLabel, 'Destination');
      expect(edited.destinationLocation?.latitude, destination.latitude);
    });

    test('clears either stop independently', () {
      final withoutPickup = selection.clearPickup();
      expect(withoutPickup.pickupLabel, isEmpty);
      expect(withoutPickup.pickupLocation, isNull);
      expect(withoutPickup.destinationLocation?.latitude, destination.latitude);

      final withoutDestination = selection.clearDestination();
      expect(withoutDestination.destinationLabel, isEmpty);
      expect(withoutDestination.destinationLocation, isNull);
      expect(withoutDestination.pickupLocation?.latitude, pickup.latitude);
    });
  });

  test('mock trips provide the complete map display contract', () {
    final trips = const MockPassengerMapTripsDataSource().getNearbyTrips();

    expect(trips, hasLength(3));
    for (final trip in trips) {
      expect(trip.id, startsWith('demo-trip-'));
      expect(trip.pickupLabel, isNotEmpty);
      expect(trip.destinationLabel, isNotEmpty);
      expect(trip.driverDisplayName, isNotEmpty);
      expect(trip.departureTime, isA<DateTime>());
      expect(trip.availableSeats, greaterThan(0));
      expect(trip.contribution, greaterThan(0));
      expect(trip.currencyCode, 'MAD');
    }
  });

  test('map coordinates are accepted only within valid geographic bounds', () {
    expect(const MapLocation(latitude: 31.6, longitude: -8.0).isValid, isTrue);
    expect(const MapLocation(latitude: 91, longitude: 0).isValid, isFalse);
    expect(const MapLocation(latitude: 0, longitude: 181).isValid, isFalse);
    expect(
        const MapLocation(latitude: double.nan, longitude: 0).isValid, isFalse);
  });
}
