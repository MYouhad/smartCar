import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/intl.dart';
import 'package:smartcar/core/network/dio_client.dart';
import 'package:smartcar/features/driver/data/driver_reservation_repository.dart';
import 'package:smartcar/features/driver/presentation/pages/driver_confirmed_ride_page.dart';
import 'package:smartcar/features/driver/presentation/pages/driver_home_page.dart';
import 'package:smartcar/features/driver/presentation/pages/driver_reservation_requests_page.dart';
import 'package:smartcar/features/notifications/presentation/providers/notifications_provider.dart';
import 'package:smartcar/features/trips/data/repositories/demo_trip_repository.dart';
import 'package:smartcar/features/trips/domain/entities/publish_trip.dart';
import 'package:smartcar/features/trips/domain/entities/trip.dart';
import 'package:smartcar/features/trips/presentation/providers/trip_provider.dart';
import 'package:smartcar/features/vehicles/data/demo_vehicle_repository.dart';
import 'package:smartcar/features/vehicles/presentation/vehicle_provider.dart';

Map<String, dynamic> _sampleReservation({
  String id = '32accc75-1111-2222-3333-444455556666',
  String tripId = 'trip-1',
  String tripStatus = 'published',
  DateTime? departureAt,
  double? acceptedPrice = 30,
  double? contributionDh = 25,
  int seatsBooked = 2,
  String? photoUrl,
  String? phone,
}) {
  final dt = departureAt ?? DateTime.now().add(const Duration(hours: 2));
  return {
    'id': id,
    'tripId': tripId,
    'passengerId': 'passenger-1',
    'offered_price': 25,
    'driver_price': acceptedPrice,
    'accepted_price': acceptedPrice,
    'seatsBooked': seatsBooked,
    'pickup_address': 'Agadir Hay Salam',
    'destination_address': 'Campus UIZ',
    'status': 'CONFIRMED',
    'rawStatus': 'CONFIRMED',
    'passenger': {
      'id': 'passenger-1',
      'fullName': 'Salma El Amrani',
      'university': 'Université Ibn Zohr (UIZ)',
      'universityVerified': true,
      if (photoUrl != null) 'photoUrl': photoUrl,
      if (phone != null) 'phone': phone,
    },
    'trip': {
      'id': tripId,
      'driverId': 'driver-1',
      'origin': 'Agadir Hay Salam',
      'destination': 'Campus UIZ',
      'departureAt': dt.toUtc().toIso8601String(),
      'availableSeats': 1,
      'seats': 3,
      'contributionDh': contributionDh,
      'routeDistanceKm': 14.5,
      'vehicleCategory': 'CAR',
      'fuelType': 'DIESEL',
      'estimatedTotalCostDh': 75.0,
      'confirmedPassengerCount': 1,
      'totalOccupants': 2,
      'status': tripStatus,
      'vehicle': {
        'id': 'veh-1',
        'make': 'Renault',
        'model': 'Clio 5',
        'color': 'Noire',
        'registrationNumber': '12345 | A | 33',
      },
      'pricingHistory': const [],
    },
  };
}

class _TrackingTripRepository extends DemoTripRepository {
  _TrackingTripRepository(Trip trip) : super(initialTrips: [trip]);

  final List<String> startedTripIds = [];

  @override
  Future<Trip> start(String id) async {
    startedTripIds.add(id);
    return super.start(id);
  }
}

