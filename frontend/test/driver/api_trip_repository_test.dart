import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/trips/data/repositories/trip_repository_impl.dart';
import 'package:smartcar/features/trips/domain/entities/publish_trip.dart';
import 'package:smartcar/features/trips/domain/entities/trip.dart';
import 'package:smartcar/features/trips/presentation/trip_api_error.dart';

void main() {
  const endpoint = '/trips/123';
  final departure = DateTime.parse('2026-12-03T10:30:00+01:00');
  final input = PublishTrip(
    origin: 'Gare',
    destination: 'Campus',
    departureAt: departure,
    vehicleId: 'v1',
    seats: 3,
    contributionDh: 15,
  );
  late Dio dio;
  late ApiTripRepository repository;
  late List<RequestOptions> requests;

  setUp(() {
    requests = [];
    dio = Dio(BaseOptions(baseUrl: 'https://example.test/api/v1'));
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      requests.add(options);
      final json = {
        'id': '123',
        'confirmedPassengerNames': ['Salma'],
        'status': switch (options.path.split('/').last) {
          'start' => 'in_progress',
          'complete' => 'completed',
          'cancel' => 'cancelled',
          _ => 'published',
        },
        'details': {
          'origin': input.origin,
          'destination': input.destination,
          'departureAt': '2026-12-03T09:30:00.000Z',
          'vehicleId': input.vehicleId,
          'seats': input.seats,
          'availableSeats': 2,
          'contributionDh': '15.00',
        },
      };
      handler.resolve(Response(
        requestOptions: options,
        data:
            options.method == 'GET' && options.path == '/trips' ? [json] : json,
      ));
    }));
    repository = ApiTripRepository(dio, () async => 'test-token');
  });

  tearDown(() => dio.close(force: true));

  test('reads list and detail with Firebase token and parses MySQL decimal',
      () async {
    final listed = (await repository.listMine()).single;
    final detail = await repository.getById('123');
    expect(listed.id, detail.id);
    expect(detail.details.departureAt, departure);
    expect(detail.details.contributionDh, 15);
    expect(detail.confirmedPassengerNames, ['Salma']);
    expect(detail.availableSeats, 2);
    expect(requests.map((request) => request.uri.path),
        ['/api/v1/trips', '/api/v1$endpoint']);
    expect(
        requests
            .every((r) => r.headers['Authorization'] == 'Bearer test-token'),
        isTrue);
  });

  test('publishes and edits with UTC and only the authorized fields', () async {
    await repository.publish(input);
    await repository.update('123', input);
    expect(requests.map((r) => r.method), ['POST', 'PATCH']);
    expect(requests.map((r) => r.path), ['/trips', endpoint]);
    for (final request in requests) {
      expect(request.data, {
        'origin': 'Gare',
        'destination': 'Campus',
        'departureAt': '2026-12-03T09:30:00.000Z',
        'vehicleId': 'v1',
        'seats': 3,
        'contributionDh': 15,
      });
    }
  });

  test('changes each status via the matching endpoint with an empty body',
      () async {
    expect((await repository.cancel('123')).status, TripStatus.cancelled);
    expect((await repository.start('123')).status, TripStatus.inProgress);
    expect((await repository.complete('123')).status, TripStatus.completed);
    expect(requests.map((r) => r.path),
        ['$endpoint/cancel', '$endpoint/start', '$endpoint/complete']);
    for (final request in requests) {
      expect(request.method, 'PATCH');
      expect(request.data, isEmpty);
    }
  });

  test('does not make a request without a Firebase token', () async {
    final anonymous = ApiTripRepository(dio, () async => null);
    await expectLater(anonymous.listMine(), throwsStateError);
    expect(requests, isEmpty);
  });

  test('shows a specific message for a server conflict', () {
    final request = RequestOptions(path: '$endpoint/start');
    final response = Response<void>(requestOptions: request, statusCode: 409);
    expect(
      tripApiErrorMessage(
        DioException.badResponse(
            statusCode: 409, requestOptions: request, response: response),
        'Erreur',
      ),
      contains('This trip has changed'),
    );
  });
}
