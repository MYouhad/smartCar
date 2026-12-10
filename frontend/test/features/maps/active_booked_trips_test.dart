import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/maps/data/datasources/active_booked_trips_remote_datasource.dart';

void main() {
  test('maps authenticated active booking display fields from the API',
      () async {
    final dio = Dio(BaseOptions(baseUrl: 'http://localhost/api/v1'));
    RequestOptions? request;
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      request = options;
      handler.resolve(Response<dynamic>(
        requestOptions: options,
        statusCode: 200,
        data: {
          'trips': [
            {
              'bookingId': 'booking-1',
              'tripId': 'trip-1',
              'origin': 'Campus',
              'destination': 'City',
              'departureAt': '2026-12-08T08:00:00.000Z',
              'status': 'in_progress',
            },
          ],
        },
      ));
    }));
    final trips =
        await ActiveBookedTripsRemoteDataSource(dio, () async => 'id-token')
            .list();
    expect(request!.path, '/live-trips/active-bookings');
    expect(request!.headers['Authorization'], 'Bearer id-token');
    expect(trips.single.tripId, 'trip-1');
    expect(trips.single.origin, 'Campus');
    expect(trips.single.destination, 'City');
    dio.close(force: true);
  });
}
