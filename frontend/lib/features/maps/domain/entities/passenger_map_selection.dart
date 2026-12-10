import 'map_location.dart';

/// Pickup and destination values shared between the map and its host screen.
///
/// A label may be entered manually. Coordinates are null until that stop is
/// selected on the map, so callers can distinguish typed text from a pin.
class PassengerMapSelection {
  const PassengerMapSelection({
    this.pickupLabel = '',
    this.pickupLocation,
    this.destinationLabel = '',
    this.destinationLocation,
  });

  final String pickupLabel;
  final MapLocation? pickupLocation;
  final String destinationLabel;
  final MapLocation? destinationLocation;

  PassengerMapSelection withPickup({
    required String label,
    required MapLocation? location,
  }) {
    return PassengerMapSelection(
      pickupLabel: label,
      pickupLocation: location,
      destinationLabel: destinationLabel,
      destinationLocation: destinationLocation,
    );
  }

  PassengerMapSelection withDestination({
    required String label,
    required MapLocation? location,
  }) {
    return PassengerMapSelection(
      pickupLabel: pickupLabel,
      pickupLocation: pickupLocation,
      destinationLabel: label,
      destinationLocation: location,
    );
  }

  PassengerMapSelection swapped() {
    return PassengerMapSelection(
      pickupLabel: destinationLabel,
      pickupLocation: destinationLocation,
      destinationLabel: pickupLabel,
      destinationLocation: pickupLocation,
    );
  }

  PassengerMapSelection clearPickup() {
    return PassengerMapSelection(
      destinationLabel: destinationLabel,
      destinationLocation: destinationLocation,
    );
  }

  PassengerMapSelection clearDestination() {
    return PassengerMapSelection(
      pickupLabel: pickupLabel,
      pickupLocation: pickupLocation,
    );
  }

  bool get hasCompleteRoute =>
      pickupLocation != null && destinationLocation != null;
}
