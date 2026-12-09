import '../../domain/entities/search_trips.dart';
import '../../domain/entities/trip_search_filter.dart';
import '../../domain/repositories/trip_search_repository.dart';
import '../datasources/trip_search_remote_datasource.dart';

class TripSearchRepositoryImpl implements TripSearchRepository {
  TripSearchRepositoryImpl(this._datasource);

  final TripSearchRemoteDatasource _datasource;

  @override
  Future<List<SearchTripItem>> searchTrips(TripSearchFilter filter) {
    return _datasource.searchTrips(filter);
  }

  @override
  Future<PassengerTripDetails> getTripDetails(String tripId) {
    return _datasource.getTripDetails(tripId);
  }
}
