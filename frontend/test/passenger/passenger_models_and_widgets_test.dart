import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/core/constants/api_endpoints.dart';
import 'package:smartcar/features/reservations/domain/entities/reservation.dart';
import 'package:smartcar/features/reviews/domain/entities/review.dart';
import 'package:smartcar/features/trip_search/domain/entities/search_trips.dart';
import 'package:smartcar/features/trip_search/domain/entities/trip_search_filter.dart';

void main() {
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

    test('SearchTripResult carries cash payment metadata and driver details', () {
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
      expect(ApiEndpoints.acceptReservation('res-1'), '/reservations/res-1/accept');
      expect(ApiEndpoints.driverReservationRequests, '/reservations/driver/requests');
      expect(ApiEndpoints.driverIncomingReservations, '/reservations/driver/incoming');
    });
  });
}
