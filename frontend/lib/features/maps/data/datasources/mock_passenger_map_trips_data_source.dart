import '../../domain/entities/map_location.dart';
import '../../domain/entities/passenger_map_trip.dart';

/// Isolated demo records for the Passenger map preview.
///
/// Used only by the standalone preview. Never use for production discovery.
class MockPassengerMapTripsDataSource {
  const MockPassengerMapTripsDataSource();

  List<PassengerMapTrip> getNearbyTrips() {
    final now = DateTime.now();

    return List.unmodifiable([
      PassengerMapTrip(
        id: 'demo-trip-001',
        pickupLocation: const MapLocation(
          latitude: 31.6295,
          longitude: -7.9811,
        ),
        destinationLocation: const MapLocation(
          latitude: 31.6573,
          longitude: -8.0015,
        ),
        pickupLabel: 'Gare Marrakech',
        destinationLabel: 'Cadi Ayyad University',
        driverDisplayName: 'Yassine E.',
        departureTime: now.add(const Duration(minutes: 35)),
        availableSeats: 3,
        contribution: 35,
      ),
      PassengerMapTrip(
        id: 'demo-trip-002',
        pickupLocation: const MapLocation(
          latitude: 31.6069,
          longitude: -8.0363,
        ),
        destinationLocation: const MapLocation(
          latitude: 31.634,
          longitude: -8.0102,
        ),
        pickupLabel: 'Marrakech Menara Airport',
        destinationLabel: 'Gueliz',
        driverDisplayName: 'Salma R.',
        departureTime: now.add(const Duration(hours: 1, minutes: 20)),
        availableSeats: 2,
        contribution: 25,
      ),
      PassengerMapTrip(
        id: 'demo-trip-003',
        pickupLocation: const MapLocation(
          latitude: 31.6361,
          longitude: -7.9956,
        ),
        destinationLocation: const MapLocation(
          latitude: 31.6573,
          longitude: -8.0015,
        ),
        pickupLabel: 'Bab Doukkala',
        destinationLabel: 'Cadi Ayyad University',
        driverDisplayName: 'Amine B.',
        departureTime: now.add(const Duration(hours: 2, minutes: 10)),
        availableSeats: 1,
        contribution: 20,
      ),
    ]);
  }
}
