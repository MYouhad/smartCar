import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/reservations/data/journey_api.dart';
import 'package:smartcar/features/reservations/presentation/pages/ride_journey.dart';

class _Api extends JourneyApi {
  _Api() : super(Dio(), () async => 'test');
  final trip = <String, dynamic>{
    'origin': 'Campus',
    'destination': 'Town',
    'departureAt': '2030-05-01T09:00:00Z',
    'status': 'published',
    'seats': 3,
    'availableSeats': 3,
    'contributionDh': 25,
    'driver': {'fullName': 'Driver'},
    'driverId': 'd'
  };
  int? quote;
  int offered = 25;
  String status = 'PENDING';
  int confirmations = 0;
  String? arrival;
  RideData? location;
  @override
  Future<dynamic> request(String path,
      {String method = 'GET', RideData? body, RideData? query}) async {
    if (path == '/trips/search/t') return {'details': trip};
    if (path == '/trips/search') {
      return {
        'items': [
          if (query?['origin'] == null)
            {'id': 't', 'details': trip, 'driver': trip['driver']}
        ]
      };
    }
    if (path == '/reservations') {
      expect(body?['tripId'], 't');
      expect(body?['offered_price'], 25);
      expect(body?['seatsBooked'], 2);
      return {'id': 'b'};
    }
    throw StateError(path);
  }

  @override
  Future<List<RideData>> group(String id) async => [
        {
          'id': 'b',
          'tripId': 't',
          'trip': trip,
          'status': status,
          'offered_price': offered,
          'seatsBooked': 2,
          'driver_price': quote,
          'accepted_price': status == 'PENDING' ? null : quote,
          'arrivedAt': arrival,
          'location': location,
          'canCancel': true,
          'canReview': true
        }
      ];
  @override
  Future<void> patch(String id, String action, RideData body) async {
    if (action == 'fare') {
      expect(body['previous'], offered);
      offered = body['price'];
      return;
    }
    expect(action, 'confirm');
    expect(body['price'], 30);
    confirmations++;
  }
}

void main() {
  testWidgets('requires a passenger decision and waits for server status',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final api = _Api();
    await tester.pumpWidget(ProviderScope(
        overrides: [journeyApiProvider.overrideWithValue(api)],
        child: const MaterialApp(home: RideJourney(destination: 'Town'))));
    await tester.pumpAndSettle();
    Future<void> tap(Finder target) async {
      await tester.scrollUntilVisible(target, 140,
          scrollable: find.byType(Scrollable).first);
      await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
      await tester.pump();
      await tester.tap(target);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    expect(find.text('Tarification du trajet'), findsOneWidget);
    await tap(find.byTooltip('Augmenter le tarif'));
    expect(find.text('30 DH'), findsNWidgets(2));
    await tap(find.byTooltip('Diminuer le tarif'));
    expect(tester.widget<Slider>(find.byType(Slider)).value, 25);
    tester.widget<Slider>(find.byType(Slider)).onChanged!(40);
    await tester.pump();
    expect(find.text('40 DH'), findsNWidgets(2));
    await tap(find.text('Réinitialiser au tarif annoncé (25 DH)'));
    expect(tester.widget<Slider>(find.byType(Slider)).value, 25);
    await tester.ensureVisible(find.byTooltip('Ajouter un passager'));
    await tap(find.byTooltip('Ajouter un passager'));
    expect(find.text('50 DH'), findsOneWidget);
    await tap(find.text('Envoyer mon offre'));
    expect(find.text('Smartcar Search Radar'), findsOneWidget);
    await tap(find.byTooltip('Augmenter l’offre'));
    expect(api.offered, 30);
    expect(find.text('30 DH'), findsOneWidget);
    await tap(find.byTooltip('Diminuer l’offre'));
    expect(api.offered, 25);
    await tap(find.byTooltip('Annuler la recherche'));
    await tester.tap(find.text('Continuer la recherche'));
    await tester.pump(const Duration(milliseconds: 500));
    api.quote = 30;
    Future<void> tick() async {
      await tester.pump(const Duration(seconds: 6));
      await tester.pump();
    }

    await tick();
    await tap(find.text('Voir les offres (1)'));
    expect(find.text('Available Drivers'), findsOneWidget);
    expect(find.text('Total : 60 DH'), findsOneWidget);
    await tap(find.text('Accepter à 30 DH'));
    expect(api.confirmations, 0);
    await tap(find.text('Accept & Confirm Ride'));
    expect(api.confirmations, 1);
    expect(find.text('Votre trajet est confirmé !'), findsNothing);
    api.status = 'CONFIRMED';
    await tick();
    expect(find.text('Votre trajet est confirmé !'), findsOneWidget);
    expect(find.text('60 DH'), findsOneWidget);
    api.location = {
      'latitude': 30.4,
      'longitude': -9.6,
      'updatedAt': DateTime.now().toIso8601String()
    };
    await tick();
    expect(find.text('Suivez votre conducteur'), findsOneWidget);
    expect(find.text('Votre conducteur est arrivé !'), findsNothing);
    api.arrival = '2030-05-01T08:58:00Z';
    await tick();
    expect(find.text('Votre conducteur est arrivé !'), findsOneWidget);
    api.trip['status'] = 'in_progress';
    await tick();
    expect(find.text('Trip in Progress'), findsOneWidget);
    api.trip['status'] = 'completed';
    api.status = 'COMPLETED';
    await tick();
    expect(find.text('Trip Completed'), findsOneWidget);
    expect(find.text('60 MAD total · Cash'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
