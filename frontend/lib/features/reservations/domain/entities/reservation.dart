enum ReservationStatus {
  pending,
  confirmed,
  rejected,
  cancelled,
  completed;

  static ReservationStatus fromApi(String value) {
    switch (value.toUpperCase()) {
      case 'CONFIRMED':
        return ReservationStatus.confirmed;
      case 'REJECTED':
        return ReservationStatus.rejected;
      case 'CANCELLED':
        return ReservationStatus.cancelled;
      case 'COMPLETED':
        return ReservationStatus.completed;
      case 'PENDING':
      default:
        return ReservationStatus.pending;
    }
  }

  String get label {
    switch (this) {
      case ReservationStatus.pending:
        return 'Pending';
      case ReservationStatus.confirmed:
        return 'Confirmed';
      case ReservationStatus.rejected:
        return 'Rejected';
      case ReservationStatus.cancelled:
        return 'Cancelled';
      case ReservationStatus.completed:
        return 'Completed';
    }
  }
}

class ReservationTripDriver {
  const ReservationTripDriver({
    required this.id,
    required this.fullName,
    this.university,
    this.universityVerified = false,
  });

  final String id;
  final String fullName;
  final String? university;
  final bool universityVerified;
}

class ReservationTripVehicle {
  const ReservationTripVehicle({
    required this.id,
    required this.make,
    required this.model,
    required this.color,
    this.year,
  });

  final String id;
  final String make;
  final String model;
  final String color;
  final int? year;
}

class ReservationTripSummary {
  const ReservationTripSummary({
    required this.id,
    required this.driverId,
    required this.origin,
    required this.destination,
    required this.departureAt,
    required this.availableSeats,
    required this.status,
    this.contributionDh,
    this.driver,
    this.vehicle,
  });

  final String id;
  final String driverId;
  final String origin;
  final String destination;
  final DateTime departureAt;
  final int availableSeats;
  final String status;
  final int? contributionDh;
  final ReservationTripDriver? driver;
  final ReservationTripVehicle? vehicle;
}

class ReservationItem {
  const ReservationItem({
    required this.id,
    required this.tripId,
    required this.passengerId,
    required this.seatsBooked,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    required this.paymentMethod,
    required this.paymentNote,
    required this.canCancel,
    required this.hasReviewed,
    required this.canReview,
    this.trip,
  });

  final String id;
  final String tripId;
  final String passengerId;
  final int seatsBooked;
  final ReservationStatus status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String paymentMethod;
  final String paymentNote;
  final bool canCancel;
  final bool hasReviewed;
  final bool canReview;
  final ReservationTripSummary? trip;
}
