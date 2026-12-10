import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../data/datasources/reservations_remote_datasource.dart';
import '../../data/repositories/reservations_repository_impl.dart';
import '../../domain/entities/reservation.dart';
import '../../domain/repositories/reservations_repository.dart';

final reservationsRepositoryProvider = Provider<ReservationsRepository>((ref) {
  final dataSource = ReservationsRemoteDataSource(
    ref.watch(driverApiDioProvider),
    FirebaseAuthService(),
  );
  return ApiReservationsRepository(dataSource);
});

final myReservationsProvider =
    FutureProvider.autoDispose<List<Reservation>>((ref) {
  return ref.watch(reservationsRepositoryProvider).listMine();
});

final incomingReservationsProvider =
    FutureProvider.autoDispose<List<Reservation>>((ref) {
  return ref.watch(reservationsRepositoryProvider).listIncoming();
});
