class ActiveBookedTrip {
  const ActiveBookedTrip({
    required this.bookingId,
    required this.tripId,
    required this.origin,
    required this.destination,
    required this.departureAt,
  });

  final String bookingId;
  final String tripId;
  final String origin;
  final String destination;
  final DateTime departureAt;
}
