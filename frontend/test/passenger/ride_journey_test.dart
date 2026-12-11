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
  String status = 'PENDING';
  int confirmations = 0;
  @override
  Future<dynamic> request(String path,
      {String method = 'GET', RideData? body, RideData? query}) async {
    if (path == '/trips/search/t') return {'details': trip};
    if (path == '/trips/search') return {'items': []};
    if (path == '/reservations') {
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
          'offered_price': 25,
          'seatsBooked': 2,
          'driver_price': quote,
          'accepted_price': status == 'PENDING' ? null : quote,
          'canReview': true
        }
      ];
  @override
  Future<void> patch(String id, String action, RideData body) async {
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
        child: const MaterialApp(home: RideJourney(tripId: 't'))));
    await tester.pumpAndSettle();
    Future<void> tap(Finder target) async {
      await tester.scrollUntilVisible(target, 140,
          scrollable: find.byType(Scrollable).first);
      await tester.tap(target);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
    }

    await tap(find.byTooltip('Add passenger'));
    expect(find.text('Total offer · 50 MAD'), findsOneWidget);
    await tap(find.text('Send Offer'));
    expect(find.text('No offers yet'), findsOneWidget);
    api.quote = 30;
    Future<void> tick() async {
      await tester.pump(const Duration(seconds: 6));
      await tester.pump();
    }

    await tick();
    await tap(find.text('View Responses (1)'));
    await tap(find.text('Accept Offer'));
    expect(api.confirmations, 0);
    await tap(find.text('Accept & Confirm Ride'));
    expect(api.confirmations, 1);
    expect(find.text('Your ride is confirmed!'), findsNothing);
    api.status = 'CONFIRMED';
    await tick();
    expect(find.text('Your ride is confirmed!'), findsOneWidget);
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
