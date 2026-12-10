import '../../domain/entities/search_trips.dart';
import '../../domain/entities/trip_search_filter.dart';
import '../../domain/repositories/trip_search_repository.dart';
import '../datasources/trip_search_remote_datasource.dart';

class ApiTripSearchRepository implements TripSearchRepository {
  ApiTripSearchRepository(this._dataSource);

  final TripSearchRemoteDataSource _dataSource;

  @override
  Future<TripSearchPageResult> search(TripSearchFilter filter) {
    return _dataSource.search(filter);
  }

  @override
  Future<SearchTripResult> getDetails(String id) {
    return _dataSource.getDetails(id);
  }
}
