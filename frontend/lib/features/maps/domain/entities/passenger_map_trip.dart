import 'map_location.dart';

/// Display contract for a trip shown on the passenger discovery map.
///
/// This entity contains only map display data; it does not represent a
/// reservation, search result from the backend, or bookable trip.
class PassengerMapTrip {
  const PassengerMapTrip({
    required this.id,
    required this.pickupLocation,
    required this.destinationLocation,
    required this.pickupLabel,
    required this.destinationLabel,
    required this.driverDisplayName,
    required this.departureTime,
    required this.availableSeats,
    required this.contribution,
    this.currencyCode = 'MAD',
  })  : assert(availableSeats >= 0),
        assert(contribution >= 0);

  final String id;
  final MapLocation pickupLocation;
  final MapLocation destinationLocation;
  final String pickupLabel;
  final String destinationLabel;
  final String driverDisplayName;
  final DateTime departureTime;
  final int availableSeats;
  final double contribution;
  final String currencyCode;
}
