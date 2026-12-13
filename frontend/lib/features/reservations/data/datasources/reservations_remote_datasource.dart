import 'package:dio/dio.dart';

import '../../../../core/services/firebase_auth_service.dart';
import '../../domain/entities/reservation.dart';

class ReservationsRemoteDataSource {
  ReservationsRemoteDataSource(this._dio, FirebaseAuthService auth)
      : _getIdToken = auth.getIdToken;

  final Dio _dio;
  final Future<String?> Function() _getIdToken;

  Future<Options> _authorization() async {
    final token = await _getIdToken();
    if (token == null || token.isEmpty) {
      throw StateError('Sign in again to manage reservations.');
    }
    return Options(headers: {'Authorization': 'Bearer $token'});
  }

  Future<Reservation> create({
    required String tripId,
    required int seatsBooked,
    double? pickupLatitude,
    double? pickupLongitude,
    String? pickupAddress,
    double? destinationLatitude,
    double? destinationLongitude,
    String? destinationAddress,
  }) async {
    final payload = <String, dynamic>{
      'tripId': tripId,
      'seatsBooked': seatsBooked,
      if (pickupLatitude != null) 'pickup_latitude': pickupLatitude,
      if (pickupLongitude != null) 'pickup_longitude': pickupLongitude,
      if (pickupAddress != null && pickupAddress.trim().isNotEmpty)
        'pickup_address': pickupAddress.trim(),
      if (destinationLatitude != null)
        'destination_latitude': destinationLatitude,
      if (destinationLongitude != null)
        'destination_longitude': destinationLongitude,
      if (destinationAddress != null && destinationAddress.trim().isNotEmpty)
        'destination_address': destinationAddress.trim(),
    };
    final response = await _dio.post<Map<String, dynamic>>(
      '/reservations',
      data: payload,
      options: await _authorization(),
    );
    return decode(response.data!);
  }

  Future<List<Reservation>> listMine() async {
    final response = await _dio.get<List<dynamic>>(
      '/reservations/me',
      options: await _authorization(),
    );
    return response.data!
        .map((value) => decode(value as Map<String, dynamic>))
        .toList();
  }

  Future<List<Reservation>> listIncoming() async {
    final response = await _dio.get<List<dynamic>>(
      '/reservations/driver/incoming',
      options: await _authorization(),
    );
    return response.data!
        .map((value) => decode(value as Map<String, dynamic>))
        .toList();
  }

