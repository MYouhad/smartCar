import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/services/firebase_auth_service.dart';
import '../../domain/entities/search_trips.dart';
import '../../domain/entities/trip_search_filter.dart';

class TripSearchRemoteDataSource {
  TripSearchRemoteDataSource(this._dio, FirebaseAuthService auth)
      : _getIdToken = auth.getIdToken;

  final Dio _dio;
  final Future<String?> Function() _getIdToken;

  Future<Options> _authorization() async {
    final token = await _getIdToken();
    if (token == null || token.isEmpty) {
      throw StateError('Sign in again to search trips.');
    }
    return Options(headers: {'Authorization': 'Bearer $token'});
  }

  Future<TripSearchPageResult> search(TripSearchFilter filter) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/trips/search',
      queryParameters: filter.toQuery(),
      options: await _authorization(),
    );

    final data = response.data!;
    final items = (data['items'] as List<dynamic>)
        .map((item) => _decode(item as Map<String, dynamic>))
        .toList();
    final pagination = data['pagination'] as Map<String, dynamic>;

    if (kDebugMode) {
      debugPrint(
          '[trips/search] page ${filter.page}, received ${items.length} of ${pagination["total"]}, coordinates ${filter.originPoint != null}/${filter.destinationPoint != null}');
    }
    return TripSearchPageResult(
      items: items,
      pagination: TripSearchPagination(
        page: (pagination['page'] as num).toInt(),
        limit: (pagination['limit'] as num).toInt(),
        total: (pagination['total'] as num).toInt(),
        totalPages: (pagination['totalPages'] as num).toInt(),
      ),
    );
  }

  Future<SearchTripResult> getDetails(String id) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/trips/search/${Uri.encodeComponent(id)}',
      options: await _authorization(),
    );
    return _decode(response.data!);
  }

  SearchTripResult _decode(Map<String, dynamic> value) {
    final details = value['details'] as Map<String, dynamic>;
    final driver = value['driver'] as Map<String, dynamic>?;
    final vehicle = value['vehicle'] as Map<String, dynamic>?;
    final contribution = details['contributionDh'];

    return SearchTripResult(
      id: value['id'] as String,
      status: value['status'] as String,
      originLatitude: double.tryParse(details['originLatitude'].toString()),
      originLongitude: double.tryParse(details['originLongitude'].toString()),
      destinationLatitude:
          double.tryParse(details['destinationLatitude'].toString()),
      destinationLongitude:
          double.tryParse(details['destinationLongitude'].toString()),
      origin: details['origin'] as String,
      destination: details['destination'] as String,
      departureAt: DateTime.parse(details['departureAt'] as String),
      availableSeats: (details['seats'] as num).toInt(),
      capacity: (details['capacity'] as num).toInt(),
      contributionDh: (contribution as num?)?.toDouble(),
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
      totalOccupants: (details['totalOccupants'] as num?)?.toInt() ?? 1,
      paymentMethod: details['paymentMethod'] as String? ?? 'CASH',
      paymentTiming: details['paymentTiming'] as String? ??
          'DIRECT_BETWEEN_DRIVER_AND_PASSENGER',
      matchScore: (value['matchScore'] as num?)?.toInt(),
      matchReasons: (value['matchReasons'] as List<dynamic>?)
              ?.whereType<String>()
              .toList() ??
          const [],
      routeCompatible: value['routeMatch'] is Map<String, dynamic>,
      driver: SearchTripDriver(
        id: driver?['id'] as String?,
        rating: (driver?['rating'] as num?)?.toDouble(),
        photoUrl: driver?['photoUrl'] as String?,
        fullName: driver?['fullName'] as String?,
        university: driver?['university'] as String?,
        universityVerified: driver?['universityVerified'] == true,
      ),
      vehicle: vehicle == null
          ? null
          : SearchTripVehicle(
              id: vehicle['id'] as String,
              make: vehicle['make'] as String,
              model: vehicle['model'] as String,
              color: vehicle['color'] as String?,
              year: (vehicle['year'] as num?)?.toInt(),
              passengerCapacity: (vehicle['passengerCapacity'] as num).toInt(),
              verificationStatus: vehicle['verificationStatus'] as String,
              vehicleType: vehicle['vehicleType'] as String?,
              fuelType: vehicle['fuelType'] as String?,
            ),
    );
  }
}
