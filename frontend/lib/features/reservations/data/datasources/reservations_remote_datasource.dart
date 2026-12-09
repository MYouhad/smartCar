import 'package:dio/dio.dart';

import '../../../../core/constants/api_endpoints.dart';
import '../../domain/entities/reservation.dart';
import '../models/reservation_model.dart';

class ReservationsRemoteDatasource {
  ReservationsRemoteDatasource(this._dio, this._getIdToken);

  final Dio _dio;
  final Future<String?> Function() _getIdToken;

  Future<Options> _authorization() async {
    final token = await _getIdToken();
    if (token == null || token.isEmpty) {
      throw StateError('Please sign in again to manage reservations.');
    }
    return Options(headers: {'Authorization': 'Bearer $token'});
  }

  Future<ReservationItem> createReservation({
    required String tripId,
    required int seatsBooked,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        ApiEndpoints.reservations,
        data: {
          'tripId': tripId,
          'seatsBooked': seatsBooked,
        },
        options: await _authorization(),
      );
      return ReservationModel.fromJson(response.data!);
    } on DioException catch (error) {
      throw StateError(_extractErrorMessage(error));
    }
  }

  Future<List<ReservationItem>> getMyReservations({String scope = 'all'}) async {
    try {
      final response = await _dio.get<List<dynamic>>(
        ApiEndpoints.myReservations,
        queryParameters: {'scope': scope},
        options: await _authorization(),
      );
      return (response.data ?? const [])
          .map((item) => ReservationModel.fromJson(item as Map<String, dynamic>))
          .toList();
    } on DioException catch (error) {
      throw StateError(_extractErrorMessage(error));
    }
  }

  Future<ReservationItem> cancelReservation(String reservationId) async {
    try {
      final response = await _dio.patch<Map<String, dynamic>>(
        ApiEndpoints.cancelReservation(reservationId),
        data: <String, dynamic>{},
        options: await _authorization(),
      );
      return ReservationModel.fromJson(response.data!);
    } on DioException catch (error) {
      throw StateError(_extractErrorMessage(error));
    }
  }

  static String _extractErrorMessage(DioException error) {
    final data = error.response?.data;
    if (data is Map<String, dynamic>) {
      final err = data['error'];
      if (err is String && err.isNotEmpty) return err;
      if (err is List && err.isNotEmpty) return err.first.toString();
    }
    return error.message ?? 'Unexpected network error.';
  }
}
