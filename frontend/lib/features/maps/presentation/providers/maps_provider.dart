import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';

import '../../../../core/network/dio_client.dart';
import '../../data/services/live_trip_location_service.dart';
import '../../domain/entities/live_driver_position.dart';
import '../../data/datasources/maps_remote_datasource.dart';
import '../../data/repositories/maps_repository_impl.dart';
import '../../domain/entities/map_location.dart';
import '../../domain/usecases/get_trip_locations.dart';
import '../../data/datasources/active_booked_trips_remote_datasource.dart';
import '../../domain/entities/active_booked_trip.dart';
import '../../data/repositories/active_booked_trips_repository_impl.dart';
import '../../domain/repositories/active_booked_trips_repository.dart';

final activeBookedTripsRepositoryProvider =
    Provider<ActiveBookedTripsRepository>((ref) =>
        ActiveBookedTripsRepositoryImpl(ActiveBookedTripsRemoteDataSource(
          ref.watch(driverApiDioProvider),
          () async => FirebaseAuth.instance.currentUser?.getIdToken(),
        )));

final activeBookedTripsProvider =
    FutureProvider.autoDispose<List<ActiveBookedTrip>>(
  (ref) => ref.watch(activeBookedTripsRepositoryProvider).list(),
);

final mapsDataSourceProvider = Provider<MapsRemoteDataSource>(
  (ref) => MapsRemoteDataSource(),
);

final mapsRepositoryProvider = Provider<MapsRepositoryImpl>(
  (ref) => MapsRepositoryImpl(ref.watch(mapsDataSourceProvider)),
);

final getCurrentLocationProvider = Provider<GetCurrentLocation>(
  (ref) => GetCurrentLocation(ref.watch(mapsRepositoryProvider)),
);

final currentLocationProvider = FutureProvider<MapLocation>(
  (ref) => ref.watch(getCurrentLocationProvider).call(),
);

final liveTripLocationServiceProvider =
    Provider.autoDispose.family<LiveTripLocationService, String>((ref, tripId) {
  final dio = ref.watch(driverApiDioProvider);
  final service = LiveTripLocationService(
    socket: SocketIoLiveLocationSocket(
        Uri.parse(dio.options.baseUrl).replace(path: '').toString()),
    getIdToken: () async => FirebaseAuth.instance.currentUser?.getIdToken(),
  );
  ref.onDispose(service.dispose);
  return service;
});

final liveTripPositionProvider = StreamProvider.autoDispose
    .family<LiveDriverPosition?, String>((ref, tripId) async* {
  final service = ref.watch(liveTripLocationServiceProvider(tripId));
  final initial = await service.joinAsPassenger(tripId);
  if (initial != null) yield initial;
  yield* service.positions;
});
