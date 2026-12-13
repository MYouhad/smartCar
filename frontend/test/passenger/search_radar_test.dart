import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartcar/features/reservations/presentation/pages/search_radar.dart';

void main() {
  testWidgets(
      'shows real trip labels and missing-coordinate state without a fake route',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.dark(),
      home: Scaffold(
        body: SearchRadar(
          ride: {
            'seatsBooked': 1,
            'trip': {
              'origin': 'Agadir',
              'destination': 'Marrakech',
              'departureAt': '2027-01-15T08:30:00.000Z',
              'contributionDh': 35,
            },
          },
          requests: 1,
          responses: 0,
          online: true,
          onPrice: null,
          onCancel: () {},
          onView: () {},
          onDrivers: () {},
        ),
      ),
    ));
    await tester.pump();

    expect(find.text('Agadir'), findsWidgets);
    expect(find.text('Marrakech'), findsWidgets);
    expect(find.text('Radar actif • Recherche en cours'), findsOneWidget);
    expect(find.text('Les coordonnées des points sont indisponibles.'),
        findsOneWidget);
    expect(find.text('Schéma du trajet'), findsNothing);
  });
}
