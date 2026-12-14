import '../../../../app/theme/app_colors.dart';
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

const _style =
    'https://basemaps.cartocdn.com/gl/dark-matter-gl-style/style.json';
Marker _marker(Geographic point, IconData icon, String label, Color color) =>
    Marker(
        point: point,
        size: const Size(44, 44),
        child: CircleAvatar(
            backgroundColor: color,
            child: Icon(icon, semanticLabel: label, color: Colors.white)));

bool get rideMapsAvailable => kIsWeb || Platform.isIOS || Platform.isAndroid;

/// Coordinates are read from a booking first, then its serialized trip. Each
/// latitude/longitude pair must come from the same source and be valid.
class JourneyEndpoints {
  const JourneyEndpoints({this.pickup, this.destination});
  final Geographic? pickup;
  final Geographic? destination;
  bool get hasRoute => pickup != null && destination != null;
}

JourneyEndpoints journeyEndpointsFromRide(RideData ride) {
  final trip = ride['trip'] is Map ? ride['trip'] as Map : const {};
  double? number(dynamic value) {
    final parsed = value is num ? value.toDouble() : double.tryParse('$value');
    return parsed != null && parsed.isFinite ? parsed : null;
  }

  Geographic? point(List<(Map, String, String)> candidates) {
    for (final (source, latKey, lonKey) in candidates) {
      final lat = number(source[latKey]);
      final lon = number(source[lonKey]);
      if (lat != null &&
          lon != null &&
          lat >= -90 &&
          lat <= 90 &&
          lon >= -180 &&
          lon <= 180) {
        return Geographic(lat: lat, lon: lon);
      }
    }
    return null;
  }

  return JourneyEndpoints(
    pickup: point([
      (ride, 'pickup_latitude', 'pickup_longitude'),
      (ride, 'pickupLatitude', 'pickupLongitude'),
      (trip, 'originLatitude', 'originLongitude'),
      (trip, 'origin_latitude', 'origin_longitude'),
      (trip, 'pickup_latitude', 'pickup_longitude'),
    ]),
    destination: point([
      (ride, 'destination_latitude', 'destination_longitude'),
      (ride, 'destinationLatitude', 'destinationLongitude'),
      (trip, 'destinationLatitude', 'destinationLongitude'),
      (trip, 'destination_latitude', 'destination_longitude'),
    ]),
  );
}

