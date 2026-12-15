import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart'
    hide LocationServiceDisabledException;
import 'package:maplibre/maplibre.dart';
import 'package:maplibre_geolocator/maplibre_geolocator.dart';

import '../../data/datasources/maps_remote_datasource.dart';
import '../../domain/entities/map_location.dart';
import '../../domain/entities/live_driver_position.dart';
import '../../domain/entities/passenger_map_selection.dart';
import '../../domain/entities/passenger_map_trip.dart';
import '../../domain/entities/road_route.dart';
import '../../../reservations/data/journey_api.dart';
import '../providers/maps_provider.dart';

/// Reusable map UI for selecting a pickup and destination and inspecting
/// map-provided trip display data.
///
/// The host owns [selection] and supplies trips through [trips]. The widget
/// reports location changes and selected trip display data through callbacks;
/// it does not search, reserve, or publish trips.
class PassengerTripDiscoveryMap extends ConsumerStatefulWidget {
  const PassengerTripDiscoveryMap({
    required this.trips,
    required this.selection,
    required this.onSelectionChanged,
    this.onTripSelected,
    this.demoPreview = false,
    this.tripsLoading = false,
    this.tripsError,
    this.onRetryTrips,
    this.liveDriverPosition,
    this.liveTripId,
    super.key,
  });

  final List<PassengerMapTrip> trips;
  final PassengerMapSelection selection;
  final ValueChanged<PassengerMapSelection> onSelectionChanged;
  final ValueChanged<PassengerMapTrip>? onTripSelected;
  final bool demoPreview;
  final bool tripsLoading;
  final Object? tripsError;
  final VoidCallback? onRetryTrips;
  final LiveDriverPosition? liveDriverPosition;
  final String? liveTripId;

  @override
  ConsumerState<PassengerTripDiscoveryMap> createState() =>
      _PassengerTripDiscoveryMapState();
}

enum _SelectionTarget { pickup, destination }

