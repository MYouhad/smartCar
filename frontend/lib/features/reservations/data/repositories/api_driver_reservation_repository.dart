import 'package:dio/dio.dart';

import '../../../../core/constants/api_endpoints.dart';
import '../../../driver/data/driver_reservation_repository.dart';

class ApiDriverReservationRepository implements DriverReservationRepository {
  ApiDriverReservationRepository(this._dio, this._getIdToken);

  final Dio _dio;
  final Future<String?> Function() _getIdToken;

  Future<Options> _authorization() async {
    final token = await _getIdToken();
    if (token == null || token.isEmpty) {
      throw StateError('Please sign in again to manage reservation requests.');
    }
    return Options(headers: {'Authorization': 'Bearer $token'});
  }

  @override
  Future<List<DriverReservationRequest>> listPending() async {
    final response = await _dio.get<List<dynamic>>(
      ApiEndpoints.driverReservationRequests,
      queryParameters: const {'status': 'PENDING'},
      options: await _authorization(),
    );
    return (response.data ?? const [])
        .map((item) => _decodeRequest(item as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<void> decide(
    String requestId,
    DriverReservationStatus decision,
  ) async {
    if (decision == DriverReservationStatus.pending) {
      throw StateError('Decision must be accepted or rejected.');
    }
    final endpoint = decision == DriverReservationStatus.accepted
        ? ApiEndpoints.acceptReservation(requestId)
        : ApiEndpoints.rejectReservation(requestId);
    await _dio.patch<Map<String, dynamic>>(
      endpoint,
      data: const <String, dynamic>{},
      options: await _authorization(),
    );
  }

  static DriverReservationRequest _decodeRequest(Map<String, dynamic> json) {
    final passenger = json['passenger'] as Map<String, dynamic>?;
    final trip = json['trip'] as Map<String, dynamic>?;
    final statusStr = (json['status'] as String? ?? 'PENDING').toUpperCase();
    final status = switch (statusStr) {
      'CONFIRMED' => DriverReservationStatus.accepted,
      'REJECTED' => DriverReservationStatus.rejected,
      _ => DriverReservationStatus.pending,
    };

    return DriverReservationRequest(
      id: json['id'] as String,
      passengerName: passenger?['fullName'] as String? ?? 'Passenger',
      pickup: trip?['origin'] as String? ?? '',
      departureAt: DateTime.parse(
        trip?['departureAt'] as String? ?? DateTime.now().toIso8601String(),
      ),
      seats: (json['seatsBooked'] as num?)?.toInt() ?? 1,
      contributionDh: (trip?['contributionDh'] as num?)?.toInt(),
      isUniversityVerified:
          passenger?['universityVerified'] as bool? ?? false,
      status: status,
    );
  }
}
