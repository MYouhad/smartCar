import 'package:smartcar/features/home/presentation/widgets/app_drawer.dart';
import 'dart:io' show Platform;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../maps/presentation/providers/maps_provider.dart';
import 'package:flutter/material.dart';
import 'package:maplibre/maplibre.dart';
import '../../../maps/data/datasources/maps_remote_datasource.dart';
import '../../data/journey_api.dart';
import '../../../maps/domain/entities/road_route.dart';

const _style = 'https://tiles.openfreemap.org/styles/liberty';
Marker _marker(Geographic point, IconData icon, String label, Color color) =>
    Marker(
        point: point,
        size: const Size(44, 44),
        child: CircleAvatar(
            backgroundColor: color,
            child: Icon(icon, semanticLabel: label, color: Colors.white)));

bool get rideMapsAvailable => kIsWeb || Platform.isIOS || Platform.isAndroid;

class PinPicker extends ConsumerStatefulWidget {
  const PinPicker({super.key});
  @override
  ConsumerState<PinPicker> createState() => _PinPickerState();
}

class _PinPickerState extends ConsumerState<PinPicker> {
  Geographic? a, b;
  MapController? controller;
  RoadRoute? route;
  bool routing = false;
  String? routeError;

  Future<void> calculateRoute() async {
    final start = a;
    final end = b;
    if (start == null || end == null) return;
    setState(() {
      routing = true;
      routeError = null;
      route = null;
    });
    try {
      final response = await ref.read(journeyApiProvider).directions(
          startLat: start.lat.toDouble(),
          startLng: start.lon.toDouble(),
          endLat: end.lat.toDouble(),
          endLng: end.lon.toDouble());
      if (!mounted || a != start || b != end) return;
      setState(() => route = RoadRoute.fromJson(response));
      final bounds = [
        Geographic(lon: start.lon, lat: start.lat),
        ...route!.points
            .map((p) => Geographic(lon: p.longitude, lat: p.latitude)),
        Geographic(lon: end.lon, lat: end.lat)
      ];
      await controller?.animateCamera(
          CameraUpdate.points(bounds, padding: const EdgeInsets.all(56)));
    } catch (_) {
      if (mounted) {
        setState(() => routeError =
            'Could not calculate a road route. Check your connection and retry.');
      }
    } finally {
      if (mounted) setState(() => routing = false);
    }
  }

  Future<void> locate() async {
    try {
      final p = await MapsRemoteDataSource().getCurrentLocation();
      if (mounted) {
        await controller?.animateCamera(CameraUpdate.position(
            center: Geographic(lat: p.latitude, lon: p.longitude), zoom: 15));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('Location unavailable. Move the map to select a pin.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
          leadingWidth: 96,
          leading: const DrawerNavigation(),
          title: Text(a == null
              ? 'Tap pickup'
              : b == null
                  ? 'Tap destination'
                  : 'Check route pins'),
          actions: [
            IconButton(
                tooltip: 'Center on me',
                onPressed: locate,
                icon: const Icon(Icons.my_location))
          ]),
      body: SafeArea(
          child: Column(children: [
        Expanded(
            child: MapLibreMap(
                options: MapOptions(
                    style: MapStyle.url(_style),
                    initCamera: CameraUpdate.position(
                        center: const Geographic(lat: 30.42, lon: -9.59),
                        zoom: 12)),
                onMapCreated: (c) => controller = c,
                onClick: (event) {
                  setState(() {
                    if (a == null || b != null) {
                      a = event.point;
                      b = null;
                      route = null;
                      routeError = null;
                    } else {
                      b = event.point;
                    }
                  });
                  if (a != null && b != null) calculateRoute();
                },
                layers: [
              if (route != null)
                PolylineLayer(
                    id: 'selected-road-route',
                    polylines: [
                      Feature<LineString>(
                          id: 'route',
                          geometry: LineString.from(route!.points
                              .map((p) =>
                                  Geographic(lon: p.longitude, lat: p.latitude))
                              .toList()))
                    ],
                    color: const Expression<Color>.literal(Color(0xff0061a7)),
                    width: const Expression<num>.literal(5))
            ],
                children: [
              WidgetLayer(markers: [
                if (a != null)
                  _marker(
                      a!, Icons.trip_origin, 'Pickup', const Color(0xff0061a7)),
                if (b != null)
                  _marker(
                      b!, Icons.place, 'Destination', const Color(0xff263238))
              ])
            ])),
        if (routing) const LinearProgressIndicator(),
        if (route != null)
          Padding(
              padding: const EdgeInsets.all(8),
              child: Text(
                  '${route!.distanceKm.toStringAsFixed(1)} km · ${route!.durationMinutes} min estimated')),
        if (routeError != null)
          Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(children: [
                Expanded(
                    child: Text(routeError!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error))),
                TextButton(
                    onPressed: calculateRoute, child: const Text('Retry'))
              ])),
        const Padding(
            padding: EdgeInsets.all(12),
            child:
                Text('These pins will be shared with the selected drivers.')),
        Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
          TextButton(
              onPressed: () => setState(() {
                    a = b = null;
                  }),
              child: const Text('Reset')),
          FilledButton(
              onPressed: b == null || a == b || route == null || routing
                  ? null
                  : () => Navigator.pop(context, [
                        a!.lat.toDouble(),
                        a!.lon.toDouble(),
                        b!.lat.toDouble(),
                        b!.lon.toDouble()
                      ]),
              child: const Text('Use pins'))
        ])
      ])));
}

