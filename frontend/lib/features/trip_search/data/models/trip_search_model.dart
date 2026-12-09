import '../../domain/entities/search_trips.dart';

class TripSearchModel {
  static SearchTripItem searchItemFromJson(Map<String, dynamic> json) {
    final driverJson = json['driver'] as Map<String, dynamic>?;
    final vehicleJson = json['vehicle'] as Map<String, dynamic>?;

    return SearchTripItem(
      id: json['id'] as String,
      status: json['status'] as String? ?? 'published',
      origin: json['origin'] as String? ?? '',
      destination: json['destination'] as String? ?? '',
      departureAt: DateTime.parse(json['departureAt'] as String),
      availableSeats: (json['availableSeats'] as num?)?.toInt() ?? 0,
      contributionDh: (json['contributionDh'] as num?)?.toInt(),
      paymentMethod: json['paymentMethod'] as String? ?? 'CASH',
      isOwnTrip: json['isOwnTrip'] as bool? ?? false,
      driver: driverJson == null ? null : _driverFromJson(driverJson),
      vehicle: vehicleJson == null ? null : _vehicleFromJson(vehicleJson),
    );
  }

  static PassengerTripDetails detailsFromJson(Map<String, dynamic> json) {
    final base = searchItemFromJson(json);
    final paymentInfo = json['paymentInfo'] as Map<String, dynamic>?;
    final reviewsRaw = json['recentReviews'] as List<dynamic>? ?? const [];
    final myBookingJson = json['myBooking'] as Map<String, dynamic>?;

    return PassengerTripDetails(
      id: base.id,
      status: base.status,
      origin: base.origin,
      destination: base.destination,
      departureAt: base.departureAt,
      availableSeats: base.availableSeats,
      contributionDh: base.contributionDh,
      paymentMethod: paymentInfo?['method'] as String? ?? base.paymentMethod,
      isOwnTrip: base.isOwnTrip,
      driver: base.driver,
      vehicle: base.vehicle,
      paymentNote: paymentInfo?['note'] as String? ??
          'Cash payment directly to the driver outside the app. No electronic payment.',
      recentReviews: reviewsRaw
          .map((item) => _reviewFromJson(item as Map<String, dynamic>))
          .toList(),
      myBooking: myBookingJson == null
          ? null
          : PassengerTripBookingSummary(
              id: myBookingJson['id'] as String,
              status: myBookingJson['status'] as String,
              seatsBooked: (myBookingJson['seatsBooked'] as num).toInt(),
              createdAt: DateTime.parse(myBookingJson['createdAt'] as String),
            ),
    );
  }

  static PassengerTripDriver _driverFromJson(Map<String, dynamic> json) {
    return PassengerTripDriver(
      id: json['id'] as String,
      fullName: json['fullName'] as String? ?? 'Driver',
      photoUrl: json['photoUrl'] as String?,
      university: json['university'] as String?,
      universityVerified: json['universityVerified'] as bool? ?? false,
      averageRating: (json['averageRating'] as num?)?.toDouble(),
      reviewCount: (json['reviewCount'] as num?)?.toInt() ?? 0,
    );
  }

  static PassengerTripVehicle _vehicleFromJson(Map<String, dynamic> json) {
    return PassengerTripVehicle(
      id: json['id'] as String,
      make: json['make'] as String? ?? '',
      model: json['model'] as String? ?? '',
      color: json['color'] as String? ?? '',
      year: (json['year'] as num?)?.toInt(),
      passengerCapacity: (json['passengerCapacity'] as num?)?.toInt() ?? 1,
    );
  }

  static PassengerTripReview _reviewFromJson(Map<String, dynamic> json) {
    return PassengerTripReview(
      id: json['id'] as String,
      rating: (json['rating'] as num).toInt(),
      comment: json['comment'] as String?,
      reviewerName: json['reviewerName'] as String? ?? 'Student',
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}
