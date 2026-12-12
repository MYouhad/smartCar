import 'package:dio/dio.dart';

import '../../domain/entities/publish_trip.dart';
import '../../domain/entities/trip.dart';
import '../../domain/repositories/trip_repository.dart';

class ApiTripRepository implements TripRepository {
  ApiTripRepository(this._dio, this._getIdToken);

  final Dio _dio;
  final Future<String?> Function() _getIdToken;

  Future<Options> _authorization() async {
    final token = await _getIdToken();
    if (token == null || token.isEmpty) {
      throw StateError('Sign in again to access your trips.');
    }
    return Options(headers: {'Authorization': 'Bearer $token'});
  }

  @override
  Future<List<Trip>> listMine() async {
    final response = await _dio.get<List<dynamic>>(
      '/trips',
      options: await _authorization(),
    );
    return response.data!
        .map((value) => _decode(value as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<Trip> getById(String id) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/trips/${Uri.encodeComponent(id)}',
      options: await _authorization(),
    );
    return _decode(response.data!);
  }

  @override
  Future<Trip> publish(PublishTrip details) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/trips',
      data: _encode(details),
      options: await _authorization(),
    );
    return _decode(response.data!);
  }

  static Map<String, dynamic> _encode(PublishTrip details) => {
        'origin': details.origin,
        'destination': details.destination,
        'departureAt': details.departureAt.toUtc().toIso8601String(),
        'vehicleId': details.vehicleId,
        'seats': details.seats,
        'originLatitude': details.originLatitude,
        'originLongitude': details.originLongitude,
        'destinationLatitude': details.destinationLatitude,
        'destinationLongitude': details.destinationLongitude,
      };

  @override
  Future<Trip> update(String id, PublishTrip details) async {
    final response = await _dio.patch<Map<String, dynamic>>(
      '/trips/${Uri.encodeComponent(id)}',
      data: _encode(details),
      options: await _authorization(),
    );
    return _decode(response.data!);
  }

  @override
  Future<Trip> cancel(String id) => _changeStatus(id, 'cancel');

  Future<Trip> _changeStatus(String id, String action) async {
    final response = await _dio.patch<Map<String, dynamic>>(
      '/trips/${Uri.encodeComponent(id)}/$action',
      data: <String, dynamic>{},
      options: await _authorization(),
    );
    return _decode(response.data!);
  }

  @override
  Future<Trip> start(String id) => _changeStatus(id, 'start');

  @override
  Future<Trip> complete(String id) => _changeStatus(id, 'complete');

  static Trip _decode(Map<String, dynamic> value) {
    final details = value['details'] as Map<String, dynamic>;
    final amount = details['contributionDh'];
    final contribution =
        amount == null ? null : num.parse(amount.toString()).toDouble();
    return Trip(
      id: value['id'] as String,
      confirmedPassengerNames:
          (value['confirmedPassengerNames'] as List<dynamic>?)?.cast<String>(),
      availableSeats: (details['availableSeats'] as num?)?.toInt(),
      status: switch (value['status']) {
        'published' => TripStatus.published,
        'cancelled' => TripStatus.cancelled,
        'in_progress' => TripStatus.inProgress,
        'completed' => TripStatus.completed,
        _ => throw const FormatException('Unknown trip status.'),
      },
      details: PublishTrip(
        origin: details['origin'] as String,
        destination: details['destination'] as String,
        departureAt: DateTime.parse(details['departureAt'] as String),
        vehicleId: details['vehicleId'] as String,
        seats: details['seats'] as int,
        contributionDh: contribution,
        originLatitude: (details['originLatitude'] as num?)?.toDouble(),
        originLongitude: (details['originLongitude'] as num?)?.toDouble(),
        destinationLatitude:
            (details['destinationLatitude'] as num?)?.toDouble(),
        destinationLongitude:
            (details['destinationLongitude'] as num?)?.toDouble(),
        routeDistanceKm: (details['routeDistanceKm'] as num?)?.toDouble(),
        vehicleCategory: details['vehicleCategory'] as String?,
        fuelType: details['fuelType'] as String?,
        fuelPriceDh: (details['fuelPriceDh'] as num?)?.toDouble(),
        fuelConsumptionLPer100Km:
            (details['fuelConsumptionLPer100Km'] as num?)?.toDouble(),
        estimatedTotalCostDh:
            (details['estimatedTotalCostDh'] as num?)?.toDouble(),
        confirmedPassengerCount:
            (details['confirmedPassengerCount'] as num?)?.toInt() ?? 0,
        confirmedSeats: (details['confirmedSeats'] as num?)?.toInt() ?? 0,
        totalOccupants: (details['totalOccupants'] as num?)?.toInt() ?? 1,
        pricingFinalizedAt: details['pricingFinalizedAt'] == null
            ? null
            : DateTime.tryParse(details['pricingFinalizedAt'] as String),
        pricingHistory: (details['pricingHistory'] as List<dynamic>?)
                ?.whereType<Map<String, dynamic>>()
                .toList() ??
            const [],
      ),
    );
  }
}
