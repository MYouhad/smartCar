import '../entities/search_trips.dart';
import '../entities/trip_search_filter.dart';

abstract interface class TripSearchRepository {
  Future<TripSearchPageResult> search(TripSearchFilter filter);
  Future<SearchTripResult> getDetails(String id);
}
