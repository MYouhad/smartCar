class PublishTrip {
  const PublishTrip({
    required this.origin,
    required this.destination,
    required this.departureAt,
    required this.vehicleId,
    required this.seats,
    this.contributionDh,
    this.originLatitude,
    this.originLongitude,
    this.destinationLatitude,
    this.destinationLongitude,
    this.routeDistanceKm,
    this.vehicleCategory,
    this.fuelType,
    this.fuelPriceDh,
    this.fuelConsumptionLPer100Km,
    this.estimatedTotalCostDh,
    this.confirmedPassengerCount = 0,
    this.confirmedSeats = 0,
    this.totalOccupants = 1,
    this.pricingFinalizedAt,
    this.pricingHistory = const [],
  });

  final String origin;
  final String destination;
  final DateTime departureAt;
  final String vehicleId;
  final int seats;
  final double? contributionDh;
  final double? originLatitude,
      originLongitude,
      destinationLatitude,
      destinationLongitude;
  final double? routeDistanceKm,
      fuelPriceDh,
      fuelConsumptionLPer100Km,
      estimatedTotalCostDh;
  final String? vehicleCategory, fuelType;
  final int confirmedPassengerCount, confirmedSeats, totalOccupants;
  final DateTime? pricingFinalizedAt;
  final List<Map<String, dynamic>> pricingHistory;
}