void main() {
  testWidgets(
      'DriverConfirmedRidePage displays passenger info, fare, seats, and upcoming trip action',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final departure = DateTime.now().add(const Duration(hours: 3));
    final reservation = _sampleReservation(
      departureAt: departure,
      photoUrl:
          'data:image/png;base64,${base64Encode(base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+jFFcAAAAASUVORK5CYII='))}',
    );

    final dio = Dio();
    addTearDown(() => dio.close(force: true));
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      if (options.path == '/reservations/${reservation['id']}') {
        handler.resolve(Response(requestOptions: options, data: reservation));
        return;
      }
      if (options.path == '/reviews/user/passenger-1/summary') {
        handler.resolve(Response(
          requestOptions: options,
          data: {'averageRating': 4.9, 'reviewCount': 7},
        ));
        return;
      }
      handler.reject(DioException(requestOptions: options));
    }));

    final repo =
        ApiDriverReservationRepository.withToken(dio, () async => 'test-token');
    Trip? openedTrip;

    await tester.pumpWidget(ProviderScope(
      overrides: [
        tripRepositoryProvider.overrideWithValue(DemoTripRepository()),
      ],
      child: MaterialApp(
        home: DriverConfirmedRidePage(
          reservationId: reservation['id'] as String,
          initialReservation: reservation,
          repository: repo,
          onOpenTrip: (trip) async {
            openedTrip = trip;
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Trajet confirmé'), findsOneWidget);
    expect(find.text('Votre trajet est confirmé !'), findsOneWidget);
    expect(find.text('Proposition acceptée par le passager'), findsOneWidget);
    expect(find.text('Salma El Amrani'), findsOneWidget);
    expect(find.text('★ 4.9 (7 avis)'), findsOneWidget);
    expect(find.text('Université Ibn Zohr (UIZ)'), findsOneWidget);
    expect(find.text('Université vérifiée'), findsOneWidget);
    expect(find.text('Appeler'), findsOneWidget);
    expect(find.text('Message'), findsOneWidget);
    expect(find.text('Numéro non communiqué'), findsOneWidget);
    expect(find.text('2 places'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('2 places × 30.00 DH • Paiement en espèces'),
      140,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Agadir Hay Salam'), findsOneWidget);
    expect(find.text('Campus UIZ'), findsOneWidget);
    expect(
      find.textContaining(
          DateFormat('dd/MM/yyyy · HH:mm').format(departure.toLocal())),
      findsOneWidget,
    );
    expect(find.text('60.00 DH'), findsOneWidget);
    expect(find.text('2 places × 30.00 DH • Paiement en espèces'),
        findsOneWidget);

    final consultButton = find.text('Consulter le trajet');
    expect(consultButton, findsOneWidget);
    expect(find.text('Démarrer le trajet'), findsNothing);

    await tester.ensureVisible(consultButton);
    await tester.tap(consultButton);
    await tester.pumpAndSettle();
    expect(openedTrip?.id, 'trip-1');
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'DriverConfirmedRidePage starts ready trip and refreshes automatically on signal',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final pastDeparture = DateTime.now().subtract(const Duration(minutes: 5));
    var currentReservation = _sampleReservation(
      departureAt: pastDeparture,
      acceptedPrice: null,
      contributionDh: 20,
      seatsBooked: 1,
      phone: '+212600000000',
    );

    final dio = Dio();
    addTearDown(() => dio.close(force: true));
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      if (options.path == '/reservations/${currentReservation['id']}') {
        handler.resolve(
            Response(requestOptions: options, data: currentReservation));
        return;
      }
      if (options.path == '/reviews/user/passenger-1/summary') {
        handler.resolve(Response(
          requestOptions: options,
          data: {'averageRating': 0, 'reviewCount': 0},
        ));
        return;
      }
      handler.reject(DioException(requestOptions: options));
    }));

    final tripEntity = Trip(
      id: 'trip-1',
      status: TripStatus.published,
      details: PublishTrip(
        origin: 'Agadir Hay Salam',
        destination: 'Campus UIZ',
        departureAt: pastDeparture,
        vehicleId: 'veh-1',
        seats: 3,
        contributionDh: 20,
      ),
    );
    final tripRepo = _TrackingTripRepository(tripEntity);
    final repo =
        ApiDriverReservationRepository.withToken(dio, () async => 'test-token');
    Trip? openedTrip;

    await tester.pumpWidget(ProviderScope(
      overrides: [
        tripRepositoryProvider.overrideWithValue(tripRepo),
      ],
      child: MaterialApp(
        home: DriverConfirmedRidePage(
          reservationId: currentReservation['id'] as String,
          initialReservation: currentReservation,
          repository: repo,
          onOpenTrip: (trip) async {
            openedTrip = trip;
          },
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(find.text('Pas encore noté'), findsOneWidget);
    expect(find.text('+212600000000'), findsOneWidget);
    expect(find.text('Prêt à démarrer'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('20.00 DH'),
      140,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('20.00 DH'), findsOneWidget);

    // Simulate backend update triggered via notification signal.
    currentReservation = _sampleReservation(
      departureAt: pastDeparture,
      acceptedPrice: null,
      contributionDh: 15,
      seatsBooked: 1,
      phone: '+212600000000',
    );
    final container = ProviderScope.containerOf(
        tester.element(find.byType(DriverConfirmedRidePage)));
    container.read(confirmedRideSignalProvider.notifier).state = (
      notificationId: 'notif-1',
      reservationId: currentReservation['id'] as String,
    );
    await tester.pumpAndSettle();
    expect(find.text('15.00 DH'), findsOneWidget);

    // Start the trip.
    final startButton = find.text('Démarrer le trajet');
    await tester.ensureVisible(startButton);
    await tester.tap(startButton);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirmer le départ'));
    await tester.pumpAndSettle();

    expect(tripRepo.startedTripIds, ['trip-1']);
    expect(openedTrip?.status, TripStatus.inProgress);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'DriverHomePage automatically opens DriverConfirmedRidePage when passenger accepts',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final confirmed = _sampleReservation();
    var confirmedRows = <Map<String, dynamic>>[];

    final dio = Dio();
    addTearDown(() => dio.close(force: true));
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      if (options.path == '/reservations/driver/requests' &&
          options.queryParameters['status'] == 'CONFIRMED') {
        handler.resolve(Response(requestOptions: options, data: confirmedRows));
        return;
      }
      if (options.path == '/reservations/${confirmed['id']}') {
        handler.resolve(Response(requestOptions: options, data: confirmed));
        return;
      }
      if (options.path == '/reviews/user/passenger-1/summary') {
        handler.resolve(Response(
          requestOptions: options,
          data: {'averageRating': 4.8, 'reviewCount': 3},
        ));
        return;
      }
      handler.reject(DioException(requestOptions: options));
    }));

    final repo =
        ApiDriverReservationRepository.withToken(dio, () async => 'test-token');

    await tester.pumpWidget(ProviderScope(
      overrides: [
        driverApiDioProvider.overrideWithValue(dio),
        vehicleRepositoryProvider.overrideWithValue(DemoVehicleRepository()),
        tripRepositoryProvider.overrideWithValue(DemoTripRepository()),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: DriverHomePage(
          driverName: 'Anass',
          reservationRepository: repo,
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.byType(DriverConfirmedRidePage), findsNothing);

    // Passenger accepts the driver's offer -> backend sends notification and listConfirmed returns the ride.
    confirmedRows = [confirmed];
    final container =
        ProviderScope.containerOf(tester.element(find.byType(DriverHomePage)));
    container.read(confirmedRideSignalProvider.notifier).state = (
      notificationId: 'notif-confirmed-1',
      reservationId: confirmed['id'] as String,
    );
    await tester.pumpAndSettle();

    expect(find.byType(DriverConfirmedRidePage), findsOneWidget);
    expect(find.text('Salma El Amrani'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('60.00 DH'),
      140,
      scrollable: find.descendant(
        of: find.byType(DriverConfirmedRidePage),
        matching: find.byType(Scrollable),
      ).first,
    );
    expect(find.text('60.00 DH'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
      'DriverReservationRequestsPage auto-opens DriverConfirmedRidePage after quote acceptance',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    final pendingId = 'req-quote-1';
    final departure = DateTime.now().add(const Duration(hours: 2));
    var pendingRows = [
      {
        'id': pendingId,
        'offered_price': 25,
        'driver_price': null,
        'seatsBooked': 2,
        'pickup_latitude': 30.4,
        'pickup_longitude': -9.6,
        'destination_address': 'Campus UIZ',
        'passenger': {
          'id': 'passenger-1',
          'fullName': 'Salma El Amrani',
          'university': 'Université Ibn Zohr (UIZ)',
          'universityVerified': true,
        },
        'trip': {
          'origin': 'Agadir Hay Salam',
          'destination': 'Campus UIZ',
          'departureAt': departure.toUtc().toIso8601String(),
          'contributionDh': 25,
        },
      },
    ];
    var confirmedRows = <Map<String, dynamic>>[];
    final confirmed = _sampleReservation(id: pendingId, departureAt: departure);

    final dio = Dio();
    addTearDown(() => dio.close(force: true));
    dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      if (options.path == '/reservations/driver/requests' &&
          options.queryParameters['status'] == 'PENDING') {
        handler.resolve(Response(requestOptions: options, data: pendingRows));
        return;
      }
      if (options.path == '/reservations/driver/requests' &&
          options.queryParameters['status'] == 'CONFIRMED') {
        handler.resolve(Response(requestOptions: options, data: confirmedRows));
        return;
      }
      if (options.path == '/reservations/$pendingId/quote') {
        pendingRows = [];
        handler.resolve(Response(requestOptions: options, data: {'ok': true}));
        return;
      }
      if (options.path == '/reservations/$pendingId') {
        handler.resolve(Response(requestOptions: options, data: confirmed));
        return;
      }
      if (options.path == '/reviews/user/passenger-1/summary') {
        handler.resolve(Response(
          requestOptions: options,
          data: {'averageRating': 5.0, 'reviewCount': 2},
        ));
        return;
      }
      handler.reject(DioException(requestOptions: options));
    }));

    final repo =
        ApiDriverReservationRepository.withToken(dio, () async => 'test-token');

    await tester.pumpWidget(ProviderScope(
      overrides: [
        tripRepositoryProvider.overrideWithValue(DemoTripRepository()),
      ],
      child: MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: DriverReservationRequestsPage(repository: repo),
      ),
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Accept request'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send offer'));
    await tester.pumpAndSettle();
    expect(find.text('Salma El Amrani · offer sent'), findsOneWidget);

    // Passenger accepts the offer -> next poll discovers CONFIRMED reservation.
    confirmedRows = [confirmed];
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();

    expect(find.byType(DriverConfirmedRidePage), findsOneWidget);
    expect(find.text('Votre trajet est confirmé !'), findsOneWidget);
    expect(find.text('Salma El Amrani'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
