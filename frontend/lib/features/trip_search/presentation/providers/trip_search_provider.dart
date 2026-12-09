import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../data/datasources/trip_search_remote_datasource.dart';
import '../../data/repositories/trip_search_repository_impl.dart';
import '../../domain/entities/search_trips.dart';
import '../../domain/entities/trip_search_filter.dart';
import '../../domain/repositories/trip_search_repository.dart';

final tripSearchRepositoryProvider = Provider<TripSearchRepository>((ref) {
  return TripSearchRepositoryImpl(
    TripSearchRemoteDatasource(
      ref.watch(driverApiDioProvider),
      FirebaseAuthService().getIdToken,
    ),
  );
});

final tripSearchFilterProvider = StateProvider<TripSearchFilter>((ref) {
  return const TripSearchFilter();
});

final tripSearchResultsProvider =
    FutureProvider.autoDispose<List<SearchTripItem>>((ref) {
  final filter = ref.watch(tripSearchFilterProvider);
  return ref.watch(tripSearchRepositoryProvider).searchTrips(filter);
});

final tripDetailsProvider =
    FutureProvider.autoDispose.family<PassengerTripDetails, String>(
  (ref, tripId) {
    return ref.watch(tripSearchRepositoryProvider).getTripDetails(tripId);
  },
);
