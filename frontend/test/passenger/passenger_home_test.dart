import 'dart:ui' as ui;
import 'dart:convert';
import 'package:smartcar/features/home/presentation/pages/passenger_route_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smartcar/features/home/presentation/pages/passenger_home.dart';
import 'package:smartcar/features/maps/domain/entities/map_location.dart';
import 'package:smartcar/features/maps/presentation/providers/maps_provider.dart';
import 'package:smartcar/features/reservations/presentation/providers/reservation_provider.dart';
import 'package:smartcar/features/trip_search/domain/entities/search_trips.dart';
import 'package:smartcar/features/trip_search/presentation/providers/trip_search_provider.dart';
import 'package:smartcar/features/trip_search/presentation/pages/trip_search_page.dart';
import 'package:smartcar/features/reservations/presentation/pages/ride_journey.dart';
import 'package:smartcar/features/reservations/data/journey_api.dart';
import 'package:dio/dio.dart';
import 'package:smartcar/features/maps/data/services/place_search_service.dart';

class _EmptyTrips extends JourneyApi {
  bool failOnce;
  bool withReplies = false;
  _EmptyTrips({this.failOnce = false}) : super(Dio(), () async => 'test');
  @override
  Future<dynamic> request(String path,
      {String method = 'GET', RideData? body, RideData? query}) async {
    if (path.endsWith('/photo')) return {'photo': null};
    if (path == '/trips/search/nearby-trip') {
      return {
        'id': 'nearby-trip',
        'details': {
          'origin': 'Centre',
          'destination': 'Campus Nord',
          'departureAt':
              DateTime.now().add(const Duration(days: 1)).toIso8601String(),
          'seats': 3,
          'capacity': 4,
          'contributionDh': 12.0,
          'originLatitude': 30.53,
          'originLongitude': -9.0,
          'destinationLatitude': 33.0,
          'destinationLongitude': -9.0,
        },
        'driver': {'id': '2', 'fullName': 'Sara Ben'},
        'vehicle': null,
      };
    }
    if (path == '/routes/directions') {
      expect(query?['endLat'], 33.0);
      if (failOnce) {
        withReplies = true;
        failOnce = false;
        throw StateError('Sign in again');
      }
      return {
        'route': {
          'distanceMeters': 380000,
          'distanceKm': 380,
          'durationSeconds': 14400,
          'durationMinutes': 240,
          'geometry': {
            'type': 'LineString',
            'coordinates': [
              [-9, 30],
              [-8, 31],
              [-9, 33]
            ]
          }
        }
      };
    }
    if (path == '/reservations/a/confirm') {
      expect(method, 'PATCH');
      expect(body?['price'], 415.82);
      return {'status': 'CONFIRMED', 'id': 'a'};
    }
    if (path.startsWith('/reservations/matching/')) {
      if (path.endsWith('/preview')) {
        expect(body?['offerId'], 'a');
        return {
          'id': 'a',
          'price': 415.82,
          'total': 831.64,
          'requestedSeats': 2,
          'origin': 'Centre',
          'destination': 'Campus Nord',
          'departure': DateTime.now().toIso8601String(),
          'driver': {'fullName': 'Driver a'},
          'vehicle': {'make': 'Brand', 'model': 'Model', 'color': 'Blue'}
        };
      }
      if (method == 'PUT') {
        expect(body?['price'], 415.82);
        expect(body?['seats'], 2);
        expect(body?['points'], hasLength(3));
        return {'status': 'pending'};
      }
      if (path.endsWith('/cancel')) return {'status': 'cancelled'};
      if (withReplies) {
        return {
          'status': 'offers_received',
          'offers': [
            for (final id in ['a', 'b', 'c'])
              <String, dynamic>{
                'id': id,
                'origin': 'Centre',
                'destination': 'Campus Nord',
                'seats': 3,
                'departure': DateTime.now()
                    .add(const Duration(hours: 1))
                    .toIso8601String(),
                'price': id != 'c' ? 415.82 : 420,
                'total': id != 'c' ? 831.64 : 840,
                'pickupKm': 1.5,
                'reviews': 2,
                'rating': '4.5',
                'driver': {
                  'fullName': 'Driver $id',
                  'universityVerified': true
                },
                'vehicle': {
                  'make': 'Brand',
                  'model': 'Model',
                  'color': 'Blue',
                  'verificationStatus': 'APPROVED'
                }
              }
          ]
        };
      }
      return {'status': 'searching', 'offers': [], 'invited': 0};
    }
    expect(path, '/trips/search');
    if (query?['destination'] != null) {
      expect(query?['destination'], 'Campus Nord');
    }
    return {'items': []};
  }
}

