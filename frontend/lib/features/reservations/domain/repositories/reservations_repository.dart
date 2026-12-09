import '../entities/reservation.dart';

abstract interface class ReservationsRepository {
  Future<ReservationItem> createReservation({
    required String tripId,
    required int seatsBooked,
  });

  Future<List<ReservationItem>> getMyReservations({String scope = 'all'});

  Future<ReservationItem> cancelReservation(String reservationId);
}
