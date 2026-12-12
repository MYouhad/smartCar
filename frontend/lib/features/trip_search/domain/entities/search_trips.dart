class SearchTripResult {
  const SearchTripResult({
    required this.id,
    required this.status,
    required this.origin,
    required this.destination,
    required this.departureAt,
    required this.availableSeats,
    required this.capacity,
    required this.contributionDh,
    this.paymentMethod = 'CASH',
    this.paymentTiming = 'DIRECT_BETWEEN_DRIVER_AND_PASSENGER',
    this.matchScore,
    this.matchReasons = const [],
    required this.driver,
    required this.vehicle,
  });

  final String id;
  final String status;
  final String origin;
  final String destination;
  final DateTime departureAt;
  final int availableSeats;
  final int capacity;
  final int? contributionDh;
  final String paymentMethod;
  final String paymentTiming;
  final int? matchScore;
  final List<String> matchReasons;
  final SearchTripDriver driver;
  final SearchTripVehicle? vehicle;
}

class SearchTripDriver {
  const SearchTripDriver({
    required this.id,
    required this.fullName,
    required this.university,
    required this.universityVerified,
  });

  final String? id;
  final String? fullName;
  final String? university;
  final bool universityVerified;
}

class SearchTripVehicle {
  const SearchTripVehicle({
    required this.id,
    required this.make,
    required this.model,
    required this.color,
    required this.year,
    required this.passengerCapacity,
    required this.verificationStatus,
  });

  final String id;
  final String make;
  final String model;
  final String? color;
  final int? year;
  final int passengerCapacity;
  final String verificationStatus;
}

class TripSearchPageResult {
  const TripSearchPageResult({required this.items, required this.pagination});

  final List<SearchTripResult> items;
  final TripSearchPagination pagination;
}

class TripSearchPagination {
  const TripSearchPagination({
    required this.page,
    required this.limit,
    required this.total,
    required this.totalPages,
  });

  final int page;
  final int limit;
  final int total;
  final int totalPages;
}
