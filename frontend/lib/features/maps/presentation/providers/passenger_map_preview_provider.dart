import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/datasources/mock_passenger_map_trips_data_source.dart';
import '../../domain/entities/passenger_map_selection.dart';
import '../../domain/entities/passenger_map_trip.dart';

/// Preview-only provider. Production hosts should provide trips from their
/// own repository and pass them to PassengerTripDiscoveryMap.
final passengerMapDemoTripsProvider = Provider<List<PassengerMapTrip>>(
  (ref) => const MockPassengerMapTripsDataSource().getNearbyTrips(),
);

/// Local selection state used only by the standalone map preview.
final passengerMapPreviewSelectionProvider =
    StateProvider<PassengerMapSelection>(
  (ref) => const PassengerMapSelection(),
);
