import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;

import '../../domain/entities/live_driver_position.dart';
import '../../domain/entities/map_location.dart';

abstract interface class LiveLocationSocket {
  void connect(String token);
  void onConnect(void Function() callback);
  void onPosition(void Function(Map<String, dynamic>) callback);
  void onTripEnded(void Function(String) callback);
  void join(String tripId, void Function(Map<String, dynamic>) callback);
  void publish(String tripId, MapLocation location);
  void leave(String tripId);
  void dispose();
}

abstract interface class LiveLocationSource {
  Future<bool> isServiceEnabled();
  Future<LocationPermission> checkPermission();
  Future<LocationPermission> requestPermission();
  Stream<MapLocation> positions();
}

class SocketIoLiveLocationSocket implements LiveLocationSocket {
  SocketIoLiveLocationSocket(this.serverUrl);
  final String serverUrl;
  io.Socket? _socket;

  @override
  void connect(String token) {
    final socket = io.io(
      serverUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .enableReconnection()
          .setAuth({'token': token})
          .build(),
    );
    _socket = socket..connect();
  }

  @override
  void onConnect(void Function() callback) =>
      _socket?.onConnect((_) => callback());

  @override
  void onPosition(void Function(Map<String, dynamic>) callback) {
    _socket?.on('driver:location', (value) {
      if (value is Map) callback(Map<String, dynamic>.from(value));
    });
  }

  @override
  void onTripEnded(void Function(String) callback) {
    _socket?.on('trip:location:ended', (value) {
      if (value is Map && value['tripId'] is String) callback(value['tripId'] as String);
    });
  }

  @override
  void join(String tripId, void Function(Map<String, dynamic>) callback) {
    _socket?.emitWithAck('trip:location:join', {'tripId': tripId},
        ack: (value) {
      if (value is Map) {
        final data = Map<String, dynamic>.from(value);
        callback(data['location'] is Map
            ? Map<String, dynamic>.from(data['location'] as Map)
            : const {});
      } else {
        callback(const {});
      }
    });
  }

  @override
  void publish(String tripId, MapLocation location) => _socket?.emit(
        'trip:location:update',
        {
          'tripId': tripId,
          'latitude': location.latitude,
          'longitude': location.longitude
        },
      );

  @override
  void leave(String tripId) =>
      _socket?.emit('trip:location:leave', {'tripId': tripId});

  @override
  void dispose() {
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
  }
}

class GeolocatorLiveLocationSource implements LiveLocationSource {
  @override
  Future<bool> isServiceEnabled() => Geolocator.isLocationServiceEnabled();
  @override
  Future<LocationPermission> checkPermission() => Geolocator.checkPermission();
  @override
  Future<LocationPermission> requestPermission() =>
      Geolocator.requestPermission();
  @override
  Stream<MapLocation> positions() => Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 10,
        ),
      ).map((position) => MapLocation(
            latitude: position.latitude,
            longitude: position.longitude,
          ));
}

class LiveTripLocationService {
  LiveTripLocationService({
    required LiveLocationSocket socket,
    required Future<String?> Function() getIdToken,
    LiveLocationSource? locationSource,
    DateTime Function()? clock,
  })  : _socket = socket,
        _getIdToken = getIdToken,
        _locationSource = locationSource ?? GeolocatorLiveLocationSource(),
        _clock = clock ?? DateTime.now;

  final LiveLocationSocket _socket;
  final Future<String?> Function() _getIdToken;
  final LiveLocationSource _locationSource;
  final DateTime Function() _clock;
  final _positions = StreamController<LiveDriverPosition?>.broadcast();
  StreamSubscription<MapLocation>? _gpsSubscription;
  String? _tripId;
  MapLocation? _lastPosition;
  DateTime? _lastSentAt;
  bool _publishing = false;
  bool _watchingAsPassenger = false;
  Timer? _staleTimer;
  LiveDriverPosition? _latestPassengerPosition;

