import 'package:dio/dio.dart';

import '../../domain/entities/active_booked_trip.dart';

class ActiveBookedTripsRemoteDataSource {
  const ActiveBookedTripsRemoteDataSource(this._dio, this._getIdToken);
  final Dio _dio;
  final Future<String?> Function() _getIdToken;

  Future<List<ActiveBookedTrip>> list() async {
    final token = await _getIdToken();
    if (token == null || token.isEmpty) {
      throw StateError('Sign in to view active trips.');
    }
    final response = await _dio.get<Map<String, dynamic>>(
      '/live-trips/active-bookings',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    final rows = (response.data?['trips'] as List?) ?? const [];
    return rows.map((value) {
      final row = Map<String, dynamic>.from(value as Map);
      return ActiveBookedTrip(
        bookingId: row['bookingId'].toString(),
        tripId: row['tripId'].toString(),
        origin: row['origin'].toString(),
        destination: row['destination'].toString(),
        departureAt: DateTime.parse(row['departureAt'].toString()),
      );
    }).toList(growable: false);
  }
}
