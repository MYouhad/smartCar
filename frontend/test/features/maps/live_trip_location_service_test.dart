import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:smartcar/features/maps/data/services/live_trip_location_service.dart';
import 'package:smartcar/features/maps/domain/entities/map_location.dart';
import 'package:smartcar/features/maps/domain/entities/live_driver_position.dart';

class FakeLocationSocket implements LiveLocationSocket {
  void Function()? connectedCallback;
  void Function(String)? endedCallback;
  void Function(Map<String, dynamic>)? positionCallback;
  final published = <MapLocation>[];
  final left = <String>[];
  int disposals = 0;
  Map<String, dynamic> joinResponse = const {};
  @override
  void connect(String token) {
    connectedCallback?.call();
  }

  @override
  void onConnect(void Function() callback) => connectedCallback = callback;
  @override
  void onTripEnded(void Function(String) callback) => endedCallback = callback;
  @override
  void onPosition(void Function(Map<String, dynamic>) callback) =>
      positionCallback = callback;
  @override
  void join(String tripId, void Function(Map<String, dynamic>) callback) =>
      callback(joinResponse);
  @override
  void publish(String tripId, MapLocation location) => published.add(location);
  @override
  void leave(String tripId) => left.add(tripId);
  @override
  void dispose() => disposals++;
}

class FakeLocationSource implements LiveLocationSource {
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission requestedPermission = LocationPermission.whileInUse;
  final controller = StreamController<MapLocation>.broadcast();
  @override
  Future<bool> isServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<LocationPermission> requestPermission() async => requestedPermission;
  @override
  Stream<MapLocation> positions() => controller.stream;
}

void main() {
  test('passenger marker visibility clears stale and unavailable positions',
      () {
    final now = DateTime.utc(2026);
    final fresh = LiveDriverPosition(
      location: const MapLocation(latitude: 31.6, longitude: -8),
      updatedAt: now.subtract(const Duration(seconds: 10)),
    );
    final stale = LiveDriverPosition(
      location: const MapLocation(latitude: 31.6, longitude: -8),
      updatedAt: now.subtract(const Duration(seconds: 61)),
    );
    expect(shouldShowLiveDriverPosition(fresh, now: now), isTrue);
    expect(shouldShowLiveDriverPosition(stale, now: now), isFalse);
    expect(shouldShowLiveDriverPosition(null, now: now), isFalse);
  });

  test('requests GPS permission, rate-limits driver updates and leaves on stop',
      () async {
    final socket = FakeLocationSocket();
    final gps = FakeLocationSource()..permission = LocationPermission.denied;
    var now = DateTime.utc(2026);
    final service = LiveTripLocationService(
      socket: socket,
      getIdToken: () async => 'firebase-token',
      locationSource: gps,
      clock: () => now,
    );
    await service.startPublishing('trip-1');
    expect(socket.published, isEmpty);
    gps.controller.add(const MapLocation(latitude: 31.6, longitude: -8));
    await Future<void>.delayed(Duration.zero);
    now = now.add(const Duration(milliseconds: 500));
    gps.controller.add(const MapLocation(latitude: 31.61, longitude: -8.01));
    await Future<void>.delayed(Duration.zero);
    now = now.add(const Duration(milliseconds: 600));
    gps.controller.add(const MapLocation(latitude: 31.62, longitude: -8.02));
    await Future<void>.delayed(Duration.zero);
    expect(socket.published, hasLength(2));
    await service.stop();
    expect(socket.left, ['trip-1']);
    await service.dispose();
    await gps.controller.close();
  });

  test('rejects invalid/stale passenger positions and accepts current position',
      () async {
    final socket = FakeLocationSocket();
    final now = DateTime.utc(2026);
    final service = LiveTripLocationService(
      socket: socket,
      getIdToken: () async => 'firebase-token',
      locationSource: FakeLocationSource(),
      clock: () => now,
    );
    socket.joinResponse = {
      'latitude': 31.6,
      'longitude': -8,
      'updatedAt': now.subtract(const Duration(seconds: 61)).toIso8601String(),
    };
    expect(await service.joinAsPassenger('trip-1'), isNull);
    socket.positionCallback?.call({
      'latitude': 91,
      'longitude': 0,
      'updatedAt': now.toIso8601String(),
    });
    socket.positionCallback?.call({
      'latitude': 31.6,
      'longitude': -8,
      'updatedAt': now.toIso8601String(),
    });
    await service.dispose();
  });

  test('replays the join location to listeners attached after the join ack',
      () async {
    final socket = FakeLocationSocket();
    final now = DateTime.utc(2026);
    socket.joinResponse = {
      'latitude': 31.6,
      'longitude': -8,
      'updatedAt': now.toIso8601String(),
    };
    final service = LiveTripLocationService(
      socket: socket,
      getIdToken: () async => 'firebase-token',
      locationSource: FakeLocationSource(),
      clock: () => now,
    );
    final initial = await service.joinAsPassenger('trip-1');
    expect(initial, isNotNull);
    await expectLater(service.positions.first, completion(initial));
    await service.dispose();
  });

  test('remote trip termination stops the driver GPS subscription', () async {
    final socket = FakeLocationSocket();
    final gps = FakeLocationSource();
    final service = LiveTripLocationService(
      socket: socket,
      getIdToken: () async => 'firebase-token',
      locationSource: gps,
    );
    await service.startPublishing('trip-1');
    socket.endedCallback?.call('different-trip');
    gps.controller.add(const MapLocation(latitude: 31.6, longitude: -8));
    await Future<void>.delayed(Duration.zero);
    expect(socket.published, hasLength(1));
    socket.endedCallback?.call('trip-1');
    await Future<void>.delayed(Duration.zero);
    gps.controller.add(const MapLocation(latitude: 31.7, longitude: -8.1));
    await Future<void>.delayed(Duration.zero);
    expect(socket.published, hasLength(1));
    expect(socket.left, ['trip-1']);
    await service.dispose();
    await gps.controller.close();
  });
}