  Future<Reservation> getById(String id) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/reservations/${Uri.encodeComponent(id)}',
      options: await _authorization(),
    );
    return decode(response.data!);
  }

  Future<Reservation> cancel(String id) async {
    final response = await _dio.patch<Map<String, dynamic>>(
      '/reservations/${Uri.encodeComponent(id)}/cancel',
      data: const <String, dynamic>{},
      options: await _authorization(),
    );
    return decode(response.data!);
  }

  Future<Reservation> accept(String id) async {
    final response = await _dio.patch<Map<String, dynamic>>(
      '/reservations/${Uri.encodeComponent(id)}/accept',
      data: const <String, dynamic>{},
      options: await _authorization(),
    );
    return decode(response.data!);
  }

  Future<Reservation> reject(String id, {String? reason}) async {
    final response = await _dio.patch<Map<String, dynamic>>(
      '/reservations/${Uri.encodeComponent(id)}/reject',
      data: {'reason': reason?.trim() ?? ''},
      options: await _authorization(),
    );
    return decode(response.data!);
  }

  static ReservationStatus _status(String value) {
    return switch (value.toUpperCase()) {
      'CONFIRMED' => ReservationStatus.confirmed,
      'CANCELLED' => ReservationStatus.cancelled,
      'REJECTED' => ReservationStatus.rejected,
      'COMPLETED' => ReservationStatus.completed,
      _ => ReservationStatus.pending,
    };
  }

  static DateTime? _date(dynamic value) {
    if (value is! String || value.isEmpty) return null;
    return DateTime.tryParse(value);
  }

  static ReservationPerson? _person(dynamic value) {
    if (value is! Map<String, dynamic>) return null;
    return ReservationPerson(
      id: value['id']?.toString() ?? '',
      fullName: value['fullName'] as String?,
      university: value['university'] as String?,
      universityVerified: value['universityVerified'] == true,
    );
  }

  static Reservation decode(Map<String, dynamic> value) {
    final tripValue = value['trip'] as Map<String, dynamic>?;
    final vehicleValue = tripValue?['vehicle'] as Map<String, dynamic>?;

    ReservationTrip? trip;
    if (tripValue != null) {
      trip = ReservationTrip(
        id: tripValue['id'] as String,
        origin: tripValue['origin'] as String,
        destination: tripValue['destination'] as String,
        departureAt: _date(tripValue['departureAt']),
        seats: ((tripValue['availableSeats'] ?? tripValue['seats']) as num)
            .toInt(),
        status: tripValue['status'] as String,
        contributionDh: (tripValue['contributionDh'] as num?)?.toDouble(),
        routeDistanceKm: (tripValue['routeDistanceKm'] as num?)?.toDouble(),
        vehicleCategory: tripValue['vehicleCategory'] as String?,
        fuelType: tripValue['fuelType'] as String?,
        fuelPriceDh: (tripValue['fuelPriceDh'] as num?)?.toDouble(),
        fuelConsumptionLPer100Km:
            (tripValue['fuelConsumptionLPer100Km'] as num?)?.toDouble(),
        estimatedTotalCostDh:
            (tripValue['estimatedTotalCostDh'] as num?)?.toDouble(),
        confirmedPassengerCount:
            (tripValue['confirmedPassengerCount'] as num?)?.toInt() ?? 0,
        totalOccupants: (tripValue['totalOccupants'] as num?)?.toInt() ?? 1,
        pricingHistory: (tripValue['pricingHistory'] as List<dynamic>?)
                ?.whereType<Map<String, dynamic>>()
                .toList() ??
            const [],
        paymentMethod: tripValue['paymentMethod'] as String? ?? 'CASH',
        paymentTiming: tripValue['paymentTiming'] as String? ??
            'DIRECT_BETWEEN_DRIVER_AND_PASSENGER',
        driver: _person(tripValue['driver']),
        vehicle: vehicleValue == null
            ? null
            : ReservationVehicle(
                id: vehicleValue['id'] as String,
                make: vehicleValue['make'] as String,
                model: vehicleValue['model'] as String,
                color: vehicleValue['color'] as String?,
                year: (vehicleValue['year'] as num?)?.toInt(),
                passengerCapacity:
                    (vehicleValue['passengerCapacity'] as num).toInt(),
                verificationStatus:
                    vehicleValue['verificationStatus'] as String? ?? 'UNKNOWN',
                vehicleType: vehicleValue['vehicleType'] as String?,
                fuelType: vehicleValue['fuelType'] as String?,
              ),
      );
    }

    return Reservation(
      id: value['id'] as String,
      tripId: value['tripId'] as String,
      seatsBooked: (value['seatsBooked'] as num).toInt(),
      status: _status(value['status'] as String),
      offeredPrice: value['offered_price'] as num?,
      acceptedPrice: value['accepted_price'] as num?,
      driverPrice: value['driver_price'] as num?,
      expired: value['expired'] == true,
      rejectionReason: value['rejectionReason'] as String?,
      pickupLatitude: (value['pickup_latitude'] as num?)?.toDouble(),
      pickupLongitude: (value['pickup_longitude'] as num?)?.toDouble(),
      pickupAddress: value['pickup_address'] as String?,
      destinationLatitude: (value['destination_latitude'] as num?)?.toDouble(),
      destinationLongitude:
          (value['destination_longitude'] as num?)?.toDouble(),
      destinationAddress: value['destination_address'] as String?,
      createdAt: _date(value['createdAt']),
      updatedAt: _date(value['updatedAt']),
      trip: trip,
      passenger: _person(value['passenger']),
    );
  }
}