List<Geographic> roadGeometryPoints(RoadRoute route) => route.points
    .map((point) => Geographic(lon: point.longitude, lat: point.latitude))
    .toList(growable: false);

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
                    color: const Expression<Color>.literal(AppColors.primary),
                    width: const Expression<num>.literal(5))
            ],
                children: [
              WidgetLayer(markers: [
                if (a != null)
                  _marker(a!, Icons.trip_origin, 'Pickup', AppColors.primary),
                if (b != null)
                  _marker(b!, Icons.place, 'Destination', AppColors.onSurface)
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

class JourneyMap extends ConsumerStatefulWidget {
  const JourneyMap(
      {super.key,
      required this.ride,
      required this.moving,
      this.embedded = false,
      this.accentColor = const Color(0xff0061a7),
      this.fullRoute = false});
  final bool embedded;
  final RideData ride;
  final bool moving;
  final Color accentColor;
  final bool fullRoute;
  @override
  ConsumerState<JourneyMap> createState() => _JourneyMapState();
}

class _JourneyMapState extends ConsumerState<JourneyMap> {
  RoadRoute? roadRoute;
  String? routeError;
  String? mapError;
  bool routing = false;
  bool mapLoading = true;
  MapController? controller;
  int mapKey = 0;
  int routeRequest = 0;

  @override
  void initState() {
    super.initState();
    _loadRoadRoute();
  }

  @override
  void didUpdateWidget(covariant JourneyMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.fullRoute != widget.fullRoute ||
        _coordinateKey(oldWidget.ride) != _coordinateKey(widget.ride)) {
      _loadRoadRoute();
    }
  }

  String _coordinateKey(RideData ride) {
    final endpoints = journeyEndpointsFromRide(ride);
    return '${endpoints.pickup?.lat},${endpoints.pickup?.lon};'
        '${endpoints.destination?.lat},${endpoints.destination?.lon}';
  }

  Future<void> _loadRoadRoute() async {
    final request = ++routeRequest;
    if (!widget.fullRoute) return;
    final endpoints = journeyEndpointsFromRide(widget.ride);
    if (!endpoints.hasRoute) {
      setState(() {
        roadRoute = null;
        routeError = null;
        routing = false;
      });
      return;
    }
    setState(() {
      routing = true;
      routeError = null;
      roadRoute = null;
    });
    try {
      final response = await ref.read(journeyApiProvider).directions(
            startLat: endpoints.pickup!.lat.toDouble(),
            startLng: endpoints.pickup!.lon.toDouble(),
            endLat: endpoints.destination!.lat.toDouble(),
            endLng: endpoints.destination!.lon.toDouble(),
          );
      final route = RoadRoute.fromJson(response);
      if (!mounted || request != routeRequest) return;
      setState(() => roadRoute = route);
      _fitCamera();
    } catch (_) {
      if (mounted && request == routeRequest) {
        setState(() => routeError =
            'Itinéraire routier indisponible. Vérifiez votre connexion et réessayez.');
      }
    } finally {
      if (mounted && request == routeRequest) {
        setState(() => routing = false);
      }
    }
  }

  @override
  void dispose() {
    routeRequest++;
    super.dispose();
  }

  void _fitCamera() {
    final points = _cameraPoints();
    if (points.length > 1) {
      controller?.animateCamera(CameraUpdate.points(points,
          padding: widget.embedded
              ? const EdgeInsets.fromLTRB(40, 95, 40, 110)
              : const EdgeInsets.all(52)));
    }
  }

  List<Geographic> _cameraPoints() {
    final endpoints = journeyEndpointsFromRide(widget.ride);
    return [
      if (endpoints.pickup != null) endpoints.pickup!,
      if (endpoints.destination != null) endpoints.destination!,
      if (roadRoute != null) ...roadGeometryPoints(roadRoute!),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final ride = widget.ride;
    final moving = widget.moving;
    final embedded = widget.embedded;
    final accentColor = widget.accentColor;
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
    final endpoints = journeyEndpointsFromRide(ride);
    final key = moving ? 'destination' : 'pickup';
    final target = moving ? endpoints.destination : endpoints.pickup;
    final points = [
      if (endpoints.pickup != null) endpoints.pickup!,
      if (endpoints.destination != null) endpoints.destination!,
      if (driver != null) driver
    ];
    if (points.isEmpty) {
      return const Center(
          child: Text(
              'Les coordonnées du trajet ne sont pas disponibles. Contactez le conducteur.'));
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
                    key: ValueKey(mapKey),
                    options: MapOptions(
                        style: MapStyle.url(_style),
                        initCamera: cameraPoints.length > 1
                            ? CameraUpdate.points(cameraPoints,
                                padding: embedded
                                    ? const EdgeInsets.fromLTRB(40, 95, 40, 110)
                                    : const EdgeInsets.all(52))
                            : CameraUpdate.position(
                                center: points.first, zoom: 15)),
                    onMapCreated: (map) {
                      controller = map;
                      _fitCamera();
                    },
                    onError: (event) {
                      debugPrint('Confirmed ride MapLibre error: $event');
                      if (mounted) {
                        setState(() => mapError =
                            'La carte ne peut pas charger les tuiles. Vérifiez votre connexion puis réessayez.');
                      }
                    },
                    onLoadingStarted: (_) {
                      if (mounted) setState(() => mapLoading = true);
                    },
                    onLoadingFinished: (_) {
                      if (mounted) setState(() => mapLoading = false);
                    },
                    layers: [
                      if (widget.fullRoute && roadRoute != null)
                        PolylineLayer(
                            id: 'confirmed-road-route',
                            polylines: [
                              Feature<LineString>(
                                  id: 'confirmed-route',
                                  geometry: LineString.from(
                                      roadGeometryPoints(roadRoute!)))
                            ],
                            color: Expression<Color>.literal(accentColor),
                            width: const Expression<num>.literal(6)),
                      if (!widget.fullRoute && route != null)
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
                            color: Expression<Color>.literal(accentColor),
                            width: const Expression<num>.literal(5))
                    ],
                    children: [
                      if (mapLoading && mapError == null)
                        const Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: LinearProgressIndicator(
                            minHeight: 3,
                            color: Color(0xffa78bfa),
                            backgroundColor: Color(0x33211437),
                          ),
                        ),
                      if (mapError != null)
                        Positioned(
                          top: 12,
                          left: 12,
                          right: 12,
                          child: Material(
                            color: const Color(0xff211437),
                            borderRadius: BorderRadius.circular(14),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              child: Row(children: [
                                const Icon(Icons.wifi_off,
                                    color: Color(0xffa78bfa)),
                                const SizedBox(width: 8),
                                const Expanded(
                                    child: Text(
                                        'Carte indisponible. Vérifiez la connexion réseau.')),
                                TextButton(
                                  onPressed: () => setState(() {
                                    mapError = null;
                                    mapLoading = true;
                                    mapKey++;
                                    controller = null;
                                  }),
                                  child: const Text('Réessayer'),
                                ),
                              ]),
                            ),
                          ),
                        ),
                      WidgetLayer(markers: [
                        if (endpoints.pickup != null)
                          _marker(endpoints.pickup!, Icons.trip_origin,
                              'Prise en charge', accentColor),
                        if (endpoints.destination != null)
                          _marker(endpoints.destination!, Icons.flag,
                              'Destination', const Color(0xffe9a8ff)),
                        if (driver != null)
                          _marker(driver, Icons.directions_car, 'Driver',
                              accentColor)
                      ])
                    ]))),
      if (widget.fullRoute && !rideMapsAvailable)
        const Text('La carte est disponible sur Android et iOS.'),
      if (widget.fullRoute && routing) const LinearProgressIndicator(),
      if (widget.fullRoute && !endpoints.hasRoute)
        const Padding(
          padding: EdgeInsets.only(top: 6),
          child: Text(
              'Les deux points du trajet ne sont pas disponibles. L’itinéraire routier ne peut pas être calculé.'),
        ),
      if (widget.fullRoute && routeError != null)
        Row(children: [
          Expanded(child: Text(routeError!)),
          TextButton(onPressed: _loadRoadRoute, child: const Text('Réessayer')),
        ]),
      if (widget.fullRoute && roadRoute != null)
        Text(
            '${roadRoute!.distanceKm.toStringAsFixed(1)} km · ${roadRoute!.durationMinutes} min'),
      if (rideMapsAvailable && widget.fullRoute)
        Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
                onPressed: () => setState(() {
                      mapLoading = true;
                      mapKey++;
                      controller = null;
                    }),
                icon: const Icon(Icons.refresh),
                label: const Text('Recharger la carte'))),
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
