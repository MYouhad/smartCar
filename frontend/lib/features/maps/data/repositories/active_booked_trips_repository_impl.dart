import '../../domain/entities/active_booked_trip.dart';
import '../../domain/repositories/active_booked_trips_repository.dart';
import '../datasources/active_booked_trips_remote_datasource.dart';

class ActiveBookedTripsRepositoryImpl implements ActiveBookedTripsRepository {
  const ActiveBookedTripsRepositoryImpl(this._dataSource);
  final ActiveBookedTripsRemoteDataSource _dataSource;

  @override
  Future<List<ActiveBookedTrip>> list() => _dataSource.list();
}
