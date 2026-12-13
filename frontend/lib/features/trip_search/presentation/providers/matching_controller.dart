import 'dart:async';
import 'dart:math';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../../../reservations/data/journey_api.dart';
import '../../domain/entities/passenger_search.dart';

class MatchRequest {
  MatchRequest(this.search, this.price, this.seats, this.departure);
  final PassengerSearch search;
  final double price;
  final int seats;
  final DateTime? departure;

  // Retain the idempotency key through transport failures and retries.
  late final String id = _uuid();
  String _uuid() {
    final random = Random.secure();
    return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replaceAllMapped(
        RegExp('[xy]'),
        (m) => (m[0] == 'x' ? random.nextInt(16) : 8 + random.nextInt(4))
            .toRadixString(16));
  }

  String get path => '/reservations/matching/$id';
  RideData get body => {
        'origin': {
          'name': 'Ma position',
          'latitude': search.origin.latitude,
          'longitude': search.origin.longitude
        },
        'destination': {
          'name': search.destination.name,
          'latitude': search.destination.location.latitude,
          'longitude': search.destination.location.longitude
        },
        'distanceKm': search.route.distanceKm,
        'durationMinutes': search.route.durationMinutes,
        'durationSeconds': search.route.durationSeconds,
        'points': [
          for (final p in search.route.points) [p.longitude, p.latitude]
        ],
        'price': price,
        'seats': seats,
        if (departure != null)
          'departure': departure!.toUtc().toIso8601String(),
      };
  Future<RideData> submit(JourneyApi api) async =>
      await api.request(path, method: 'PUT', body: body) as RideData;
}

class MatchingController extends ChangeNotifier {
  MatchingController(this.api, this.request, this.snapshot);
  final JourneyApi api;
  final MatchRequest request;
  RideData snapshot;
  final _photos = <String, String?>{};
  Timer? _timer;
  bool _refreshing = false, _queued = false, _disposed = false, _paused = false;
  bool busy = false, offline = false;
  String? error;
  String get status => snapshot['status'];
  bool get done => const ['expired', 'accepted', 'cancelled'].contains(status);
  List<RideData> get offers =>
      (snapshot['offers'] as List? ?? []).cast<RideData>();
  double get proposedPrice =>
      (snapshot['proposedPrice'] as num?)?.toDouble() ?? request.price;
  int get seats => snapshot['requestedSeats'] ?? request.seats;
  double get proposedTotal =>
      (snapshot['proposedTotal'] as num?)?.toDouble() ?? proposedPrice * seats;
  List<RideData> get accepted =>
      offers.where((o) => o['price'] == proposedPrice).toList();
  List<RideData> get counters =>
      offers.where((o) => o['price'] != proposedPrice).toList();
  int _generation = 0;
  static const unavailable = "This driver's offer is no longer available.";

  Future<RideData?> preview(RideData offer) async {
    if (busy || done || _disposed || offline) return null;
    busy = true;
    _generation++;
    _timer?.cancel();
    notifyListeners();
    try {
      final RideData details = await api.request('${request.path}/preview',
          method: 'POST', body: {'offerId': offer['id']});
      if (details['id'] != offer['id'] ||
          details['price'] != offer['price'] ||
          details['requestedSeats'] != seats) {
        error = unavailable;
        _queued = true;
        return null;
      }
      return details;
    } catch (e) {
      _failure(e);
      if (error == unavailable) _queued = true;
      return null;
    } finally {
      busy = false;
      if (!_disposed) {
        notifyListeners();
        _schedule();
      }
    }
  }

  void pause(bool value) {
    _paused = value;
    _timer?.cancel();
    if (!value) refresh();
  }

  void _schedule() {
    _timer?.cancel();
    if (_disposed || _paused || done || busy) return;
    _timer =
        Timer(_queued ? Duration.zero : const Duration(seconds: 6), refresh);
    _queued = false;
  }

  Future<void> refresh() async {
    if (_disposed || done || _paused) return;
    if (_refreshing || busy) {
      _queued = true;
      return;
    }
    _timer?.cancel();
    _refreshing = true;
    final generation = _generation;
    try {
      final RideData next = await api.request('${request.path}/refresh',
          method: 'POST', body: {'knownPhotos': _photos.keys.toList()});
      if (generation != _generation || _disposed) return;
      snapshot = next;
      _photos.removeWhere((id, _) => !offers.any((offer) => offer['id'] == id));
      for (final offer in offers) {
        final String id = offer['id'];
        if (offer.containsKey('photo')) _photos[id] = offer['photo'];
        offer['photo'] = _photos[id];
      }
      offline = false;
      error = null;
    } catch (e) {
      if (generation == _generation) _failure(e);
    } finally {
      _refreshing = false;
      if (!_disposed) {
        notifyListeners();
        _schedule();
      }
    }
  }

  void _failure(Object e) {
    final code = e is DioException ? e.response?.statusCode : null;
    offline = code == null || code >= 500;
    error = offline
        ? null
        : switch (code) {
            401 || 403 => 'Sign in with a verified account to continue.',
            404 || 409 => unavailable,
            _ => 'Request unavailable. Please try again.',
          };
  }

  Future<void> act(RideData? offer) async {
    if (_disposed || busy || done) return;
    busy = true;
    _generation++;
    _timer?.cancel();
    notifyListeners();
    try {
      if (offer == null) {
        snapshot = await api
            .request('${request.path}/cancel', method: 'POST', body: {});
      } else {
        final RideData result = await api.request(
            '/reservations/${offer['id']}/confirm',
            method: 'PATCH',
            body: {'price': offer['price']});
        if (result['status'] != 'CONFIRMED' || result['id'] != offer['id']) {
          throw StateError('Unconfirmed');
        }
        snapshot = {'status': 'accepted', 'bookingId': result['id']};
      }
      offline = false;
      error = null;
    } catch (e) {
      _failure(e);
      if (error == unavailable) _queued = true;
    } finally {
      busy = false;
      if (!_disposed) {
        notifyListeners();
        _schedule();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    super.dispose();
  }
}
