import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/dio_client.dart';
import '../../../core/services/firebase_auth_service.dart';

enum DriverReservationStatus { pending, accepted, rejected }

class DriverReservationRequest {
  const DriverReservationRequest({
    required this.id,
    required this.passengerName,
    required this.pickup,
    required this.departureAt,
    required this.seats,
    this.contributionDh,
    this.offeredPrice,
    this.photoUrl,
    this.rating,
    this.isUniversityVerified = false,
    this.status = DriverReservationStatus.pending,
  });

  final String id;
  final String passengerName;
  final String pickup;
  final DateTime departureAt;
  final int seats;
  final double? contributionDh;
  final num? offeredPrice;
  final String? photoUrl;
  final double? rating;
  final bool isUniversityVerified;
  final DriverReservationStatus status;

  double? get totalContributionDh {
    final rate = contributionDh;
    return rate == null ? null : rate * seats;
  }
}

/// Integration point for the reservations API.
abstract interface class DriverReservationRepository {
  Future<List<DriverReservationRequest>> listPending();
  Future<void> decide(String requestId, DriverReservationStatus decision);
}

class ApiDriverReservationRepository implements DriverReservationRepository {
  ApiDriverReservationRepository(this._dio, FirebaseAuthService auth)
      : _getIdToken = auth.getIdToken;

  ApiDriverReservationRepository.withToken(this._dio, this._getIdToken);

  final Dio _dio;
  final Future<String?> Function() _getIdToken;

  Future<Options> _authorization() async {
    final token = await _getIdToken();
    if (token == null || token.isEmpty) {
      throw StateError('Sign in again to manage reservation requests.');
    }
    return Options(headers: {'Authorization': 'Bearer $token'});
  }

  @override
  Future<List<DriverReservationRequest>> listPending() async {
    final response = await _dio.get<List<dynamic>>(
      '/reservations/driver/requests',
      queryParameters: {'status': 'PENDING'},
      options: await _authorization(),
    );

    return response.data!
        .where((row) => row["driver_price"] == null && row["expired"] != true)
        .map((value) {
      final map = value as Map<String, dynamic>;
      final trip = map['trip'] as Map<String, dynamic>;
      final passenger = map['passenger'] as Map<String, dynamic>?;
      final contribution = map['offered_price'] ?? trip['contributionDh'];
      return DriverReservationRequest(
        id: map['id'] as String,
        offeredPrice: map['offered_price'] as num?,
        passengerName: passenger?['fullName'] as String? ?? 'Passenger',
        pickup: map['offered_price'] != null &&
                map['pickup_latitude'] != null &&
                map['pickup_longitude'] != null
            ? '${map["pickup_latitude"].toStringAsFixed(4)}, ${map["pickup_longitude"].toStringAsFixed(4)} → ${map["destination_address"] ?? trip["destination"]}'
            : trip['origin'] as String,
        departureAt: DateTime.parse(trip['departureAt'] as String),
        seats: (map['seatsBooked'] as num).toInt(),
        contributionDh:
            contribution == null ? null : num.parse('$contribution').toDouble(),
        isUniversityVerified: passenger?['universityVerified'] == true,
      );
    }).toList();
  }

  Future<void> quote(String id, num price,
      {Map<String, double>? location}) async {
    await _dio.patch('/reservations/$id/quote',
        data: {'price': price, if (location != null) 'location': location},
        options: await _authorization());
  }

  @override
  Future<void> decide(
      String requestId, DriverReservationStatus decision) async {
    if (decision == DriverReservationStatus.pending) {
      throw ArgumentError.value(decision, 'decision', 'A decision is required');
    }
    final action =
        decision == DriverReservationStatus.accepted ? 'accept' : 'reject';
    await _dio.patch<Map<String, dynamic>>(
      '/reservations/${Uri.encodeComponent(requestId)}/$action',
      data: const <String, dynamic>{},
      options: await _authorization(),
    );
  }

  /// Lists confirmed reservations for the signed-in driver using the existing API.
  Future<List<Map<String, dynamic>>> listConfirmed({String? tripId}) async {
    final response = await _dio.get<List<dynamic>>(
      '/reservations/driver/requests',
      queryParameters: {
        'status': 'CONFIRMED',
        if (tripId != null) 'tripId': tripId,
      },
      options: await _authorization(),
    );
    return (response.data ?? const <dynamic>[])
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  /// Fetches a single reservation by ID for the participating driver.
  Future<Map<String, dynamic>> getReservation(String reservationId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/reservations/${Uri.encodeComponent(reservationId)}',
      options: await _authorization(),
    );
    return Map<String, dynamic>.from(response.data!);
  }

  /// Fetches the review summary for a user (e.g. passenger rating & count).
  Future<({double averageRating, int reviewCount})?> getUserReviewSummary(
      String userId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/reviews/user/${Uri.encodeComponent(userId)}/summary',
        options: await _authorization(),
      );
      final data = response.data;
      if (data == null) return null;
      final count = (data['reviewCount'] as num?)?.toInt() ?? 0;
      final avg = (data['averageRating'] as num?)?.toDouble() ?? 0;
      return (averageRating: avg, reviewCount: count);
    } catch (_) {
      return null;
    }
  }
}

final apiDriverReservationRepositoryProvider =
    Provider<DriverReservationRepository>((ref) {
  return ApiDriverReservationRepository(
    ref.watch(driverApiDioProvider),
    FirebaseAuthService(),
  );
});

/// Demo data is kept only for the current session.
class DemoDriverReservationRepository implements DriverReservationRepository {
  DemoDriverReservationRepository(Iterable<DriverReservationRequest> requests)
      : _requests = {for (final request in requests) request.id: request};

  final Map<String, DriverReservationRequest> _requests;

  List<DriverReservationRequest> get requests =>
      List.unmodifiable(_requests.values);

  @override
  Future<List<DriverReservationRequest>> listPending() async => requests
      .where((request) => request.status == DriverReservationStatus.pending)
      .toList();

  @override
  Future<void> decide(
      String requestId, DriverReservationStatus decision) async {
    final request = _requests[requestId];
    if (request == null ||
        request.status != DriverReservationStatus.pending ||
        decision == DriverReservationStatus.pending) {
      throw StateError('This request cannot be processed.');
    }
    _requests[requestId] = DriverReservationRequest(
      id: request.id,
      passengerName: request.passengerName,
      pickup: request.pickup,
      departureAt: request.departureAt,
      seats: request.seats,
      contributionDh: request.contributionDh,
      photoUrl: request.photoUrl,
      rating: request.rating,
      isUniversityVerified: request.isUniversityVerified,
      status: decision,
    );
  }
}
