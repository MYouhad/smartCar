import '../entities/active_booked_trip.dart';

abstract interface class ActiveBookedTripsRepository {
  Future<List<ActiveBookedTrip>> list();
}