void main() {
  testWidgets(
      'Rechercher un trajet opens results before a destination is selected',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ProviderScope(
        overrides: [
          journeyApiProvider.overrideWithValue(_EmptyTrips()),
          currentLocationProvider.overrideWith(
              (_) async => const MapLocation(latitude: 30, longitude: -9)),
          myReservationsProvider.overrideWith((_) async => []),
          tripSearchProvider.overrideWith((_, filter) async =>
              const TripSearchPageResult(
                  items: [],
                  pagination: TripSearchPagination(
                      page: 1, limit: 50, total: 0, totalPages: 0))),
        ],
        child: const MaterialApp(
            home: Scaffold(
                body: PassengerHome(
                    displayName: 'Lina',
                    userId: 'passenger-1',
                    verified: true)))));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(TextField));
    await tester.tap(find.byType(TextField));
    await tester.pumpAndSettle();
    final action = find.text('Rechercher un trajet');
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();

    expect(find.byType(PassengerSearchResults), findsOneWidget);
    expect(find.text('Trips published by drivers'), findsOneWidget);
  });

  testWidgets('selected destination reaches search results and trip details',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'passenger.destinations.passenger-1': [
        jsonEncode(['Campus Nord', 'Campus Nord', 33.0, -9.0])
      ],
    });
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final trip = SearchTripResult(
      id: 'nearby-trip',
      status: 'published',
      origin: 'Centre',
      destination: 'Campus Nord',
      departureAt: DateTime.now().add(const Duration(days: 1)),
      availableSeats: 3,
      capacity: 4,
      contributionDh: 12,
      originLatitude: 30.53,
      originLongitude: -9,
      destinationLatitude: 33,
      destinationLongitude: -9,
      driver: const SearchTripDriver(
        id: '2',
        fullName: 'Sara Ben',
        university: null,
        universityVerified: true,
      ),
      vehicle: null,
    );
    await tester.pumpWidget(ProviderScope(
        overrides: [
          journeyApiProvider.overrideWithValue(_EmptyTrips()),
          currentLocationProvider.overrideWith(
              (_) async => const MapLocation(latitude: 30, longitude: -9)),
          myReservationsProvider.overrideWith((_) async => []),
          tripSearchProvider.overrideWith((_, filter) async =>
              TripSearchPageResult(
                  items: [trip],
                  pagination: const TripSearchPagination(
                      page: 1, limit: 50, total: 1, totalPages: 1))),
        ],
        child: const MaterialApp(
            home: Scaffold(
                body: PassengerHome(
                    displayName: 'Lina',
                    userId: 'passenger-1',
                    verified: true)))));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(TextField));
    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), 'Campus Nord');
    await tester.pump(const Duration(milliseconds: 100));
    final suggestion = find.ancestor(
        of: find.text('Campus Nord'), matching: find.byType(ListTile));
    expect(suggestion, findsWidgets);
    await tester.tap(suggestion.first);
    await tester.pumpAndSettle();

    final search = find.text('Rechercher un trajet');
    await tester.ensureVisible(search);
    await tester.tap(search);
    await tester.pumpAndSettle();
    expect(find.byType(TripSearchPage), findsOneWidget);

    await tester.tap(find.text('Trouver des trajets'));
    await tester.pumpAndSettle();
    expect(find.byType(PassengerSearchResults), findsOneWidget);
    expect(find.text('Voir les détails et réserver'), findsOneWidget);

    await tester.ensureVisible(find.text('Voir les détails et réserver'));
    await tester.tap(find.text('Voir les détails et réserver'));
    await tester.pumpAndSettle();
    expect(find.byType(RideJourney), findsOneWidget);
  });

  test('web route paint follows the bend and leaves the direct chord clear',
      () async {
    final recorder = ui.PictureRecorder();
    const painter =
        PassengerRoutePainter([Offset(10, 90), Offset(50, 10), Offset(90, 90)]);
    painter.paint(Canvas(recorder), const Size(100, 100));
    final picture = recorder.endRecording();
    final image = await picture.toImage(100, 100);
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    expect(data!.getUint32((10 * 100 + 50) * 4), 0xC6AAFFFF);
    expect(data.getUint32((50 * 100 + 30) * 4), 0xC6AAFFFF);
    expect(data.getUint32((90 * 100 + 50) * 4), 0);
    image.dispose();
    picture.dispose();
  });

  test(
      '60 km local results precede intercity matches and exclude bounding box corners',
      () async {
    final client = Dio();
    final boxes = <String>[];
    Map<String, dynamic> feature(String name, double lat, double lon) => {
          'geometry': {
            'coordinates': [lon, lat]
          },
          'properties': {'name': name}
        };
    client.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      boxes.add(options.queryParameters['bbox'] as String);
      handler.resolve(Response(requestOptions: options, data: {
        'features': boxes.length == 1
            ? [
                feature('Campus local', 30.53, -9),
                feature('Campus coin', 30.5, -8.5)
              ]
            : [feature('Campus', 33, -9)]
      }));
    }));
    final service = PlaceSearchService(client);
    final results = await service.search('Campus',
        near: const MapLocation(latitude: 30, longitude: -9), nearbyKm: 60);
    expect(results.map((p) => p.name), ['Campus local', 'Campus']);
    expect(boxes.length, 2);
    expect(double.parse(boxes.first.split(',').last), closeTo(30.54, .01));
  });
  for (final width in [320.0, 390.0, 487.0, 1024.0]) {
    testWidgets('Campus home shortcuts and search at $width px',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(ProviderScope(
          overrides: [
            journeyApiProvider
                .overrideWithValue(_EmptyTrips(failOnce: width == 390)),
            currentLocationProvider.overrideWith(
                (_) async => const MapLocation(latitude: 30, longitude: -9)),
            myReservationsProvider.overrideWith((_) async => []),
            tripSearchProvider.overrideWith((_, filter) async =>
                TripSearchPageResult(
                    items: [
                      for (final near in [false, true])
                        for (final fare in [
                          12.0,
                          if (near && width == 487) ...[9.5, 16.0]
                        ])
                          SearchTripResult(
                              id: '$near-$fare',
                              status: 'PUBLISHED',
                              origin: near ? 'Centre' : 'Gare',
                              destination: near ? 'Campus Nord' : 'Port',
                              originLatitude: near ? 30.53 : 31,
                              originLongitude: -9,
                              destinationLatitude: near ? 33 : 30.1,
                              destinationLongitude: -9,
                              departureAt:
                                  DateTime.now().add(const Duration(days: 1)),
                              availableSeats: fare == 12 ? 2 : 1,
                              capacity: 4,
                              contributionDh: width == 1024 ? null : fare,
                              driver: const SearchTripDriver(
                                  id: '2',
                                  fullName: 'Sara Ben',
                                  rating: 4.5,
                                  university: null,
                                  universityVerified: true),
                              vehicle: null)
                    ],
                    pagination: const TripSearchPagination(
                        page: 1, limit: 50, total: 2, totalPages: 1))),
          ],
          child: const MaterialApp(
              home: Scaffold(
                  drawer: Drawer(child: Text('Menu')),
                  body: PassengerHome(
                      displayName: 'Lina Test',
                      unread: true,
                      userId: '1',
                      verified: true)))));
      await tester.pumpAndSettle();
      expect(find.text('Bonjour, Lina'), findsOneWidget);
      expect(find.byType(BottomNavigationBar), findsNothing);
      expect(
          find.text(
              width == 487 ? '3 trajets disponibles' : '1 trajet disponible'),
          findsOneWidget);
      for (final label in [
        'Mes réservations',
        'Historique des trajets',
        'Trajets disponibles près de vous',
        'Élargir la zone',
        'Actualiser'
      ]) {
        expect(find.text(label), findsNothing);
      }
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('Gare'), findsNothing);
      await tester.tap(find.byTooltip('Open navigation menu'));
      await tester.pumpAndSettle();
      expect(find.text('Menu'), findsOneWidget);
      Navigator.pop(tester.element(find.text('Menu')));
      await tester.pumpAndSettle();
      final sheet = find.byType(DraggableScrollableSheet);
      expect(tester.widget<DraggableScrollableSheet>(sheet).controller!.size,
          lessThan(.5));
      final mapLabel = find.text('Carte disponible sur Android, iOS et Web');
      final before = tester.getCenter(mapLabel).dy;
      await tester.drag(find.text('Bonjour, Lina'), const Offset(0, 200));
      await tester.pumpAndSettle();
      expect(tester.getCenter(mapLabel).dy, greaterThan(before));
      await tester.drag(find.text('Bonjour, Lina'), const Offset(0, -610));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      expect(tester.widget<DraggableScrollableSheet>(sheet).controller!.size,
          greaterThan(.8));
      expect(tester.getTopLeft(find.text('Port')).dy,
          lessThan(tester.getTopLeft(find.text('Campus Nord')).dy));
      expect(find.text('333.6 km'), findsOneWidget);
      await tester.tap(find.text('Campus Nord').first);
      await tester.pumpAndSettle();
      expect(find.text('Gare'), findsNothing);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Campus Nord');
      if (width == 390) {
        expect(find.textContaining('Session expirée').hitTestable(),
            findsOneWidget);
        await tester.tap(find.byTooltip('Réessayer le trajet'));
        await tester.pumpAndSettle();
      }
      expect(find.textContaining('380.0 km').hitTestable(), findsOneWidget);
      await tester.tap(find.byTooltip('Effacer'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty);
      await tester.tap(find.text('Campus Nord').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Rechercher un trajet'));
      await tester.pump();
      await tester.tap(find.text('Rechercher un trajet'));
      await tester.pumpAndSettle();
      expect(find.byType(TripSearchPage), findsOneWidget);
      expect(find.text('Votre budget par place'), findsOneWidget);
      expect(
          find.textContaining('Prix recommandé par SmartCar'), findsOneWidget);
      expect(find.text('Campus Nord'), findsOneWidget);
      expect(find.text('380.0 km'), findsOneWidget);
      expect(find.text('240 min'), findsOneWidget);
      expect(find.text('416,82 DH'), findsOneWidget);
      if (width == 1024) {
        expect(find.textContaining('Aucun trajet disponible'), findsOneWidget);
        for (final (step, limit) in [
          ('Ajouter une place', 4),
          ('Retirer une place', 1),
        ]) {
          for (var i = 0; i < 3; i++) {
            await tester.tap(find.byTooltip(step));
            await tester.pump();
          }
          expect(find.text('$limit'), findsOneWidget);
          expect(
              tester
                  .widget<IconButton>(find.byWidgetPredicate(
                      (w) => w is IconButton && w.tooltip == step))
                  .onPressed,
              isNull);
        }
        for (final (label, count, expected) in [
          ('Diminuer le budget', 5, '411,82 DH'),
          ('Augmenter le budget', 15, '426,82 DH')
        ]) {
          for (var i = 0; i < count; i++) {
            await tester.tap(find.byTooltip(label));
            await tester.pump();
          }
          expect(find.text(expected), findsOneWidget);
          expect(
              tester
                  .widget<IconButton>(find.byWidgetPredicate(
                      (w) => w is IconButton && w.tooltip == label))
                  .onPressed,
              isNull);
        }
        return;
      }
      await tester.tap(find.byTooltip('Diminuer le budget'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Ajouter une place'));
      await tester.pumpAndSettle();
      expect(find.text('2'), findsOneWidget);
      expect(find.text('415,82 DH'), findsOneWidget);
      await tester.tap(find.text('Envoyer ma demande aux conducteurs'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Envoyer'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pump();
      expect(find.byType(RideMatching), findsOneWidget);
      if (width == 390) {
        expect(find.text('2 drivers accepted your offer!'), findsOneWidget);
        expect(find.text('Several drivers are interested in your trip.'),
            findsOneWidget);
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        final choose = find.text('Choose this driver').first;
        await tester.scrollUntilVisible(choose, 150,
            scrollable: find
                .descendant(
                    of: find.byType(RideMatching),
                    matching: find.byType(Scrollable))
                .first);
        await tester.pumpAndSettle();
        await tester.tap(choose);
        await tester.pumpAndSettle();
        expect(find.text('Confirm Booking'), findsOneWidget);
        expect(find.text('Reservation confirmed'), findsNothing);
        await tester.tap(find.text('Confirm'));
        await tester.pumpAndSettle();
        expect(find.text('Reservation confirmed'), findsOneWidget);
        await tester.pageBack();
      } else {
        expect(find.text('Looking for drivers...'), findsOneWidget);
        await tester.tap(find.text('Cancel request'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
        await tester.tap(find.text('Cancel request').last);
        await tester.pumpAndSettle();
        expect(
            find.text('Your ride request has been cancelled.'), findsOneWidget);
        await tester.tap(find.text('Back to pricing'));
      }
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Trouver des trajets'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Trouver des trajets'));
      await tester.pumpAndSettle();
      expect(find.byType(PassengerSearchResults), findsOneWidget);
      expect(find.textContaining('2 places · 415,82 DH'), findsOneWidget);
      expect(find.text('Centre'), findsOneWidget);
      expect(find.text('Gare'), findsNothing);
      expect(find.text('Voir les détails et réserver'), findsOneWidget);
      expect(find.text('4.5 / 5'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
