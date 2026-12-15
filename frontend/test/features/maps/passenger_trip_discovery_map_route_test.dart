import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre/maplibre.dart';
// ignore: depend_on_referenced_packages
import 'package:maplibre_platform_interface/maplibre_platform_interface.dart';
import 'package:smartcar/features/maps/domain/entities/map_location.dart';
import 'package:smartcar/features/maps/domain/entities/passenger_map_selection.dart';
import 'package:smartcar/features/maps/presentation/pages/passenger_trip_discovery_map.dart';
import 'package:smartcar/features/maps/presentation/providers/maps_provider.dart';
import 'package:smartcar/features/reservations/data/journey_api.dart';

class _FakeJourneyApi extends JourneyApi {
  _FakeJourneyApi({this.shouldFail = false})
      : super(Dio(), () async => 'test-token');

  bool shouldFail;
  int calls = 0;

  @override
  Future<dynamic> request(
    String path, {
    String method = 'GET',
    RideData? body,
    RideData? query,
  }) async {
    expect(path, '/routes/directions');
    calls++;
    if (shouldFail) {
      throw DioException(
        requestOptions: RequestOptions(path: path),
        type: DioExceptionType.connectionError,
      );
    }
    return {
      'success': true,
      'route': {
        'distanceMeters': 6058.2,
        'distanceKm': 6.0582,
        'durationSeconds': 504.9,
        'durationMinutes': 9,
        'geometry': {
          'type': 'LineString',
          'coordinates': [
            [-9.5981, 30.4278],
            [-9.5850, 30.4210],
            [-9.5690, 30.4130],
            [-9.5520, 30.4060],
          ],
        },
      },
    };
  }
}

class _FakeMapLibrePlatform extends MapLibrePlatform {
  @override
  MapLibreMapState createWidgetState() => _FakeMapLibreMapState();
}

class _FakeMapLibreMapState extends MapLibreMapState {
  @override
  Widget build(BuildContext context) => const SizedBox.shrink();

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  setUp(() {
    MapLibrePlatform.instance = _FakeMapLibrePlatform();
  });
  const pickup = MapLocation(latitude: 30.4278, longitude: -9.5981);
  const destination = MapLocation(latitude: 30.4060, longitude: -9.5520);
  const selection = PassengerMapSelection(
    pickupLabel: 'Agadir Center',
    pickupLocation: pickup,
    destinationLabel: 'Ibn Zohr University',
    destinationLocation: destination,
  );

  testWidgets(
      'PassengerTripDiscoveryMap renders all OSRM road coordinates including intermediate points',
      (WidgetTester tester) async {
    final fakeApi = _FakeJourneyApi();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          journeyApiProvider.overrideWithValue(fakeApi),
          currentLocationProvider.overrideWith((ref) async => pickup),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: PassengerTripDiscoveryMap(
              trips: const [],
              selection: selection,
              onSelectionChanged: (_) {},
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(fakeApi.calls, 1);
    expect(find.text('6.1 km · 9 min road route'), findsOneWidget);

    final mapWidget = tester.widget<MapLibreMap>(find.byType(MapLibreMap));
    final routeLayer = mapWidget.layers
        .whereType<PolylineLayer>()
        .singleWhere((layer) => layer.id == 'passenger-selected-route');
    final line = routeLayer.list.single.geometry!;
    expect(line, isA<LineString>());
    expect(line.chain.positionCount, 4);
    expect(line.chain[1].y, closeTo(30.4210, 1e-6));
    expect(line.chain[1].x, closeTo(-9.5850, 1e-6));
    expect(line.chain[2].y, closeTo(30.4130, 1e-6));
    expect(line.chain[2].x, closeTo(-9.5690, 1e-6));
  });

  testWidgets(
      'PassengerTripDiscoveryMap shows retry error and never falls back to a straight line when routing fails',
      (WidgetTester tester) async {
    final fakeApi = _FakeJourneyApi(shouldFail: true);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          journeyApiProvider.overrideWithValue(fakeApi),
          currentLocationProvider.overrideWith((ref) async => pickup),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: PassengerTripDiscoveryMap(
              trips: const [],
              selection: selection,
              onSelectionChanged: (_) {},
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(fakeApi.calls, 1);
    expect(
      find.text(
          'Could not calculate a road route. Check your connection and retry.'),
      findsOneWidget,
    );
    expect(find.text('Retry'), findsOneWidget);

    final mapWidget = tester.widget<MapLibreMap>(find.byType(MapLibreMap));
    expect(mapWidget.layers.whereType<PolylineLayer>(), isEmpty);

    // Retry succeeds and renders all 4 road coordinates.
    fakeApi.shouldFail = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();

    expect(fakeApi.calls, 2);
    final updatedMap = tester.widget<MapLibreMap>(find.byType(MapLibreMap));
    final routeLayer = updatedMap.layers
        .whereType<PolylineLayer>()
        .singleWhere((layer) => layer.id == 'passenger-selected-route');
    expect(routeLayer.list.single.geometry!.chain.positionCount, 4);
  });
}
