import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../data/datasources/trip_search_remote_datasource.dart';
import '../../data/repositories/trip_search_repository_impl.dart';
import '../../domain/entities/search_trips.dart';
import '../../domain/entities/trip_search_filter.dart';
import '../../domain/repositories/trip_search_repository.dart';

final tripSearchRepositoryProvider = Provider<TripSearchRepository>((ref) {
  final dataSource = TripSearchRemoteDataSource(
    ref.watch(driverApiDioProvider),
    FirebaseAuthService(),
  );
  return ApiTripSearchRepository(dataSource);
});

final tripSearchProvider = FutureProvider.autoDispose
    .family<TripSearchPageResult, TripSearchFilter>((ref, filter) {
  return ref.watch(tripSearchRepositoryProvider).search(filter);
});