class _PassengerTripDiscoveryMapState
    extends ConsumerState<PassengerTripDiscoveryMap> {
  static const _styleUrl =
      'https://basemaps.cartocdn.com/gl/dark-matter-gl-style/style.json';
  static const _fallbackCenter = Geographic(lon: -7.9811, lat: 31.6295);
  static const _tripColors = [
    Color(0xFF5546D9),
    Color(0xFF008577),
    Color(0xFFD06A13),
  ];

  late final TextEditingController _pickupController;
  late final TextEditingController _destinationController;

  MapController? _mapController;
  _SelectionTarget _activeTarget = _SelectionTarget.pickup;
  UserLocationTracking _tracking = UserLocationTracking.position;
  String? _selectedTripId;
  bool _hasInteractedWithMap = false;
  bool _hasAutoFilledPickup = false;

  final Map<String, RoadRoute> _routeCache = {};
  RoadRoute? _selectionRoute;
  bool _selectionRouting = false;
  String? _selectionRouteError;
  int _selectionRouteRequestId = 0;

  RoadRoute? _selectedTripRoute;
  bool _tripRouting = false;
  String? _tripRouteError;
  int _tripRouteRequestId = 0;

  PassengerMapTrip? get _selectedTrip {
    for (final trip in widget.trips) {
      if (trip.id == _selectedTripId) return trip;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _pickupController = TextEditingController(
      text: widget.selection.pickupLabel,
    );
    _destinationController = TextEditingController(
      text: widget.selection.destinationLabel,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final existingLocation = ref.read(currentLocationProvider).valueOrNull;
      if (existingLocation != null &&
          !_hasAutoFilledPickup &&
          widget.selection.pickupLocation == null &&
          widget.selection.pickupLabel.trim().isEmpty) {
        _useCurrentLocationAsPickup(existingLocation);
      }
      if (widget.selection.hasCompleteRoute) {
        _loadSelectionRoute();
      }
    });
  }

  @override
  void didUpdateWidget(covariant PassengerTripDiscoveryMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selection.pickupLabel != widget.selection.pickupLabel &&
        _pickupController.text != widget.selection.pickupLabel) {
      _pickupController.text = widget.selection.pickupLabel;
    }
    if (oldWidget.selection.destinationLabel !=
            widget.selection.destinationLabel &&
        _destinationController.text != widget.selection.destinationLabel) {
      _destinationController.text = widget.selection.destinationLabel;
    }
    if (oldWidget.selection.pickupLocation != widget.selection.pickupLocation ||
        oldWidget.selection.destinationLocation !=
            widget.selection.destinationLocation) {
      if (widget.selection.hasCompleteRoute) {
        _loadSelectionRoute();
      } else {
        _selectionRouteRequestId++;
        setState(() {
          _selectionRoute = null;
          _selectionRouting = false;
          _selectionRouteError = null;
        });
      }
    }
    if (oldWidget.trips != widget.trips) {
      if (!widget.trips.any((trip) => trip.id == _selectedTripId)) {
        _selectedTripId = null;
        _selectedTripRoute = null;
        _tripRouting = false;
        _tripRouteError = null;
        _tripRouteRequestId++;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_hasInteractedWithMap) _fitAllTrips();
      });
    }
  }

  @override
  void dispose() {
    _pickupController.dispose();
    _destinationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final gps = ref.watch(currentLocationProvider);
    final livePosition = widget.liveDriverPosition ??
        (widget.liveTripId == null
            ? null
            : ref
                .watch(liveTripPositionProvider(widget.liveTripId!))
                .valueOrNull);
    ref.listen<AsyncValue<MapLocation>>(currentLocationProvider,
        (previous, next) {
      final location = next.valueOrNull;
      if (location != null) {
        if (!_hasAutoFilledPickup &&
            widget.selection.pickupLocation == null &&
            widget.selection.pickupLabel.trim().isEmpty) {
          _useCurrentLocationAsPickup(location);
        } else if (_mapController != null && !_hasInteractedWithMap) {
          _centerOnLocation(location);
        }
      }
    });

    return Column(
      children: [
        _buildSelectionPanel(),
        Expanded(child: _buildMap(gps, livePosition)),
      ],
    );
  }

  Widget _buildSelectionPanel() {
    final selection = widget.selection;
    final activeLabel =
        _activeTarget == _SelectionTarget.pickup ? 'pickup' : 'destination';

    return Material(
      color: Theme.of(context).colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Choose your stops',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (widget.demoPreview) const _DemoDataBadge(),
              ],
            ),
            const SizedBox(height: 8),
            _LocationInput(
              label: 'Pickup',
              hint: 'Enter a place or tap the map',
              icon: Icons.trip_origin,
              controller: _pickupController,
              active: _activeTarget == _SelectionTarget.pickup,
              hasCoordinate: selection.pickupLocation != null,
              coordinate: selection.pickupLocation,
              onTap: () => setState(
                () => _activeTarget = _SelectionTarget.pickup,
              ),
              onChanged: _onPickupChanged,
              onClear: _clearPickup,
            ),
            Align(
              alignment: Alignment.centerRight,
              heightFactor: 1,
              child: TextButton.icon(
                onPressed: _swapStops,
                icon: const Icon(Icons.swap_vert, size: 18),
                label: const Text('Swap stops'),
              ),
            ),
            _LocationInput(
              label: 'Destination',
              hint: 'Enter a place or tap the map',
              icon: Icons.flag_outlined,
              controller: _destinationController,
              active: _activeTarget == _SelectionTarget.destination,
              hasCoordinate: selection.destinationLocation != null,
              coordinate: selection.destinationLocation,
              onTap: () => setState(
                () => _activeTarget = _SelectionTarget.destination,
              ),
              onChanged: _onDestinationChanged,
              onClear: _clearDestination,
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Tap the map to set the $activeLabel',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                TextButton.icon(
                  onPressed: () {
                    final loc = ref.read(currentLocationProvider).valueOrNull;
                    if (loc != null) {
                      _useCurrentLocationAsPickup(loc);
                    } else {
                      ref.invalidate(currentLocationProvider);
                    }
                  },
                  icon: const Icon(Icons.my_location, size: 16),
                  label: const Text('Use My Current Location'),
                ),
                TextButton.icon(
                  onPressed: _fitRelevantLocations,
                  icon: const Icon(Icons.fit_screen, size: 18),
                  label: const Text('Fit map'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMap(
      AsyncValue<MapLocation> gps, LiveDriverPosition? livePosition) {
    final currentLocation = gps.valueOrNull;
    final selectedTrip = _selectedTrip;

    return Stack(
      fit: StackFit.expand,
      children: [
        MapLibreMap(
          options: MapOptions(
            style: MapStyle.url(_styleUrl),
            initCamera: CameraUpdate.position(
              center: _initialCenter(),
              zoom: 12,
            ),
          ),
          onMapCreated: _onMapCreated,
          onClick: _onMapClick,
          onCameraMoveStart: (event) {
            if (event.reason == CameraChangeReason.gesture) {
              _hasInteractedWithMap = true;
            }
          },
          layers: _buildRouteLayers(),
          children: [
            if (currentLocation != null)
              UserLocationLayer(
                locations: geolocatorUserLocations(),
                tracking: _tracking,
                trackingZoom: 14,
                onTrackingChanged: (tracking) {
                  setState(() => _tracking = tracking);
                },
              ),
            if (_selectionMarkers().isNotEmpty)
              WidgetLayer(
                markers: _selectionMarkers(),
                allowInteraction: false,
              ),
            if (shouldShowLiveDriverPosition(livePosition))
              WidgetLayer(
                markers: [
                  Marker(
                    point: _point(livePosition!.location),
                    size: const Size(48, 48),
                    child: const _StopMapMarker(
                      color: Color(0xFF1769AA),
                      icon: Icons.directions_car,
                      semanticLabel: 'Live driver location',
                    ),
                  ),
                ],
                allowInteraction: false,
              ),
            if (widget.trips.isNotEmpty)
              WidgetLayer(
                markers: _tripMarkers(),
                allowInteraction: true,
              ),
            MapControlButtons(
              tracking: _tracking,
              onTrackingPressed: () {
                setState(
                  () => _tracking = UserLocationTracking.position,
                );
                final location = ref.read(currentLocationProvider).valueOrNull;
                if (location != null) _centerOnLocation(location);
              },
            ),
          ],
        ),
        Positioned(
          top: 10,
          left: 10,
          right: 10,
          child: _buildGpsStatus(gps),
        ),
        if (widget.tripsLoading)
          const Positioned.fill(
            child: ColoredBox(
              color: Color(0x33000000),
              child: Center(child: CircularProgressIndicator()),
            ),
          )
        else if (widget.tripsError != null)
          Positioned(
            left: 20,
            right: 20,
            top: 56,
            child: Card(
              child: ListTile(
                leading: const Icon(Icons.error_outline),
                title: const Text('Could not load trips'),
                subtitle: const Text('Try refreshing trip results.'),
                trailing: widget.onRetryTrips == null
                    ? null
                    : IconButton(
                        onPressed: widget.onRetryTrips,
                        icon: const Icon(Icons.refresh),
                      ),
              ),
            ),
          )
        else if (widget.trips.isEmpty)
          const Positioned(
            left: 20,
            right: 20,
            bottom: 20,
            child: Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text(
                  'No trips with pickup and destination coordinates are available.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        if (_shouldShowRouteStatus)
          Positioned(
            left: 12,
            right: 12,
            top: 56,
            child: SafeArea(
              top: false,
              child: _buildRouteStatusCard(),
            ),
          ),
        if (selectedTrip != null)
          Positioned(
            left: 8,
            right: 8,
            bottom: 8,
            child: SafeArea(
              top: false,
              child: _DemoTripInfoCard(
                trip: selectedTrip,
                demoPreview: widget.demoPreview,
                onClose: () {
                  _tripRouteRequestId++;
                  setState(() {
                    _selectedTripId = null;
                    _selectedTripRoute = null;
                    _tripRouting = false;
                    _tripRouteError = null;
                  });
                },
                onUseStops: () => _useTripStops(selectedTrip),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildGpsStatus(AsyncValue<MapLocation> gps) {
    if (gps.isLoading) {
      return const _LocationStatus(
        icon: Icons.my_location,
        message: 'Finding your current location…',
        isLoading: true,
      );
    }

    if (!gps.hasError) return const SizedBox.shrink();

    final error = gps.error!;
    final canOpenSettings =
        error is LocationPermissionPermanentlyDeniedException ||
            error is LocationServiceDisabledException;

    return _LocationStatus(
      icon: Icons.location_disabled_outlined,
      message: _locationErrorMessage(error),
      onRetry: () => ref.invalidate(currentLocationProvider),
      onOpenSettings: canOpenSettings ? () => _openSettings(error) : null,
    );
  }

  bool get _shouldShowRouteStatus =>
      _selectionRouting ||
      _tripRouting ||
      _selectionRouteError != null ||
      _tripRouteError != null ||
      _selectionRoute != null ||
      _selectedTripRoute != null;

  Widget _buildRouteStatusCard() {
    final isLoading = _selectionRouting || _tripRouting;
    final error = _selectionRouteError ?? _tripRouteError;
    final route = _selectionRoute ?? _selectedTripRoute;

    if (isLoading) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(),
              SizedBox(height: 8),
              Text('Calculating road route…', textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }

    if (error != null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Icon(
                Icons.error_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(error)),
              TextButton(
                onPressed: _retryActiveRoute,
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (route != null) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Text(
            '${route.distanceKm.toStringAsFixed(1)} km · '
            '${route.durationMinutes} min road route',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }

    return const SizedBox.shrink();
  }

  String _routeKey(MapLocation from, MapLocation to) =>
      '${from.latitude},${from.longitude}->${to.latitude},${to.longitude}';

  Future<RoadRoute> _fetchRoadRoute(MapLocation from, MapLocation to) async {
    final key = _routeKey(from, to);
    final cached = _routeCache[key];
    if (cached != null) return cached;

    final response = await ref
        .read(journeyApiProvider)
        .directions(
          startLat: from.latitude,
          startLng: from.longitude,
          endLat: to.latitude,
          endLng: to.longitude,
        )
        .timeout(const Duration(seconds: 20));
    final parsed = RoadRoute.fromJson(response);
    _routeCache[key] = parsed;
    if (_routeCache.length > 50) {
      _routeCache.remove(_routeCache.keys.first);
    }
    return parsed;
  }

  Future<void> _loadSelectionRoute() async {
    final pickup = widget.selection.pickupLocation;
    final destination = widget.selection.destinationLocation;
    if (pickup == null || destination == null) return;

    final requestId = ++_selectionRouteRequestId;
    setState(() {
      _selectionRouting = true;
      _selectionRouteError = null;
      _selectionRoute = null;
    });

    try {
      final loaded = await _fetchRoadRoute(pickup, destination);
      if (!mounted || requestId != _selectionRouteRequestId) return;
      setState(() => _selectionRoute = loaded);
      await _fitLocations(loaded.points);
    } catch (_) {
      if (!mounted || requestId != _selectionRouteRequestId) return;
      setState(() {
        _selectionRoute = null;
        _selectionRouteError =
            'Could not calculate a road route. Check your connection and retry.';
      });
    } finally {
      if (mounted && requestId == _selectionRouteRequestId) {
        setState(() => _selectionRouting = false);
      }
    }
  }

  Future<void> _loadSelectedTripRoute(PassengerMapTrip trip) async {
    final requestId = ++_tripRouteRequestId;
    setState(() {
      _tripRouting = true;
      _tripRouteError = null;
      _selectedTripRoute = null;
    });

    try {
      final loaded = await _fetchRoadRoute(
        trip.pickupLocation,
        trip.destinationLocation,
      );
      if (!mounted ||
          requestId != _tripRouteRequestId ||
          _selectedTripId != trip.id) {
        return;
      }
      setState(() => _selectedTripRoute = loaded);
      await _fitLocations(loaded.points);
    } catch (_) {
      if (!mounted ||
          requestId != _tripRouteRequestId ||
          _selectedTripId != trip.id) {
        return;
      }
      setState(() {
        _selectedTripRoute = null;
        _tripRouteError =
            'Could not calculate trip road route. Check your connection and retry.';
      });
    } finally {
      if (mounted && requestId == _tripRouteRequestId) {
        setState(() => _tripRouting = false);
      }
    }
  }

  void _retryActiveRoute() {
    if (widget.selection.hasCompleteRoute && _selectionRouteError != null) {
      _loadSelectionRoute();
      return;
    }
    final trip = _selectedTrip;
    if (trip != null && _tripRouteError != null) {
      _loadSelectedTripRoute(trip);
    }
  }

  List<Layer> _buildRouteLayers() {
    final layers = <Layer>[];
    final selectedTrip = _selectedTrip;
    final tripRoute = _selectedTripRoute;

    if (selectedTrip != null && tripRoute != null) {
      layers.add(
        PolylineLayer(
          id: 'passenger-trip-route-${selectedTrip.id}',
          polylines: [
            Feature<LineString>(
              id: selectedTrip.id,
              geometry: LineString.from(
                tripRoute.points.map(_point).toList(growable: false),
              ),
            ),
          ],
          color: const Expression<Color>.literal(Color(0xFF2B246F)),
          opacity: const Expression<num>.literal(0.95),
          width: const Expression<num>.literal(5),
        ),
      );
    }

    if (widget.selection.hasCompleteRoute && _selectionRoute != null) {
      layers.add(
        PolylineLayer(
          id: 'passenger-selected-route',
          polylines: [
            Feature<LineString>(
              id: 'passenger-selected-route',
              geometry: LineString.from(
                _selectionRoute!.points.map(_point).toList(growable: false),
              ),
            ),
          ],
          color: const Expression<Color>.literal(Color(0xFF176B59)),
          opacity: const Expression<num>.literal(0.9),
          width: const Expression<num>.literal(4),
        ),
      );
    }

    return layers;
  }

  void _useCurrentLocationAsPickup(MapLocation location) {
    _hasInteractedWithMap = false;
    _hasAutoFilledPickup = true;
    _pickupController.text = 'Your Current Location';
    setState(() => _activeTarget = _SelectionTarget.pickup);
    widget.onSelectionChanged(
      widget.selection.withPickup(
        label: 'Your Current Location',
        location: location,
      ),
    );
    if (_mapController != null) {
      _centerOnLocation(location);
    }
  }

  List<Marker> _selectionMarkers() {
    final markers = <Marker>[];
    final currentLocation = ref.read(currentLocationProvider).valueOrNull;
    final pickup = widget.selection.pickupLocation;
    final destination = widget.selection.destinationLocation;

    if (currentLocation != null) {
      markers.add(
        Marker(
          point: _point(currentLocation),
          size: const Size(44, 44),
          child: const _StopMapMarker(
            color: Color(0xFF1D4ED8),
            icon: Icons.my_location,
            semanticLabel: 'Your Location',
          ),
        ),
      );
    }

    if (pickup != null &&
        (currentLocation == null ||
            pickup.latitude != currentLocation.latitude ||
            pickup.longitude != currentLocation.longitude)) {
      markers.add(
        Marker(
          point: _point(pickup),
          size: const Size(44, 44),
          child: const _StopMapMarker(
            color: Color(0xFF176B59),
            icon: Icons.trip_origin,
            semanticLabel: 'Selected pickup',
          ),
        ),
      );
    }
    if (destination != null) {
      markers.add(
        Marker(
          point: _point(destination),
          size: const Size(44, 44),
          child: const _StopMapMarker(
            color: Color(0xFFC3474D),
            icon: Icons.flag,
            semanticLabel: 'Selected destination',
          ),
        ),
      );
    }

    return markers;
  }

  List<Marker> _tripMarkers() {
    final markers = <Marker>[];

    for (final (index, trip) in widget.trips.indexed) {
      final color = _tripColor(index);
      final isSelected = trip.id == _selectedTripId;
      markers.add(
        Marker(
          point: _point(trip.pickupLocation),
          size: const Size(82, 38),
          child: _DemoTripFareMarker(
            trip: trip,
            color: color,
            selected: isSelected,
            demoPreview: widget.demoPreview,
            onTap: () => _selectTrip(trip),
          ),
        ),
      );
      markers.add(
        Marker(
          point: _point(trip.destinationLocation),
          size: const Size(22, 22),
          child: _TripDestinationMarker(
            color: color,
            onTap: () => _selectTrip(trip),
            label: trip.destinationLabel,
            demoPreview: widget.demoPreview,
          ),
        ),
      );
    }

    return markers;
  }

  Geographic _initialCenter() {
    final location = ref.read(currentLocationProvider).valueOrNull;
    if (location != null) return _point(location);
    if (widget.trips.isNotEmpty) {
      return _point(widget.trips.first.pickupLocation);
    }
    return _fallbackCenter;
  }

  void _onMapCreated(MapController controller) {
    _mapController = controller;
    final location = ref.read(currentLocationProvider).valueOrNull;
    if (location != null) {
      _centerOnLocation(location);
    } else {
      _fitAllTrips();
    }
  }

  void _onMapClick(MapEventClick event) {
    _hasInteractedWithMap = true;
    final location = MapLocation(
      latitude: event.point.lat,
      longitude: event.point.lon,
    );
    if (!location.isValid) return;
    final label = 'Map point ${location.latitude.toStringAsFixed(5)}, '
        '${location.longitude.toStringAsFixed(5)}';

    switch (_activeTarget) {
      case _SelectionTarget.pickup:
        widget.onSelectionChanged(
          widget.selection.withPickup(label: label, location: location),
        );
        break;
      case _SelectionTarget.destination:
        widget.onSelectionChanged(
          widget.selection.withDestination(label: label, location: location),
        );
        break;
    }
  }

  void _onPickupChanged(String value) {
    setState(() => _activeTarget = _SelectionTarget.pickup);
    widget.onSelectionChanged(
      widget.selection.withPickup(label: value, location: null),
    );
  }

  void _onDestinationChanged(String value) {
    setState(() => _activeTarget = _SelectionTarget.destination);
    widget.onSelectionChanged(
      widget.selection.withDestination(label: value, location: null),
    );
  }

  void _clearPickup() {
    setState(() => _activeTarget = _SelectionTarget.pickup);
    _pickupController.clear();
    widget.onSelectionChanged(widget.selection.clearPickup());
  }

  void _clearDestination() {
    setState(() => _activeTarget = _SelectionTarget.destination);
    _destinationController.clear();
    widget.onSelectionChanged(widget.selection.clearDestination());
  }

  void _swapStops() {
    widget.onSelectionChanged(widget.selection.swapped());
  }

  void _selectTrip(PassengerMapTrip trip) {
    setState(() => _selectedTripId = trip.id);
    widget.onTripSelected?.call(trip);
    _fitLocations([
      trip.pickupLocation,
      trip.destinationLocation,
    ]);
    _loadSelectedTripRoute(trip);
  }

  void _useTripStops(PassengerMapTrip trip) {
    widget.onSelectionChanged(
      PassengerMapSelection(
        pickupLabel: trip.pickupLabel,
        pickupLocation: trip.pickupLocation,
        destinationLabel: trip.destinationLabel,
        destinationLocation: trip.destinationLocation,
      ),
    );
  }

  Future<void> _fitAllTrips() async {
    final locations = <MapLocation>[
      for (final trip in widget.trips) ...[
        trip.pickupLocation,
        trip.destinationLocation,
      ],
    ];
    if (locations.isNotEmpty) {
      await _fitLocations(locations);
    }
  }

  Future<void> _fitRelevantLocations() async {
    final selection = widget.selection;
    final trip = _selectedTrip;
    final relevantLocations = <MapLocation>[
      if (selection.pickupLocation != null) selection.pickupLocation!,
      if (selection.destinationLocation != null) selection.destinationLocation!,
      if (trip != null) trip.pickupLocation,
      if (trip != null) trip.destinationLocation,
    ];

    if (relevantLocations.isNotEmpty) {
      await _fitLocations(relevantLocations);
      return;
    }

    if (widget.trips.isNotEmpty) {
      await _fitAllTrips();
      return;
    }

    final currentLocation = ref.read(currentLocationProvider).valueOrNull;
    if (currentLocation != null) await _centerOnLocation(currentLocation);
  }

  Future<void> _fitLocations(List<MapLocation> locations) async {
    final controller = _mapController;
    if (controller == null || locations.isEmpty) return;

    final uniqueLocations = <MapLocation>[];
    for (final location in locations) {
      final alreadyIncluded = uniqueLocations.any(
        (existing) =>
            existing.latitude == location.latitude &&
            existing.longitude == location.longitude,
      );
      if (!alreadyIncluded) uniqueLocations.add(location);
    }

    if (uniqueLocations.length == 1) {
      await controller.animateCamera(
        CameraUpdate.position(
          center: _point(uniqueLocations.first),
          zoom: 14,
        ),
      );
      return;
    }

    await controller.animateCamera(
      CameraUpdate.points(
        uniqueLocations.map(_point).toList(growable: false),
        padding: EdgeInsets.fromLTRB(
          48,
          48,
          48,
          _selectedTrip == null ? 64 : 220,
        ),
        maxZoom: 14,
      ),
    );
  }

  Future<void> _centerOnLocation(MapLocation location) async {
    final controller = _mapController;
    if (controller == null) return;
    await controller.animateCamera(
      CameraUpdate.position(center: _point(location), zoom: 14),
    );
  }

  Future<void> _openSettings(Object error) async {
    if (error is LocationPermissionPermanentlyDeniedException) {
      await Geolocator.openAppSettings();
    } else if (error is LocationServiceDisabledException) {
      await Geolocator.openLocationSettings();
    }
    if (mounted) ref.invalidate(currentLocationProvider);
  }

  String _locationErrorMessage(Object error) {
    if (error is LocationPermissionPermanentlyDeniedException) {
      return 'Location permission is permanently denied. Enable it in app settings to show your position.';
    }

    if (error is LocationPermissionDeniedException ||
        error is PermissionDeniedException) {
      return 'Location permission was denied. Allow location access to show your position.';
    }

    if (error is LocationServiceDisabledException) {
      return 'Location services are off. Enable GPS to show your position.';
    }

    if (error is LocationAcquisitionTimeoutException) {
      return 'GPS is taking too long. Check your signal and try again.';
    }

    return 'Could not get your current location. The trip map is still available.';
  }

  Color _tripColor(int index) => _tripColors[index % _tripColors.length];

  Geographic _point(MapLocation location) => Geographic(
        lon: location.longitude,
        lat: location.latitude,
      );
}

class _LocationInput extends StatelessWidget {
  const _LocationInput({
    required this.label,
    required this.hint,
    required this.icon,
    required this.controller,
    required this.active,
    required this.hasCoordinate,
    required this.coordinate,
    required this.onTap,
    required this.onChanged,
    required this.onClear,
  });

  final String label;
  final String hint;
  final IconData icon;
  final TextEditingController controller;
  final bool active;
  final bool hasCoordinate;
  final MapLocation? coordinate;
  final VoidCallback onTap;
  final ValueChanged<String> onChanged;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final accent = active ? colorScheme.primary : colorScheme.outlineVariant;

    return Container(
      decoration: BoxDecoration(
        border: Border.all(
          color: accent,
          width: active ? 1.6 : 1,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const SizedBox(width: 12),
          Icon(icon, color: active ? colorScheme.primary : colorScheme.outline),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: controller,
              onTap: onTap,
              onChanged: onChanged,
              textInputAction: TextInputAction.done,
              decoration: InputDecoration(
                labelText: label,
                hintText: hint,
                helperText: coordinate == null
                    ? null
                    : '${coordinate!.latitude.toStringAsFixed(5)}, '
                        '${coordinate!.longitude.toStringAsFixed(5)}',
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 9),
              ),
            ),
          ),
          if (controller.text.isNotEmpty || hasCoordinate)
            IconButton(
              tooltip: 'Clear $label',
              onPressed: onClear,
              icon: const Icon(Icons.close),
            )
          else
            const SizedBox(width: 8),
        ],
      ),
    );
  }
}

class _DemoDataBadge extends StatelessWidget {
  const _DemoDataBadge();

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.tertiaryContainer,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Text(
            'DEMO PREVIEW',
            style: Theme.of(context).textTheme.labelSmall,
          ),
        ),
      );
}

class _LocationStatus extends StatelessWidget {
  const _LocationStatus({
    required this.icon,
    required this.message,
    this.isLoading = false,
    this.onRetry,
    this.onOpenSettings,
  });

  final IconData icon;
  final String message;
  final bool isLoading;
  final VoidCallback? onRetry;
  final VoidCallback? onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.topLeft,
      child: Card(
        color: colorScheme.surface,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isLoading)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Icon(icon, color: colorScheme.error, size: 20),
              const SizedBox(width: 8),
              Flexible(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 290),
                  child: Text(
                    message,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
              if (onRetry != null)
                IconButton(
                  tooltip: 'Try GPS again',
                  visualDensity: VisualDensity.compact,
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                ),
              if (onOpenSettings != null)
                IconButton(
                  tooltip: 'Open location settings',
                  visualDensity: VisualDensity.compact,
                  onPressed: onOpenSettings,
                  icon: const Icon(Icons.settings_outlined),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StopMapMarker extends StatelessWidget {
  const _StopMapMarker({
    required this.color,
    required this.icon,
    required this.semanticLabel,
  });

  final Color color;
  final IconData icon;
  final String semanticLabel;

  @override
  Widget build(BuildContext context) => Semantics(
        label: semanticLabel,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3),
            boxShadow: const [
              BoxShadow(
                color: Color(0x44000000),
                blurRadius: 6,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Center(
            child: Icon(icon, color: Colors.white, size: 21),
          ),
        ),
      );
}

class _DemoTripFareMarker extends StatelessWidget {
  const _DemoTripFareMarker({
    required this.trip,
    required this.color,
    required this.selected,
    required this.onTap,
    required this.demoPreview,
  });

  final PassengerMapTrip trip;
  final Color color;
  final bool selected;
  final VoidCallback onTap;
  final bool demoPreview;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label:
            '${demoPreview ? 'Demo trip' : 'Trip'}, ${trip.contribution.toStringAsFixed(0)} ${trip.currencyCode}, '
            'from ${trip.pickupLabel}',
        child: Material(
          color: selected ? color : Theme.of(context).colorScheme.surface,
          elevation: 4,
          borderRadius: BorderRadius.circular(18),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(18),
            child: Center(
              child: Text(
                '${trip.contribution.toStringAsFixed(0)} ${trip.currencyCode}',
                maxLines: 1,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: selected ? Colors.white : color,
                      fontWeight: FontWeight.bold,
                    ),
              ),
            ),
          ),
        ),
      );
}

class _TripDestinationMarker extends StatelessWidget {
  const _TripDestinationMarker({
    required this.color,
    required this.onTap,
    required this.label,
    required this.demoPreview,
  });

  final Color color;
  final VoidCallback onTap;
  final String label;
  final bool demoPreview;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: '${demoPreview ? 'Demo trip' : 'Trip'} destination: $label',
        child: GestureDetector(
          onTap: onTap,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 2),
            ),
            child: const SizedBox.expand(),
          ),
        ),
      );
}

class _DemoTripInfoCard extends StatelessWidget {
  const _DemoTripInfoCard({
    required this.trip,
    required this.onClose,
    required this.onUseStops,
    required this.demoPreview,
  });

  final PassengerMapTrip trip;
  final VoidCallback onClose;
  final VoidCallback onUseStops;
  final bool demoPreview;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final departure =
        TimeOfDay.fromDateTime(trip.departureTime).format(context);

    return Card(
      elevation: 8,
      color: colorScheme.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 10, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                    demoPreview ? Icons.science_outlined : Icons.directions_car,
                    size: 18),
                const SizedBox(width: 6),
                Text(
                  demoPreview ? 'DEMO TRIP' : 'TRIP',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                        color: colorScheme.primary,
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Close trip details',
                  visualDensity: VisualDensity.compact,
                  onPressed: onClose,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Text(
              '${trip.pickupLabel}  →  ${trip.destinationLabel}',
              style: Theme.of(context).textTheme.titleSmall,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 14,
              runSpacing: 4,
              children: [
                _TripDetail(
                  icon: Icons.person_outline,
                  text: trip.driverDisplayName,
                ),
                _TripDetail(icon: Icons.schedule, text: departure),
                _TripDetail(
                  icon: Icons.event_seat_outlined,
                  text: '${trip.availableSeats} seats',
                ),
                _TripDetail(
                  icon: Icons.payments_outlined,
                  text:
                      '${trip.contribution.toStringAsFixed(0)} ${trip.currencyCode}',
                ),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: OutlinedButton.icon(
                onPressed: onUseStops,
                icon: const Icon(Icons.add_location_alt_outlined, size: 18),
                label: const Text('Use these stops'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TripDetail extends StatelessWidget {
  const _TripDetail({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16),
          const SizedBox(width: 4),
          Text(text, style: Theme.of(context).textTheme.bodySmall),
        ],
      );
}