  Stream<LiveDriverPosition?> get positions => Stream.multi((controller) {
        final subscription = _positions.stream.listen(controller.add);
        final latest = _latestPassengerPosition;
        if (latest != null) controller.add(latest);
        controller.onCancel = subscription.cancel;
      });

  Future<void> connect(String tripId) async {
    final token = await _getIdToken();
    if (token == null || token.isEmpty) {
      throw StateError('Authentication required');
    }
    _tripId = tripId;
    _socket.onPosition(_handlePosition);
    _socket.onTripEnded((endedTripId) {
      if (endedTripId == _tripId) unawaited(stop());
    });
    _socket.onConnect(() {
      if (_publishing) {
        final latest = _lastPosition;
        if (latest != null) _send(latest, force: true);
      } else if (_watchingAsPassenger && _tripId != null) {
        _socket.join(_tripId!, (payload) {
          final position = _parse(payload);
          if (position != null && !_positions.isClosed) {
            _positions.add(position);
          }
        });
      }
    });
    _socket.connect(token);
  }

  Future<void> startPublishing(String tripId) async {
    if (!await _locationSource.isServiceEnabled()) {
      throw const LiveLocationServiceDisabledException();
    }
    var permission = await _locationSource.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await _locationSource.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever ||
        permission == LocationPermission.unableToDetermine) {
      throw const LocationPermissionDeniedException();
    }
    _publishing = true;
    await connect(tripId);
    _gpsSubscription = _locationSource.positions().listen((location) {
      _lastPosition = location;
      _send(location);
    });
  }

  Future<LiveDriverPosition?> joinAsPassenger(String tripId) async {
    await connect(tripId);
    _watchingAsPassenger = true;
    final completer = Completer<LiveDriverPosition?>();
    _socket.join(tripId, (payload) {
      final position = _parse(payload);
      if (!completer.isCompleted) completer.complete(position);
    });
    return completer.future.timeout(
      const Duration(seconds: 5),
      onTimeout: () => null,
    );
  }

  void _send(MapLocation location, {bool force = false}) {
    if (!_publishing || !location.isValid || _tripId == null) return;
    final now = _clock();
    if (!force &&
        _lastSentAt != null &&
        now.difference(_lastSentAt!) < const Duration(seconds: 1)) {
      return;
    }
    _lastSentAt = now;
    _socket.publish(_tripId!, location);
  }

  void _handlePosition(Map<String, dynamic> payload) {
    final position = _parse(payload);
    if (position != null && !_positions.isClosed) _positions.add(position);
  }

  LiveDriverPosition? _parse(Map<String, dynamic> payload) {
    final lat = payload['latitude'];
    final lon = payload['longitude'];
    final updatedAt = DateTime.tryParse(payload['updatedAt']?.toString() ?? '');
    if (lat is! num || lon is! num || updatedAt == null) return null;
    final location =
        MapLocation(latitude: lat.toDouble(), longitude: lon.toDouble());
    if (!location.isValid) return null;
    final position =
        LiveDriverPosition(location: location, updatedAt: updatedAt);
    if (!position.isFresh(now: _clock())) return null;
    _staleTimer?.cancel();
    _latestPassengerPosition = position;
    _staleTimer = Timer(const Duration(seconds: 60), () {
      _latestPassengerPosition = null;
      if (!_positions.isClosed) _positions.add(null);
    });
    return position;
  }

  Future<void> stop() async {
    _publishing = false;
    _watchingAsPassenger = false;
    _staleTimer?.cancel();
    await _gpsSubscription?.cancel();
    final tripId = _tripId;
    if (tripId != null) _socket.leave(tripId);
    _socket.dispose();
    _tripId = null;
    _lastPosition = null;
    _lastSentAt = null;
    _latestPassengerPosition = null;
  }

  Future<void> dispose() async {
    await stop();
    await _positions.close();
  }
}

class LocationPermissionDeniedException implements Exception {
  const LocationPermissionDeniedException();
}

class LiveLocationServiceDisabledException implements Exception {
  const LiveLocationServiceDisabledException();
}
