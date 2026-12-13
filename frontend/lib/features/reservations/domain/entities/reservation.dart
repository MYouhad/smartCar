enum ReservationStatus { pending, confirmed, cancelled, rejected, completed }

class Reservation {
  const Reservation({
    required this.id,
    required this.tripId,
    required this.seatsBooked,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    this.offeredPrice,
    this.acceptedPrice,
    this.driverPrice,
    this.expired = false,
    this.rejectionReason,
    this.pickupLatitude,
    this.pickupLongitude,
    this.pickupAddress,
    this.destinationLatitude,
    this.destinationLongitude,
    this.destinationAddress,
    this.trip,
    this.passenger,
  });

  final String id;
  final String tripId;
  final int seatsBooked;
  final ReservationStatus status;
  final DateTime? createdAt;
  final DateTime? updatedAt;
  final num? offeredPrice, acceptedPrice, driverPrice;
  final bool expired;
  final String? rejectionReason;
  final double? pickupLatitude;
  final double? pickupLongitude;
  final String? pickupAddress;
  final double? destinationLatitude;
  final double? destinationLongitude;
  final String? destinationAddress;
  final ReservationTrip? trip;
  final ReservationPerson? passenger;
}

class ReservationTrip {
  const ReservationTrip({
    required this.id,
    required this.origin,
    required this.destination,
    required this.departureAt,
    required this.seats,
    required this.status,
    required this.contributionDh,
    required this.paymentMethod,
    required this.paymentTiming,
    this.driver,
    this.vehicle,
    this.routeDistanceKm,
    this.vehicleCategory,
    this.fuelType,
    this.fuelPriceDh,
    this.fuelConsumptionLPer100Km,
    this.estimatedTotalCostDh,
    this.confirmedPassengerCount = 0,
    this.totalOccupants = 1,
    this.pricingHistory = const [],
  });

  final String id;
  final String origin;
  final String destination;
  final DateTime? departureAt;
  final int seats;
  final String status;
  final double? contributionDh;
  final double? routeDistanceKm,
      estimatedTotalCostDh,
      fuelPriceDh,
      fuelConsumptionLPer100Km;
  final String? vehicleCategory, fuelType;
  final int confirmedPassengerCount, totalOccupants;
  final List<Map<String, dynamic>> pricingHistory;
  final String paymentMethod;
  final String paymentTiming;
  final ReservationPerson? driver;
  final ReservationVehicle? vehicle;
}

class ReservationPerson {
  const ReservationPerson({
    required this.id,
    required this.fullName,
    required this.university,
    required this.universityVerified,
  });

  final String id;
  final String? fullName;
  final String? university;
  final bool universityVerified;
}

class ReservationVehicle {
  const ReservationVehicle({
    required this.id,
    required this.make,
    required this.model,
    required this.color,
    required this.year,
    required this.passengerCapacity,
    required this.verificationStatus,
    this.vehicleType,
    this.fuelType,
  });

  final String id;
  final String make;
  final String model;
  final String? color;
  final int? year;
  final int passengerCapacity;
  final String verificationStatus;
  final String? vehicleType, fuelType;
}
