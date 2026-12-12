import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/reservations/data/journey_api.dart';
import 'package:smartcar/features/reservations/presentation/pages/driver_offers.dart';

RideData offer(String name, int fare, double rating, {bool expired = false}) =>
    {
      'id': name,
      'driver_price': fare,
      'offered_price': 25,
      'seatsBooked': 2,
      'rating': rating,
      'trips': 42,
      'expired': expired,
      'trip': {
        'origin': 'Université',
        'destination': 'Centre',
        'availableSeats': 3,
        'departureAt': '2030-05-01T08:00:00Z',
        'driver': {
          'fullName': name,
          'university': 'UIZ',
          'universityVerified': true
        },
        'vehicle': {'make': 'Renault', 'model': 'Clio', 'color': 'Bleu'}
      }
    };
void main() {
  testWidgets(
      'sorting keeps expired offers disabled and preserves driver selection',
      (tester) async {
    tester.view.physicalSize = const Size(320, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? chosen;
    final rows = [
      offer('Amina', 25, 4.9),
      offer('Imane', 20, 4.5),
      offer('Yassine', 15, 5, expired: true)
    ];
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: DriverOffers(
                rows: rows,
                available: (r) => r['expired'] == false,
                status: (_) => 'Expirée',
                online: true,
                onRadar: () {},
                onProfile: (_) {},
                onChoose: (r) => chosen = r['id']))));
    await tester.pumpAndSettle();
    double y(String name) => tester.getTopLeft(find.text(name)).dy;
    expect(y('Amina'), lessThan(y('Imane')));
    await tester.ensureVisible(find.text('Prix le plus bas'));
    await tester.tap(find.text('Prix le plus bas'));
    await tester.pumpAndSettle();
    expect(y('Imane'), lessThan(y('Amina')));
    expect(y('Amina'), lessThan(y('Yassine')));
    await tester.tap(find.text('Expirée').last);
    expect(chosen, isNull);
    await tester.tap(find.text('Accepter à 20 DH'));
    expect(chosen, 'Imane');
    await tester.ensureVisible(find.text('Mieux noté'));
    await tester.tap(find.text('Mieux noté'));
    await tester.pumpAndSettle();
    expect(y('Amina'), lessThan(y('Imane')));
  });
}
