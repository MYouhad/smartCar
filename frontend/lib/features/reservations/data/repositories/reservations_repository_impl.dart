import '../../domain/entities/reservation.dart';
import '../../domain/repositories/reservations_repository.dart';
import '../datasources/reservations_remote_datasource.dart';

class ApiReservationsRepository implements ReservationsRepository {
  ApiReservationsRepository(this._dataSource);

  final ReservationsRemoteDataSource _dataSource;

  @override
  Future<Reservation> create(
      {required String tripId, required int seatsBooked}) {
    return _dataSource.create(tripId: tripId, seatsBooked: seatsBooked);
  }

  @override
  Future<List<Reservation>> listMine() => _dataSource.listMine();

  @override
  Future<List<Reservation>> listIncoming() => _dataSource.listIncoming();

  @override
  Future<Reservation> getById(String id) => _dataSource.getById(id);

  @override
  Future<Reservation> cancel(String id) => _dataSource.cancel(id);

  @override
  Future<Reservation> accept(String id) => _dataSource.accept(id);

  @override
  Future<Reservation> reject(String id, {String? reason}) {
    return _dataSource.reject(id, reason: reason);
  }
}
