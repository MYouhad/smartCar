import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../../trip_search/presentation/providers/trip_search_provider.dart';
import '../../data/datasources/reservations_remote_datasource.dart';
import '../../data/repositories/reservations_repository_impl.dart';
import '../../domain/entities/reservation.dart';
import '../../domain/repositories/reservations_repository.dart';

final reservationsRepositoryProvider = Provider<ReservationsRepository>((ref) {
  return ReservationsRepositoryImpl(
    ReservationsRemoteDatasource(
      ref.watch(driverApiDioProvider),
      FirebaseAuthService().getIdToken,
    ),
  );
});

final upcomingReservationsProvider =
    FutureProvider.autoDispose<List<ReservationItem>>((ref) {
  return ref
      .watch(reservationsRepositoryProvider)
      .getMyReservations(scope: 'upcoming');
});

final historyReservationsProvider =
    FutureProvider.autoDispose<List<ReservationItem>>((ref) {
  return ref
      .watch(reservationsRepositoryProvider)
      .getMyReservations(scope: 'history');
});

final allReservationsProvider =
    FutureProvider.autoDispose<List<ReservationItem>>((ref) {
  return ref
      .watch(reservationsRepositoryProvider)
      .getMyReservations(scope: 'all');
});

class ReservationActions {
  ReservationActions(this._ref);

  final Ref _ref;

  Future<ReservationItem> requestReservation({
    required String tripId,
    required int seatsBooked,
  }) async {
    final result = await _ref
        .read(reservationsRepositoryProvider)
        .createReservation(tripId: tripId, seatsBooked: seatsBooked);
    _invalidateRelated(tripId);
    return result;
  }

  Future<ReservationItem> cancelReservation({
    required String reservationId,
    required String tripId,
  }) async {
    final result = await _ref
        .read(reservationsRepositoryProvider)
        .cancelReservation(reservationId);
    _invalidateRelated(tripId);
    return result;
  }

  void _invalidateRelated(String tripId) {
    _ref.invalidate(upcomingReservationsProvider);
    _ref.invalidate(historyReservationsProvider);
    _ref.invalidate(allReservationsProvider);
    _ref.invalidate(tripSearchResultsProvider);
    _ref.invalidate(tripDetailsProvider(tripId));
  }
}

final reservationActionsProvider = Provider<ReservationActions>((ref) {
  return ReservationActions(ref);
});
