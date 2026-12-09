import '../../domain/entities/reservation.dart';

class ReservationModel {
  static ReservationItem fromJson(Map<String, dynamic> json) {
    final paymentInfo = json['paymentInfo'] as Map<String, dynamic>?;
    final tripJson = json['trip'] as Map<String, dynamic>?;

    return ReservationItem(
      id: json['id'] as String,
      tripId: json['tripId'] as String,
      passengerId: json['passengerId'] as String,
      seatsBooked: (json['seatsBooked'] as num).toInt(),
      status: ReservationStatus.fromApi(json['status'] as String? ?? 'PENDING'),
      createdAt: DateTime.parse(json['createdAt'] as String),
      updatedAt: DateTime.parse(json['updatedAt'] as String),
      paymentMethod: paymentInfo?['method'] as String? ?? 'CASH',
      paymentNote: paymentInfo?['note'] as String? ??
          'Cash payment directly to the driver outside the app. No electronic payment.',
      canCancel: json['canCancel'] as bool? ?? false,
      hasReviewed: json['hasReviewed'] as bool? ?? false,
      canReview: json['canReview'] as bool? ?? false,
      trip: tripJson == null ? null : _tripFromJson(tripJson),
    );
  }

  static ReservationTripSummary _tripFromJson(Map<String, dynamic> json) {
    final driverJson = json['driver'] as Map<String, dynamic>?;
    final vehicleJson = json['vehicle'] as Map<String, dynamic>?;
    return ReservationTripSummary(
      id: json['id'] as String,
      driverId: json['driverId'] as String? ?? '',
      origin: json['origin'] as String? ?? '',
      destination: json['destination'] as String? ?? '',
      departureAt: DateTime.parse(json['departureAt'] as String),
      availableSeats: (json['availableSeats'] as num?)?.toInt() ?? 0,
      status: json['status'] as String? ?? 'published',
      contributionDh: (json['contributionDh'] as num?)?.toInt(),
      driver: driverJson == null
          ? null
          : ReservationTripDriver(
              id: driverJson['id'] as String,
              fullName: driverJson['fullName'] as String? ?? 'Driver',
              university: driverJson['university'] as String?,
              universityVerified:
                  driverJson['universityVerified'] as bool? ?? false,
            ),
      vehicle: vehicleJson == null
          ? null
          : ReservationTripVehicle(
              id: vehicleJson['id'] as String,
              make: vehicleJson['make'] as String? ?? '',
              model: vehicleJson['model'] as String? ?? '',
              color: vehicleJson['color'] as String? ?? '',
              year: (vehicleJson['year'] as num?)?.toInt(),
            ),
    );
  }
}
