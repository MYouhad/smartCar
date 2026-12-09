class PassengerTripDriver {
  const PassengerTripDriver({
    required this.id,
    required this.fullName,
    this.photoUrl,
    this.university,
    this.universityVerified = false,
    this.averageRating,
    this.reviewCount = 0,
  });

  final String id;
  final String fullName;
  final String? photoUrl;
  final String? university;
  final bool universityVerified;
  final double? averageRating;
  final int reviewCount;
}

class PassengerTripVehicle {
  const PassengerTripVehicle({
    required this.id,
    required this.make,
    required this.model,
    required this.color,
    this.year,
    required this.passengerCapacity,
  });

  final String id;
  final String make;
  final String model;
  final String color;
  final int? year;
  final int passengerCapacity;

  String get displayLabel {
    final parts = [make, model];
    if (year != null) parts.add('($year)');
    return parts.join(' ');
  }
}

class PassengerTripReview {
  const PassengerTripReview({
    required this.id,
    required this.rating,
    required this.reviewerName,
    required this.createdAt,
    this.comment,
  });

  final String id;
  final int rating;
  final String? comment;
  final String reviewerName;
  final DateTime createdAt;
}

class PassengerTripBookingSummary {
  const PassengerTripBookingSummary({
    required this.id,
    required this.status,
    required this.seatsBooked,
    required this.createdAt,
  });

  final String id;
  final String status;
  final int seatsBooked;
  final DateTime createdAt;
}

class SearchTripItem {
  const SearchTripItem({
    required this.id,
    required this.status,
    required this.origin,
    required this.destination,
    required this.departureAt,
    required this.availableSeats,
    this.contributionDh,
    this.paymentMethod = 'CASH',
    this.isOwnTrip = false,
    this.driver,
    this.vehicle,
  });

  final String id;
  final String status;
  final String origin;
  final String destination;
  final DateTime departureAt;
  final int availableSeats;
  final int? contributionDh;
  final String paymentMethod;
  final bool isOwnTrip;
  final PassengerTripDriver? driver;
  final PassengerTripVehicle? vehicle;
}

class PassengerTripDetails extends SearchTripItem {
  const PassengerTripDetails({
    required super.id,
    required super.status,
    required super.origin,
    required super.destination,
    required super.departureAt,
    required super.availableSeats,
    super.contributionDh,
    super.paymentMethod = 'CASH',
    super.isOwnTrip = false,
    super.driver,
    super.vehicle,
    required this.paymentNote,
    this.recentReviews = const [],
    this.myBooking,
  });

  final String paymentNote;
  final List<PassengerTripReview> recentReviews;
  final PassengerTripBookingSummary? myBooking;
}
