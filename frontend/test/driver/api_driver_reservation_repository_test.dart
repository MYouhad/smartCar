import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/driver/data/driver_reservation_repository.dart';

void main() {
  test('uses DEV 3 contract for pending requests and both decisions', () async {
    final dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'));
    addTearDown(dio.close);
    final requests = <RequestOptions>[];
    dio.interceptors.add(InterceptorsWrapper(onRequest: (request, handler) {
      requests.add(request);
      handler.resolve(Response(
        requestOptions: request,
        data: request.method == 'GET'
            ? [
                {
                  'id': 'booking-1',
                  'status': 'PENDING',
                  'seatsBooked': 2,
                  'passenger': {
                    'fullName': 'Salma',
                    'universityVerified': true,
                  },
                  'trip': {
                    'origin': 'Campus',
                    'departureAt': '2027-01-08T08:15:00Z',
                    'contributionDh': '15.00',
                  },
                },
              ]
            : <String, dynamic>{},
      ));
    }));
    final repository =
        ApiDriverReservationRepository.withToken(dio, () async => 'token');

    final pending = (await repository.listPending()).single;
    expect(pending.passengerName, 'Salma');
    expect(pending.seats, 2);
    expect(pending.contributionDh, 15);
    expect(pending.totalContributionDh, 30);
    await repository.decide(pending.id, DriverReservationStatus.accepted);
    await repository.decide('booking-2', DriverReservationStatus.rejected);

    expect(requests.map((request) => request.path), [
      '/reservations/driver/requests',
      '/reservations/booking-1/accept',
      '/reservations/booking-2/reject',
    ]);
    expect(requests.first.queryParameters, {'status': 'PENDING'});
    expect(requests.skip(1).map((request) => request.data), [isEmpty, isEmpty]);
    expect(requests.map((request) => request.headers['Authorization']),
        everyElement('Bearer token'));
  });
}
