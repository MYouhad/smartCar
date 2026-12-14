import 'package:smartcar/app/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/reservations/presentation/pages/confirmed_ride.dart';

void main() {
  testWidgets('confirmed ride uses the purple palette and keeps chat active',
      (tester) async {
    var chats = 0;
    final ride = <String, dynamic>{
      'id': '32ACCC75-1',
      'status': 'CONFIRMED',
      'pickup_address': 'agadir hay salam',
      'destination_address': 'marrakech',
      'seatsBooked': 2,
      'canCancel': true,
      'trip': <String, dynamic>{
        'origin': 'Agadir',
        'destination': 'Marrakech',
        'departureAt': '2027-12-14T08:15:00.000Z',
        'contributionDh': 81.24,
        'routeDistanceKm': 243.23,
        'fuelPriceDh': 16.7,
        'fuelConsumptionLPer100Km': 6.0,
        'estimatedTotalCostDh': 243.72,
        'confirmedPassengerCount': 2,
        'totalOccupants': 3,
        'driver': <String, dynamic>{
          'fullName': 'Anass abachouch',
          'university': 'Université Ibn Zohr',
          'universityVerified': true,
        },
        'vehicle': <String, dynamic>{
          'make': 'RENAULT',
          'model': 'CLIO 5',
          'color': 'black',
          'registrationNumber': '12345',
        },
      },
    };

    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.light(),
      home: Scaffold(
        body: ConfirmedRide(
          ride: ride,
          online: true,
          onChat: () => chats++,
          onSend: (_) async {},
          onCancel: () {},
        ),
      ),
    ));
    await tester.pumpAndSettle();

    expect(
        find.byWidgetPredicate((widget) =>
            widget is ColoredBox && widget.color == AppColors.surface),
        findsOneWidget);
    expect(find.text('Anass abachouch'), findsOneWidget);
    expect(find.text('RENAULT • CLIO 5 • black'), findsOneWidget);
    expect(find.text('agadir hay salam'), findsWidgets);
    expect(find.text('marrakech'), findsOneWidget);
    expect(find.text('81.24 DH'), findsOneWidget);

    await tester.ensureVisible(find.text('Message'));
    await tester.tap(find.text('Message'));
    expect(chats, 1);
  });
}
