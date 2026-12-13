@TestOn('browser')
library;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maplibre/maplibre.dart';
import 'package:smartcar/features/home/presentation/pages/passenger_route_overlay.dart';
import 'package:smartcar/features/maps/domain/entities/map_location.dart';
import 'package:smartcar/features/maps/domain/entities/road_route.dart';

void main() {
  testWidgets('MapLibre projects the passenger route above the web map',
      (tester) async {
    const route = RoadRoute(
        distanceMeters: 251490,
        distanceKm: 251.49,
        durationSeconds: 10800,
        durationMinutes: 180,
        points: [
          MapLocation(latitude: 30.4278, longitude: -9.5981),
          MapLocation(latitude: 30.92, longitude: -9.04),
          MapLocation(latitude: 31.6295, longitude: -7.9811)
        ]);
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: MapLibreMap(
                options: MapOptions(
                    style: MapStyle.url(
                        'https://basemaps.cartocdn.com/gl/dark-matter-gl-style/style.json'),
                    initCamera: CameraUpdate.position(center: const Geographic(lat: 31, lon: -8.8), zoom: 7)),
                children: const [PassengerRouteOverlay(route: route)]))));
    final line = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is PassengerRoutePainter);
    for (int i = 0; i < 100 && line.evaluate().isEmpty; i++) {
      await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 150)));
      await tester.pump(const Duration(milliseconds: 150));
    }
    expect(line, findsOneWidget);
    final painter =
        tester.widget<CustomPaint>(line).painter! as PassengerRoutePainter;
    expect(painter.points.length, 3);
    expect((painter.points.first - painter.points.last).distance,
        greaterThan(100));
    expect(tester.getSize(line).width, greaterThan(100));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
