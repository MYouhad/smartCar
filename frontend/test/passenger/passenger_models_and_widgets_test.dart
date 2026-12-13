import 'package:smartcar/features/trip_search/domain/entities/passenger_search.dart';
import 'package:smartcar/features/maps/domain/entities/map_location.dart';
import 'package:smartcar/features/maps/domain/entities/place_suggestion.dart';
import 'package:smartcar/features/maps/domain/entities/road_route.dart';
import 'package:dio/dio.dart';
import 'package:smartcar/core/services/firebase_auth_service.dart';
import 'package:smartcar/features/trip_search/data/datasources/trip_search_remote_datasource.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/core/constants/api_endpoints.dart';
import 'package:smartcar/features/reservations/domain/entities/reservation.dart';
import 'package:smartcar/features/reviews/domain/entities/review.dart';
import 'package:smartcar/features/trip_search/domain/entities/search_trips.dart';
import 'package:smartcar/features/trip_search/domain/entities/trip_search_filter.dart';

class _SearchAuth extends Fake implements FirebaseAuthService {
  @override
  Future<String?> getIdToken({bool forceRefresh = false}) async =>
      'passenger-token';
}

void main() {
  test(
      'authenticated passenger search sends the filters and decodes published ride details',
      () async {
    final dio = Dio();
    addTearDown(() => dio.close());
    const filter = TripSearchFilter(
        originPoint: MapLocation(latitude: 30, longitude: -9),
        destinationPoint: MapLocation(latitude: 30.1, longitude: -9.01),
        minSeats: 2,
        maxPrice: 13.16);
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      expect(options.path, '/trips/search');
      expect(options.method, 'GET');
      expect(options.queryParameters, filter.toQuery());
      expect(options.headers['Authorization'], 'Bearer passenger-token');
      handler.resolve(Response(requestOptions: options, data: {
        'pagination': {'page': 1, 'limit': 20, 'total': 1, 'totalPages': 1},
        'items': [
          {
            'id': 'trip',
            'status': 'published',
            'driver': {
              'id': 'driver',
              'fullName': 'Driver',
              'rating': 4.5,
              'universityVerified': true
            },
            'details': {
              'origin': 'Station',
              'destination': 'Gate',
              'originLatitude': 30,
              'originLongitude': -9,
              'destinationLatitude': 30.1,
              'destinationLongitude': -9.01,
              'seats': 2,
              'capacity': 3,
              'departureAt': '2028-03-01T12:15:00Z',
              'contributionDh': 13.16
            }
          }
        ]
      }));
    }));
    final result =
        await TripSearchRemoteDataSource(dio, _SearchAuth()).search(filter);
    final ride = result.items.single;
    expect(ride.driver.rating, 4.5);
    expect(ride.availableSeats, 2);
    expect(ride.contributionDh, 13.16);
    expect(ride.destinationLongitude, -9.01);
    expect(ride.departureAt.isUtc, isTrue);
  });
  test('Passenger filters preserve lat/lon, UTC minute, seats and centimes',
      () {
    const a = MapLocation(latitude: 30, longitude: -9);
    const b = MapLocation(latitude: 30.1, longitude: -9.1);
    const search = PassengerSearch(
        origin: a,
        userId: 'passenger',
        destination: PlaceSuggestion(
            location: b,
            name: 'Campus',
            address: '',
            category: '',
            importance: 0,
            searchText: 'Campus'),
        route: RoadRoute(
            distanceMeters: 12000,
            distanceKm: 12,
            durationSeconds: 900,
            durationMinutes: 15,
            points: [a, b]));
    final query = search
        .filter(2,
            seats: 2,
            budget: 13.16,
            departure: DateTime.parse('2027-05-02T00:30:00+01:00'))
        .toQuery();
    expect(query, {
      'originLatitude': 30,
      'originLongitude': -9,
      'destinationLatitude': 30.1,
      'destinationLongitude': -9.1,
      'destination': 'Campus',
      'minSeats': 2,
      'maxPrice': 13.16,
      'page': 2,
      'limit': 50,
      'date': '2027-05-01',
      'time': '23:30'
    });
  });
  group('Passenger Models & API Contract', () {
    test('TripSearchFilter builds expected query parameters', () {
      const filter = TripSearchFilter(
        departure: 'Agadir',
        destination: 'Campus',
        date: '2027-06-15',
        time: '08:00',
        minPrice: 10,
        maxPrice: 20,
        minSeats: 2,
      );

      expect(filter.toQuery(), {
        'departure': 'Agadir',
        'destination': 'Campus',
        'date': '2027-06-15',
        'time': '08:00',
        'minPrice': 10,
        'maxPrice': 20,
        'minSeats': 2,
        'page': 1,
        'limit': 20,
      });
    });

    test('SearchTripResult carries cash payment metadata and driver details',
        () {
      final trip = SearchTripResult(
        id: 'trip-1',
        status: 'published',
        origin: 'Agadir Centre',
        destination: 'Campus Ibn Zohr',
        departureAt: DateTime.utc(2027, 6, 15, 8, 30),
        availableSeats: 2,
        capacity: 3,
        contributionDh: 15,
        driver: const SearchTripDriver(
          id: 'drv-1',
          fullName: 'Youssef Amrani',
          university: 'Université Ibn Zohr',
          universityVerified: true,
        ),
        vehicle: null,
      );

      expect(trip.id, 'trip-1');
      expect(trip.driver.fullName, 'Youssef Amrani');
      expect(trip.paymentMethod, 'CASH');
      expect(trip.paymentTiming, 'DIRECT_BETWEEN_DRIVER_AND_PASSENGER');
      expect(trip.availableSeats, 2);
      expect(trip.capacity, 3);
    });

    test('Reservation & Review entities and ApiEndpoints match contract', () {
      final reservation = Reservation(
        id: 'res-1',
        tripId: 'trip-1',
        seatsBooked: 2,
        status: ReservationStatus.confirmed,
        createdAt: DateTime.utc(2027, 6, 14, 10),
        updatedAt: DateTime.utc(2027, 6, 14, 10, 5),
      );

      const summary = ReviewSummary(averageRating: 4.5, reviewCount: 1);
      final review = Review(
        id: 'rev-1',
        tripId: 'trip-1',
        reviewerId: 'pas-1',
        revieweeId: 'drv-1',
        rating: 5,
        comment: 'Great ride',
        createdAt: DateTime.utc(2027, 6, 16, 10),
        reviewerName: 'Salma',
      );

      expect(reservation.status, ReservationStatus.confirmed);
      expect(reservation.seatsBooked, 2);
      expect(summary.averageRating, 4.5);
      expect(review.comment, 'Great ride');
      expect(ApiEndpoints.acceptReservation('res-1'),
          '/reservations/res-1/accept');
      expect(ApiEndpoints.driverReservationRequests,
          '/reservations/driver/requests');
      expect(ApiEndpoints.driverIncomingReservations,
          '/reservations/driver/incoming');
    });
  });
}
