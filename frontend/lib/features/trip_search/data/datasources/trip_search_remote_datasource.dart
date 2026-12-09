import 'package:dio/dio.dart';

import '../../../../core/constants/api_endpoints.dart';
import '../../domain/entities/search_trips.dart';
import '../../domain/entities/trip_search_filter.dart';
import '../models/trip_search_model.dart';

class TripSearchRemoteDatasource {
  TripSearchRemoteDatasource(this._dio, this._getIdToken);

  final Dio _dio;
  final Future<String?> Function() _getIdToken;

  Future<Options> _authorization() async {
    final token = await _getIdToken();
    if (token == null || token.isEmpty) {
      throw StateError('Please sign in again to search trips.');
    }
    return Options(headers: {'Authorization': 'Bearer $token'});
  }

  Future<List<SearchTripItem>> searchTrips(TripSearchFilter filter) async {
    final response = await _dio.get<List<dynamic>>(
      ApiEndpoints.tripSearch,
      queryParameters: filter.toQueryParameters(),
      options: await _authorization(),
    );
    return (response.data ?? const [])
        .map((item) =>
            TripSearchModel.searchItemFromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<PassengerTripDetails> getTripDetails(String tripId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      ApiEndpoints.tripDetails(tripId),
      options: await _authorization(),
    );
    return TripSearchModel.detailsFromJson(response.data!);
  }
}
