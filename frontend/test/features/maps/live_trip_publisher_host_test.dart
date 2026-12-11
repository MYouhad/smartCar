import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:smartcar/features/maps/data/services/live_trip_location_service.dart';
import 'package:smartcar/features/maps/domain/entities/map_location.dart';
import 'package:smartcar/features/maps/presentation/providers/maps_provider.dart';
import 'package:smartcar/features/maps/presentation/widgets/live_trip_publisher_host.dart';

class FakeSocket implements LiveLocationSocket {
  @override
  void connect(String token) {}
  @override
  void dispose() {}
  @override
  void join(String tripId, void Function(Map<String, dynamic>) callback) {}
  @override
  void leave(String tripId) {}
  @override
  void onConnect(void Function() callback) {}
  @override
  void onTripEnded(void Function(String) callback) {}
  @override
  void onPosition(void Function(Map<String, dynamic>) callback) {}
  @override
  void publish(String tripId, MapLocation location) {}
}

class FakeLocationSource implements LiveLocationSource {
  @override
  Future<LocationPermission> checkPermission() async =>
      LocationPermission.whileInUse;
  @override
  Future<bool> isServiceEnabled() async => true;
  @override
  Future<LocationPermission> requestPermission() async =>
      LocationPermission.whileInUse;
  @override
  Stream<MapLocation> positions() => const Stream.empty();
}

class FakePublisherService extends LiveTripLocationService {
  FakePublisherService({this.failure})
      : super(
          socket: FakeSocket(),
          getIdToken: () async => 'token',
          locationSource: FakeLocationSource(),
        );
  final Object? failure;
  int starts = 0;
  int stops = 0;

  @override
  Future<void> startPublishing(String tripId) async {
    starts++;
    if (failure != null) throw failure!;
  }

  @override
  Future<void> stop() async {
    stops++;
  }
}

Widget hostApp(FakePublisherService service,
        {required bool active,
        ValueChanged<Object>? onError,
        String tripId = 'trip-1'}) =>
    ProviderScope(
      overrides: [
        liveTripLocationServiceProvider(tripId).overrideWith((ref) => service),
      ],
      child: MaterialApp(
        home: LiveTripPublisherHost(
          tripId: tripId,
          isActive: active,
          onUnavailable: onError,
          child: const Text('Trip'),
        ),
      ),
    );

void main() {
  testWidgets(
      'starts once across rebuilds and stops when trip becomes inactive',
      (tester) async {
    final service = FakePublisherService();
    await tester.pumpWidget(hostApp(service, active: true));
    await tester.pump();
    await tester.pumpWidget(hostApp(service, active: true));
    await tester.pump();
    expect(service.starts, 1);

    await tester.pumpWidget(hostApp(service, active: false));
    await tester.pump();
    expect(service.stops, 1);
  });

  testWidgets('stops publisher when host is disposed', (tester) async {
    final service = FakePublisherService();
    await tester.pumpWidget(hostApp(service, active: true));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    expect(service.stops, 1);
  });

  testWidgets('stops the previous publisher when the active trip changes',
      (tester) async {
    final first = FakePublisherService();
    final second = FakePublisherService();
    var tripId = 'trip-1';
    late StateSetter update;
    await tester.pumpWidget(ProviderScope(
      overrides: [
        liveTripLocationServiceProvider('trip-1').overrideWith((ref) => first),
        liveTripLocationServiceProvider('trip-2').overrideWith((ref) => second),
      ],
      child: MaterialApp(
        home: StatefulBuilder(builder: (context, setState) {
          update = setState;
          return LiveTripPublisherHost(
            tripId: tripId,
            isActive: true,
            child: TextButton(
              onPressed: () => update(() => tripId = 'trip-2'),
              child: const Text('Switch trip'),
            ),
          );
        }),
      ),
    ));
    await tester.pump();
    await tester.tap(find.text('Switch trip'));
    await tester.pump();
    await tester.pump();
    expect(first.stops, 1);
    expect(second.starts, 1);
  });

  testWidgets('reports permission or GPS errors without throwing from build',
      (tester) async {
    final service = FakePublisherService(
        failure: const LocationPermissionDeniedException());
    Object? error;
    await tester.pumpWidget(
        hostApp(service, active: true, onError: (value) => error = value));
    await tester.pump();
    await tester.pump();
    expect(error, isA<LocationPermissionDeniedException>());
    expect(find.text('Trip'), findsOneWidget);
  });
}
