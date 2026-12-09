import '../../domain/entities/reservation.dart';
import '../../domain/repositories/reservations_repository.dart';
import '../datasources/reservations_remote_datasource.dart';

class ReservationsRepositoryImpl implements ReservationsRepository {
  ReservationsRepositoryImpl(this._datasource);

  final ReservationsRemoteDatasource _datasource;

  @override
  Future<ReservationItem> createReservation({
    required String tripId,
    required int seatsBooked,
  }) {
    return _datasource.createReservation(
      tripId: tripId,
      seatsBooked: seatsBooked,
    );
  }

  @override
  Future<List<ReservationItem>> getMyReservations({String scope = 'all'}) {
    return _datasource.getMyReservations(scope: scope);
  }

  @override
  Future<ReservationItem> cancelReservation(String reservationId) {
    return _datasource.cancelReservation(reservationId);
  }
}
