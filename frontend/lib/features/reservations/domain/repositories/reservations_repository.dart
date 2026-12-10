import '../entities/reservation.dart';

abstract interface class ReservationsRepository {
  Future<Reservation> create(
      {required String tripId, required int seatsBooked});
  Future<List<Reservation>> listMine();
  Future<List<Reservation>> listIncoming();
  Future<Reservation> getById(String id);
  Future<Reservation> cancel(String id);
  Future<Reservation> accept(String id);
  Future<Reservation> reject(String id, {String? reason});
}
