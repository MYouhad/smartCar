import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/core/constants/api_endpoints.dart';
import 'package:smartcar/features/reservations/data/models/reservation_model.dart';
import 'package:smartcar/features/reservations/domain/entities/reservation.dart';
import 'package:smartcar/features/reservations/presentation/pages/passenger_dashboard_view.dart';
import 'package:smartcar/features/reservations/presentation/providers/reservation_provider.dart';
import 'package:smartcar/features/reviews/data/models/review_model.dart';
import 'package:smartcar/features/trip_search/data/models/trip_search_model.dart';
import 'package:smartcar/features/trip_search/domain/entities/search_trips.dart';
import 'package:smartcar/features/trip_search/domain/entities/trip_search_filter.dart';
import 'package:smartcar/features/trip_search/presentation/providers/trip_search_provider.dart';

void main() {
  group('Developer 3 — Models & API Contract', () {
    test('TripSearchFilter builds expected query parameters', () {
      const filter = TripSearchFilter(
        origin: 'Agadir',
        destination: 'Campus',
        date: '2027-06-15',
        timeFrom: '08:00',
        timeTo: '10:00',
        maxPrice: 20,
        minSeats: 2,
        excludeMine: true,
      );

      expect(filter.hasActiveFilters, isTrue);
      expect(filter.toQueryParameters(), {
        'origin': 'Agadir',
        'destination': 'Campus',
        'date': '2027-06-15',
        'timeFrom': '08:00',
        'timeTo': '10:00',
        'maxPrice': 20,
        'minSeats': 2,
        'excludeMine': true,
      });
    });

    test('TripSearchModel decodes search item and trip details', () {
      final details = TripSearchModel.detailsFromJson({
        'id': 'trip-1',
        'status': 'published',
        'origin': 'Agadir Centre',
        'destination': 'Campus Ibn Zohr',
        'departureAt': '2027-06-15T08:30:00.000Z',
        'availableSeats': 2,
        'contributionDh': 15,
        'paymentMethod': 'CASH',
        'isOwnTrip': false,
        'driver': {
          'id': 'drv-1',
          'fullName': 'Youssef Amrani',
          'university': 'Université Ibn Zohr',
          'universityVerified': true,
          'averageRating': 4.8,
          'reviewCount': 5,
        },
        'vehicle': {
          'id': 'veh-1',
          'make': 'Dacia',
          'model': 'Sandero',
          'color': 'White',
          'year': 2022,
          'passengerCapacity': 4,
        },
        'paymentInfo': {
          'method': 'CASH',
          'note': 'Cash payment directly to the driver outside the app.',
        },
        'recentReviews': const [],
        'myBooking': {
          'id': 'bk-1',
          'status': 'PENDING',
          'seatsBooked': 1,
          'createdAt': '2027-06-14T12:00:00.000Z',
        },
      });

      expect(details.id, 'trip-1');
      expect(details.driver?.fullName, 'Youssef Amrani');
      expect(details.driver?.averageRating, 4.8);
      expect(details.vehicle?.displayLabel, 'Dacia Sandero (2022)');
      expect(details.myBooking?.status, 'PENDING');
      expect(details.paymentMethod, 'CASH');
    });

    test('ReservationModel decodes reservation & ReviewModel decodes summary',
        () {
      final reservation = ReservationModel.fromJson({
        'id': 'res-1',
        'tripId': 'trip-1',
        'passengerId': 'pas-1',
        'seatsBooked': 2,
        'status': 'CONFIRMED',
        'createdAt': '2027-06-14T10:00:00.000Z',
        'updatedAt': '2027-06-14T10:05:00.000Z',
        'paymentInfo': {
          'method': 'CASH',
          'note': 'Cash only',
        },
        'canCancel': true,
        'hasReviewed': false,
        'canReview': false,
      });

      expect(reservation.status, ReservationStatus.confirmed);
      expect(reservation.seatsBooked, 2);
      expect(reservation.canCancel, isTrue);

      final summary = ReviewModel.driverSummaryFromJson({
        'driverId': 'drv-1',
        'averageRating': 4.5,
        'reviewCount': 1,
        'reviews': [
          {
            'id': 'rev-1',
            'tripId': 'trip-1',
            'reviewerId': 'pas-1',
            'driverId': 'drv-1',
            'rating': 5,
            'comment': 'Great ride',
            'reviewerName': 'Salma',
            'createdAt': '2027-06-16T10:00:00.000Z',
          },
        ],
      });

      expect(summary.averageRating, 4.5);
      expect(summary.reviews.single.comment, 'Great ride');
      expect(ApiEndpoints.acceptReservation('res-1'), '/reservations/res-1/accept');
    });

    testWidgets('PassengerDashboardView renders search, reservations, and cash banner',
        (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            upcomingReservationsProvider.overrideWith((ref) async => const []),
            tripSearchResultsProvider.overrideWith(
              (ref) async => [
                SearchTripItem(
                  id: 'trip-1',
                  status: 'published',
                  origin: 'Agadir Centre',
                  destination: 'Campus Ibn Zohr',
                  departureAt: DateTime(2027, 6, 15, 8, 30),
                  availableSeats: 2,
                  contributionDh: 15,
                ),
              ],
            ),
          ],
          child: const MaterialApp(
            home: Scaffold(body: PassengerDashboardView()),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Search & Filter Trips'), findsOneWidget);
      expect(find.text('My Reservations'), findsOneWidget);
      expect(find.text('Ride History'), findsOneWidget);
      expect(find.textContaining('Cash payment only'), findsOneWidget);
      expect(find.text('Agadir Centre → Campus Ibn Zohr'), findsOneWidget);
    });
  });
}
