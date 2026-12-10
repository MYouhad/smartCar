import '../../domain/entities/publish_trip.dart';
import '../../domain/entities/trip.dart';
import '../../domain/repositories/trip_repository.dart';

/// Session-only storage shared by the trip previews.
class DemoTripRepository implements TripRepository {
  DemoTripRepository({Iterable<Trip> initialTrips = const []})
      : _trips = [...initialTrips];

  final List<Trip> _trips;

  List<Trip> get publishedTrips => List.unmodifiable(_trips);

  @override
  Future<List<Trip>> listMine() async => publishedTrips;

  @override
  Future<Trip> getById(String id) async =>
      _trips.where((trip) => trip.id == id).first;

  int _editableTripIndex(String id, DateTime now) {
    final index = _trips.indexWhere((trip) => trip.id == id);
    if (index < 0 || !_trips[index].isUpcoming(now)) {
      throw StateError('This trip can no longer be edited or cancelled.');
    }
    return index;
  }

  @override
  Future<Trip> update(String id, PublishTrip details) async {
    final now = DateTime.now();
    final index = _editableTripIndex(id, now);
    if (!details.departureAt.isAfter(now)) {
      throw ArgumentError('The departure time must be in the future.');
    }
    return _trips[index] = Trip(
      id: id,
      details: details,
      confirmedPassengerNames: _trips[index].confirmedPassengerNames,
    );
  }

  @override
  Future<Trip> cancel(String id) async {
    final index = _editableTripIndex(id, DateTime.now());
    return _setStatus(index, TripStatus.cancelled);
  }

  @override
  Future<Trip> start(String id) async {
    final index = _trips.indexWhere((trip) => trip.id == id);
    if (index < 0 || !_trips[index].canStart(DateTime.now())) {
      throw StateError('This trip cannot be started.');
    }
    return _setStatus(index, TripStatus.inProgress);
  }

  @override
  Future<Trip> complete(String id) async {
    final index = _trips.indexWhere((trip) => trip.id == id);
    if (index < 0 || _trips[index].status != TripStatus.inProgress) {
      throw StateError('Only an active trip can be completed.');
    }
    return _setStatus(index, TripStatus.completed);
  }

  Trip _setStatus(int index, TripStatus status) {
    final trip = _trips[index];
    final updated = Trip(
      id: trip.id,
      details: trip.details,
      status: status,
      confirmedPassengerNames: trip.confirmedPassengerNames,
    );
    _trips[index] = updated;
    return updated;
  }

  @override
  Future<Trip> publish(PublishTrip details) async {
    var sequence = _trips.length + 1;
    while (_trips.any((trip) => trip.id == 'preview-$sequence')) {
      sequence++;
    }
    final trip = Trip(id: 'preview-$sequence', details: details);
    _trips.add(trip);
    return trip;
  }
}