class JourneyMap extends ConsumerWidget {
  const JourneyMap(
      {super.key,
      required this.ride,
      required this.moving,
      this.embedded = false});
  final bool embedded;
  final RideData ride;
  final bool moving;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final live = moving && rideMapsAvailable
        ? ref.watch(liveTripPositionProvider(ride['tripId'])).valueOrNull
        : null;
    final saved = ride['location'];
    final position = live != null &&
            live.isFresh() &&
            (saved == null ||
                live.updatedAt.isAfter(DateTime.parse(saved['updatedAt'])))
        ? {
            'latitude': live.location.latitude,
            'longitude': live.location.longitude,
            'updatedAt': live.updatedAt.toIso8601String()
          }
        : saved;
    final l = position != null &&
            DateTime.now()
                    .difference(DateTime.parse(position['updatedAt']))
                    .inSeconds <
                60
        ? position
        : null;
    final route = l == null ? null : ride['route'];
    final driver =
        l == null ? null : Geographic(lat: l['latitude'], lon: l['longitude']);
    final key = moving ? 'destination' : 'pickup';
    final target =
        ride['${key}_latitude'] == null || ride['${key}_longitude'] == null
            ? null
            : Geographic(
                lat: ride['${key}_latitude'], lon: ride['${key}_longitude']);
    final points = [if (target != null) target, if (driver != null) driver];
    if (points.isEmpty) {
      return const Text(
          'No map pins available. Driver location has not been shared recently.');
    }
    final geometry = route == null
        ? <Geographic>[]
        : (route['points'] as List)
            .map((point) => Geographic(
                lon: (point[0] as num).toDouble(),
                lat: (point[1] as num).toDouble()))
            .toList();
    final cameraPoints = [...points, ...geometry];
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (rideMapsAvailable)
        SizedBox(
            height: embedded
                ? 365
                : MediaQuery.sizeOf(context).height *
                    (moving || driver != null ? 0.49 : 0.3),
            child: ClipRRect(
                borderRadius: BorderRadius.circular(18),
                child: MapLibreMap(
                    options: MapOptions(
                        style: MapStyle.url(_style),
                        initCamera: cameraPoints.length > 1
                            ? CameraUpdate.points(cameraPoints,
                                padding: embedded
                                    ? const EdgeInsets.fromLTRB(40, 95, 40, 110)
                                    : const EdgeInsets.all(52))
                            : CameraUpdate.position(
                                center: points.first, zoom: 15)),
                    layers: [
                      if (route != null)
                        PolylineLayer(
                            id: 'driver-route',
                            polylines: [
                              Feature<LineString>(
                                  id: 'remaining',
                                  geometry: LineString.from([
                                    for (final p in route['points'])
                                      Geographic(lon: p[0], lat: p[1])
                                  ]))
                            ],
                            color: const Expression<Color>.literal(
                                Color(0xff0061a7)),
                            width: const Expression<num>.literal(5))
                    ],
                    children: [
                      WidgetLayer(markers: [
                        if (target != null)
                          _marker(target, Icons.place, key,
                              const Color(0xff0061a7)),
                        if (driver != null)
                          _marker(driver, Icons.directions_car, 'Driver',
                              const Color(0xff263238))
                      ])
                    ]))),
      if (!embedded) ...[
        if (route != null)
          Text(
              '${(route["meters"] / 1000).toStringAsFixed(1)} km · ${(route["seconds"] / 60).ceil()} min to $key')
        else if (driver != null && target != null)
          const Text(
              'Road distance and ETA are unavailable. Retry when connected.'),
        if (driver == null)
          const Text('Waiting for the driver to share GPS.')
        else
          Text(
              'GPS updated ${TimeOfDay.fromDateTime(DateTime.parse(l["updatedAt"]).toLocal()).format(context)}')
      ]
    ]);
  }
}
