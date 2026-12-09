import '../entities/search_trips.dart';
import '../entities/trip_search_filter.dart';

abstract interface class TripSearchRepository {
  Future<List<SearchTripItem>> searchTrips(TripSearchFilter filter);
  Future<PassengerTripDetails> getTripDetails(String tripId);
}
