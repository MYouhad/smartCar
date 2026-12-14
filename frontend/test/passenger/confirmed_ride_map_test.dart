import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/maps/domain/entities/road_route.dart';
import 'package:smartcar/features/maps/domain/entities/map_location.dart';
import 'package:smartcar/features/reservations/data/journey_api.dart';
import 'package:smartcar/features/reservations/presentation/pages/confirmed_ride.dart';
import 'package:smartcar/features/reservations/presentation/pages/journey_map.dart';

class _DirectionsApi extends JourneyApi {
  _DirectionsApi() : super(Dio(), () async => 'test-token');

  RideData? requestedCoordinates;

  @override
  Future<RideData> directions({
    required double startLat,
    required double startLng,
    required double endLat,
    required double endLng,
  }) async {
    requestedCoordinates = {
      'startLat': startLat,
      'startLng': startLng,
      'endLat': endLat,
      'endLng': endLng,
    };
    return {
      'route': {
        'geometry': {
          'type': 'LineString',
          'coordinates': [
            [-9.59, 30.42],
            [-9.31, 30.88],
            [-8.92, 31.21],
            [-8.01, 31.63],
          ],
        },
        'distanceKm': 243.2,
        'distanceMeters': 243200,
        'durationSeconds': 12000,
        'durationMinutes': 200,
      }
    };
  }
}

void main() {
  test('normalizes reservation and nested trip coordinate variants', () {
    final reservationCoordinates = journeyEndpointsFromRide({
      'pickup_latitude': '30.42',
      'pickup_longitude': '-9.59',
      'destination_latitude': 31.63,
      'destination_longitude': -8.01,
    });
    expect(reservationCoordinates.hasRoute, isTrue);
    expect(reservationCoordinates.pickup!.lat, 30.42);
    expect(reservationCoordinates.destination!.lon, -8.01);

    final tripCoordinates = journeyEndpointsFromRide({
      'trip': {
        'originLatitude': 30.42,
        'originLongitude': -9.59,
        'destinationLatitude': 31.63,
        'destinationLongitude': -8.01,
      }
    });
    expect(tripCoordinates.hasRoute, isTrue);
    expect(tripCoordinates.pickup!.lon, -9.59);
    expect(tripCoordinates.destination!.lat, 31.63);
  });

  test('road route preserves intermediate road geometry', () {
    final route = RoadRoute(
      distanceMeters: 10,
      distanceKm: 0.01,
      durationSeconds: 10,
      durationMinutes: 1,
      points: const [
        MapLocation(latitude: 30.42, longitude: -9.59),
        MapLocation(latitude: 30.88, longitude: -9.31),
        MapLocation(latitude: 31.21, longitude: -8.92),
        MapLocation(latitude: 31.63, longitude: -8.01),
      ],
    );
    final geometry = roadGeometryPoints(route);
    expect(geometry, hasLength(4));
    expect(geometry[1].lat, 30.88);
    expect(geometry[2].lon, -8.92);
  });

  testWidgets('confirmed ride route loads before driver GPS is shared',
      (tester) async {
    final api = _DirectionsApi();
    final ride = <String, dynamic>{
      'id': 'booking-1',
      'status': 'CONFIRMED',
      'pickup_address': 'Agadir',
      'destination_address': 'Marrakech',
      'seatsBooked': 1,
      'location': null,
      'route': null,
      'trip': {
        'origin': 'Agadir',
        'destination': 'Marrakech',
        'originLatitude': 30.42,
        'originLongitude': -9.59,
        'destinationLatitude': 31.63,
        'destinationLongitude': -8.01,
        'departureAt': '2027-12-14T08:15:00.000Z',
        'driver': {'fullName': 'Conducteur'},
      },
    };
    await tester.pumpWidget(ProviderScope(
      overrides: [journeyApiProvider.overrideWithValue(api)],
      child: MaterialApp(
        home: Scaffold(
          body: ConfirmedRide(
            ride: ride,
            online: true,
            onChat: () {},
            onSend: (_) async {},
            onCancel: () {},
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(api.requestedCoordinates, {
      'startLat': 30.42,
      'startLng': -9.59,
      'endLat': 31.63,
      'endLng': -8.01,
    });
    expect(find.text('243.2 km · 200 min'), findsOneWidget);
    expect(find.textContaining('Waiting for the driver'), findsNothing);
  });
}
