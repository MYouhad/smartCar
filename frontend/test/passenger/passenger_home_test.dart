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
import 'package:smartcar/features/reservations/presentation/pages/ride_journey.dart';
import 'package:smartcar/features/reservations/data/journey_api.dart';
import 'package:dio/dio.dart';

class _EmptyTrips extends JourneyApi {
  _EmptyTrips() : super(Dio(), () async => 'test');
  @override
  Future<dynamic> request(String path,
      {String method = 'GET', RideData? body, RideData? query}) async {
    expect(path, '/trips/search');
    expect(query?['destination'], 'Campus Nord');
    return {'items': []};
  }
}

void main() {
  for (final width in [320.0, 390.0, 487.0]) {
    testWidgets('Campus home shortcuts and search at $width px',
        (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = Size(width, 844);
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
              home:
                  Scaffold(body: PassengerHome(userId: '1', verified: true)))));
      await tester.pumpAndSettle();
      expect(find.text('Étudiant Certifié'), findsOneWidget);
      await tester.tap(find.text('Amphi Condorcet'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          'Amphi Condorcet');
      await tester.tap(find.byTooltip('Effacer'));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty);
      final manage = find.text('Gérer');
      await tester.scrollUntilVisible(manage, 170,
          scrollable: find.byType(Scrollable).first);
      await Scrollable.ensureVisible(tester.element(manage), alignment: 0.5);
      await tester.pumpAndSettle();
      await tester.tap(manage);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Campus Nord');
      await tester.tap(find.text('Enregistrer'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Campus Nord'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Campus Nord'));
      await tester.pumpAndSettle();
      expect(find.byType(RideJourney), findsOneWidget);
      expect(find.text('Tarification du trajet'), findsOneWidget);
      expect(find.text('Search trips'), findsNothing);
      expect(find.textContaining('Campus Nord'), findsOneWidget);
      expect(
          find.text('Aucun départ disponible pour le moment.'), findsOneWidget);
      expect(find.byType(Slider), findsOneWidget);
      await Scrollable.ensureVisible(
          tester.element(find.byTooltip('Augmenter le tarif')),
          alignment: 0.5);
      await tester.pump();
      await tester.tap(find.byTooltip('Augmenter le tarif'));
      await tester.pump();
      expect(tester.widget<Slider>(find.byType(Slider)).value, 10);
      final send = find.ancestor(
          of: find.text('Envoyer mon offre'),
          matching: find.byWidgetPredicate((w) => w is ElevatedButton));
      expect(tester.widget<ElevatedButton>(send).onPressed, isNull);
      expect(tester.takeException(), isNull);
    });
  }
}
