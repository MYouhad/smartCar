import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:maplibre/maplibre.dart';

import '../../app/theme/app_colors.dart';
import '../../core/network/dio_client.dart';
import '../../core/services/firebase_auth_service.dart';
import '../authentication/presentation/providers/auth_provider.dart';
import '../home/presentation/pages/passenger_home.dart' show CampusMap;
import '../maps/data/services/place_search_service.dart';
import '../maps/domain/entities/map_location.dart';
import '../maps/domain/entities/place_suggestion.dart';
import '../maps/domain/entities/road_route.dart';
import '../reservations/data/journey_api.dart';
import '../reservations/presentation/pages/ride_journey.dart';
import '../trip_search/domain/entities/passenger_search.dart';
import '../trip_search/presentation/pages/trip_search_page.dart'
    show PassengerSearchResults;
import '../trips/presentation/providers/trip_provider.dart';
import '../vehicles/domain/vehicle.dart';
import '../vehicles/presentation/vehicle_provider.dart';
import 'widgets/journey_location_field.dart';

final rideRequestApiProvider = Provider((ref) {
  ref.watch(authProvider.select((state) => state.user?.id));
  return RideRequestApi(
      ref.watch(driverApiDioProvider), FirebaseAuthService().getIdToken);
});

final myTripRequestsProvider = FutureProvider.autoDispose((ref) async {
  final response =
      await ref.watch(rideRequestApiProvider).send('GET', action: '/me');
  return (response.data as List).cast<Map<String, dynamic>>();
});

final passengerRequestsProvider = FutureProvider.autoDispose((ref) async {
  final cancellation = CancelToken();
  ref.onDispose(cancellation.cancel);
  final response = await ref
      .watch(rideRequestApiProvider)
      .send('GET', cancellation: cancellation);
  return (response.data as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .map(_RideRequest.fromJson)
      .toList();
});

class RideRequestApi {
  const RideRequestApi(this.dio, this.getToken);

  final Dio dio;
  final Future<String?> Function() getToken;

  Future<Response<dynamic>> send(String method,
      {String action = '',
      Map<String, dynamic>? data,
      CancelToken? cancellation}) async {
    final token = await getToken();
    if (token == null || token.isEmpty) {
      throw StateError('A signed-in account is required.');
    }
    return dio.request<dynamic>('/ride-requests$action',
        data: data,
        cancelToken: cancellation,
        options: Options(
            method: method, headers: {'Authorization': 'Bearer $token'}));
  }
}

class _RideRequest {
  _RideRequest.fromJson(Map<String, dynamic> json)
      : json = json,
        id = json['id'] as String,
        isMatching = json['source'] == 'matching',
        passenger = json['passengerName'] as String? ?? 'Passenger',
        origin = json['origin'] as String,
        destination = json['destination'] as String,
        pickup = _point(json['originLatitude'], json['originLongitude']),
        dropoff =
            _point(json['destinationLatitude'], json['destinationLongitude']),
        departure = json['departureAt'] == null
            ? null
            : DateTime.parse(json['departureAt'] as String).toLocal(),
        seats = json['seats'] as int,
        price = json['contributionDh'] as num;

  final Map<String, dynamic> json;
  final String id;
  final bool isMatching;
  final String passenger;
  final String origin;
  final String destination;
  final MapLocation? pickup;
  final MapLocation? dropoff;
  final DateTime? departure;
  final int seats;
  final num price;

  static MapLocation? _point(dynamic latitude, dynamic longitude) {
    if (latitude is! num || longitude is! num) return null;
    final point = MapLocation(
        latitude: latitude.toDouble(), longitude: longitude.toDouble());
    return point.isValid ? point : null;
  }
}

String _errorMessage(Object error) {
  final data = error is DioException ? error.response?.data : null;
  if (data is Map && data['error'] is String) return data['error'] as String;
  if (data is Map && data['error'] is List) {
    return (data['error'] as List).join('\n');
  }
  return 'Connection unavailable. Please try again.';
}

class DriverRideRequests extends ConsumerStatefulWidget {
  const DriverRideRequests({super.key});

  @override
  ConsumerState<DriverRideRequests> createState() => _DriverRideRequestsState();
}

class _DriverRideRequestsState extends ConsumerState<DriverRideRequests> {
  late final Timer _refreshTimer;
  late final AppLifecycleListener _lifecycle;
  final _acceptedRequestIds = <String>{};
  final _placeSearch = PlaceSearchService();
  String _departureQuery = '';
  String _destinationQuery = '';
  PlaceSuggestion? _departurePlace;
  PlaceSuggestion? _destinationPlace;
  _RideRequest? _focusedRequest;
  bool _showMap = false;
  bool? _isCurrentRoute;
  bool _accepting = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () => _refresh(force: true));
    _refreshTimer =
        Timer.periodic(const Duration(seconds: 5), (_) => _refresh());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasCurrent = _isCurrentRoute;
    _isCurrentRoute = ModalRoute.isCurrentOf(context) ?? true;
    if (wasCurrent == false && _isCurrentRoute == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _refresh(force: true);
      });
    }
  }

  @override
  void dispose() {
    _refreshTimer.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Widget _locationSearch({required bool departure}) {
    return Autocomplete<PlaceSuggestion>(
      displayStringForOption: (place) => place.name,
      optionsBuilder: (value) async {
        if (value.text.trim().length < 2) return const <PlaceSuggestion>[];
        try {
          return await _placeSearch.search(value.text);
        } catch (_) {
          // Text filtering remains available when place suggestions are offline.
          return const <PlaceSuggestion>[];
        }
      },
      onSelected: (place) => setState(() {
        _focusedRequest = null;
        if (departure) {
          _departureQuery = place.name;
          _departurePlace = place;
        } else {
          _destinationQuery = place.name;
          _destinationPlace = place;
        }
      }),
      fieldViewBuilder: (context, controller, focus, onSubmitted) {
        return TextField(
          controller: controller,
          focusNode: focus,
          onSubmitted: (_) => onSubmitted(),
          decoration: InputDecoration(
            labelText: departure ? 'Départ' : 'Destination',
            prefixIcon:
                Icon(departure ? Icons.trip_origin : Icons.place_outlined),
            isDense: true,
          ),
          onChanged: (text) => setState(() {
            _focusedRequest = null;
            if (departure) {
              _departureQuery = text;
              _departurePlace = null;
            } else {
              _destinationQuery = text;
              _destinationPlace = null;
            }
          }),
        );
      },
    );
  }

  bool _matchesPlace(String address, MapLocation? point, String query,
      PlaceSuggestion? place) {
    if (query.trim().isEmpty ||
        address.toLowerCase().contains(query.trim().toLowerCase())) {
      return true;
    }
    return point != null && place != null && place.distanceFrom(point) <= 2;
  }

  void _refresh({bool force = false}) {
    if (_isCurrentRoute == true &&
        !_accepting &&
        (force || !ref.read(passengerRequestsProvider).isLoading)) {
      ref.invalidate(passengerRequestsProvider);
    }
  }

  Future<void> _accept(_RideRequest request) async {
    if (_accepting) return;
    setState(() => _accepting = true);
    try {
      final vehicles = await ref.read(vehiclesProvider.future);
      if (!mounted) return;
      final eligible = vehicles
          .where((vehicle) =>
              vehicle.verificationStatus ==
                  VehicleVerificationStatus.approved &&
              vehicle.details.passengerCapacity >= request.seats)
          .toList();
      if (eligible.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content:
                Text('An approved vehicle with enough seats is required.')));
        return;
      }
      final vehicle = await showDialog<Vehicle>(
        context: context,
        builder: (context) => SimpleDialog(
          title: const Text('Choose a vehicle'),
          children: [
            for (final vehicle in eligible)
              SimpleDialogOption(
                onPressed: () => Navigator.pop(context, vehicle),
                child: Text(vehicle.name),
              ),
          ],
        ),
      );
      if (!mounted || vehicle == null) return;
      final prefix = request.isMatching ? '/matching' : '';
      await ref.read(rideRequestApiProvider).send('POST',
          action: '$prefix/${request.id}/accept',
          data: {'vehicleId': vehicle.id});
      if (!mounted) return;
      setState(() => _acceptedRequestIds.add(request.id));
      ref.invalidate(passengerRequestsProvider);
      ref.invalidate(myTripsProvider);
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Trip and reservation confirmed.')));
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_errorMessage(error))));
      }
    } finally {
      if (mounted) {
        setState(() => _accepting = false);
        _refresh();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final requests = ref.watch(passengerRequestsProvider);
    final visibleRequests = (requests.valueOrNull ?? const <_RideRequest>[])
        .where((request) =>
            !_acceptedRequestIds.contains(request.id) &&
            _matchesPlace(request.origin, request.pickup, _departureQuery,
                _departurePlace) &&
            _matchesPlace(request.destination, request.dropoff,
                _destinationQuery, _destinationPlace))
        .toList();
    final requestOnMap = visibleRequests
            .where((request) => request.id == _focusedRequest?.id)
            .firstOrNull ??
        visibleRequests.where((request) => request.pickup != null).firstOrNull;
    final mapPlace = _destinationPlace ?? _departurePlace;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(
              child: Text('Passenger Requests',
                  style: Theme.of(context).textTheme.titleMedium)),
          IconButton(
            tooltip: _showMap ? 'Masquer la carte' : 'Afficher la carte',
            onPressed: () => setState(() => _showMap = !_showMap),
            icon: Icon(_showMap ? Icons.map : Icons.map_outlined),
          ),
          IconButton(
            tooltip: 'Refresh ride requests',
            onPressed: requests.isLoading || _accepting ? null : _refresh,
            icon: const Icon(Icons.refresh, color: AppColors.primary),
          ),
        ]),
        _locationSearch(departure: true),
        const SizedBox(height: 8),
        _locationSearch(departure: false),
        const SizedBox(height: 8),
        if (_showMap)
          SizedBox(
            height: 216,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: CampusMap(
                location: null,
                destinationName: _focusedRequest?.origin ??
                    mapPlace?.name ??
                    requestOnMap?.origin,
                destination: _focusedRequest?.pickup ??
                    mapPlace?.location ??
                    requestOnMap?.pickup,
                trips: const [],
                route: null,
                onDestinationTap: () => setState(() => _showMap = false),
                retry: _refresh,
                openRide: (_) {},
                extraMarkers: [
                  for (final request in visibleRequests)
                    if (request.pickup case final pickup?)
                      Marker(
                        point: Geographic(
                            lat: pickup.latitude, lon: pickup.longitude),
                        size: const Size(36, 36),
                        child: Material(
                          color: const Color(0xFF7040C8),
                          shape: const CircleBorder(),
                          child: IconButton(
                            iconSize: 18,
                            tooltip: request.origin,
                            icon: const Icon(Icons.person_pin_circle_outlined,
                                color: Colors.white),
                            onPressed: () =>
                                setState(() => _focusedRequest = request),
                          ),
                        ),
                      ),
                ],
              ),
            ),
          ),
        if (requests.isLoading && !requests.hasValue)
          const LinearProgressIndicator(),
        if (requests.hasError) Text(_errorMessage(requests.error!)),
        if (requests.hasValue && visibleRequests.isEmpty)
          Text(_departureQuery.isNotEmpty || _destinationQuery.isNotEmpty
              ? 'Aucune demande pour ces lieux.'
              : 'No open ride requests.'),
        for (final request in visibleRequests)
          Card(
            color: AppColors.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: _passengerPhoto(request.json),
                      title: Text(request.passenger),
                      subtitle: Text(
                          request.json['passengerUniversity'] as String? ??
                              'Verified university passenger')),
                  Text(request.json['status'] as String? ?? 'PENDING'),
                  if (request.json['routeDistanceKm'] != null)
                    Text([
                      request.json['routeDistanceKm'],
                      ' km · ',
                      request.json['routeDurationMinutes'] ?? '—',
                      ' min'
                    ].join()),
                  if ((request.json['notes'] as String?)?.isNotEmpty == true)
                    Text(request.json['notes'] as String),
                  Text('${request.origin} → ${request.destination}'),
                  Text(request.departure == null
                      ? 'As soon as possible'
                      : DateFormat('dd MMM yyyy · HH:mm')
                          .format(request.departure!)),
                  Text('${request.seats} seats · ${request.price} DH per seat'),
                  TextButton(
                      onPressed: () =>
                          Navigator.of(context).push(MaterialPageRoute<void>(
                              builder: (_) => RideRequestDetailsPage(
                                  request: request.json,
                                  onAccept: () {
                                    Navigator.of(context).pop();
                                    _accept(request);
                                  }))),
                      child: const Text('View details and route')),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      onPressed: _accepting ? null : () => _accept(request),
                      child: const Text('Accept Request'),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class PublishRideRequestPage extends ConsumerStatefulWidget {
  const PublishRideRequestPage({super.key, this.exploreTrips = false});
  final bool exploreTrips;
  @override
  ConsumerState<PublishRideRequestPage> createState() =>
      _PublishRideRequestPageState();
}

class _PublishRideRequestPageState
    extends ConsumerState<PublishRideRequestPage> {
  final _form = GlobalKey<FormState>();
  final _seats = TextEditingController(text: '1');
  final _price = TextEditingController();
  final _notes = TextEditingController();
  PlaceSuggestion? _pickup, _destination;
  RoadRoute? _route;
  DateTime? _departure;
  bool _saving = false, _routing = false;
  int _routeGeneration = 0;
  String? _error, _routeError;
  @override
  void dispose() {
    _seats.dispose();
    _price.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _pickDeparture() async {
    final now = DateTime.now();
    final date = await showDatePicker(
        context: context,
        initialDate:
            _departure != null && _departure!.isAfter(now) ? _departure : now,
        firstDate: DateUtils.dateOnly(now),
        lastDate: DateTime(now.year + 2));
    if (!mounted || date == null) return;
    if (widget.exploreTrips) {
      setState(() => _departure = date);
      return;
    }
    final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(_departure ?? now));
    if (!mounted || time == null) return;
    setState(() => _departure =
        DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  void _select(bool pickup, PlaceSuggestion? place) {
    setState(() {
      if (pickup) {
        _pickup = place;
      } else {
        _destination = place;
      }
      _route = null;
      _routeError = null;
    });
    _loadRoute();
  }

  Future<void> _loadRoute() async {
    final generation = ++_routeGeneration;
    final start = _pickup?.location, end = _destination?.location;
    setState(() => _routing = start != null && end != null);
    if (start == null || end == null) return;
    if (start.latitude == end.latitude && start.longitude == end.longitude) {
      setState(() {
        _routing = false;
        _routeError = 'Choose a different destination.';
      });
      return;
    }
    try {
      final json = await ref.read(journeyApiProvider).directions(
          startLat: start.latitude,
          startLng: start.longitude,
          endLat: end.latitude,
          endLng: end.longitude);
      if (mounted && generation == _routeGeneration) {
        setState(() {
          _route = RoadRoute.fromJson(json);
          _routeError = null;
        });
      }
    } catch (error) {
      if (mounted && generation == _routeGeneration) {
        setState(() =>
            _routeError = 'Could not calculate this route. Please retry.');
      }
    } finally {
      if (mounted && generation == _routeGeneration) {
        setState(() => _routing = false);
      }
    }
  }

  Future<void> _publish() async {
    if (_saving || !_form.currentState!.validate()) return;
    final departure = _departure,
        route = _route,
        pickup = _pickup,
        destination = _destination;
    if ((!widget.exploreTrips && departure == null) ||
        (departure != null &&
            (widget.exploreTrips
                ? DateUtils.dateOnly(departure)
                    .isBefore(DateUtils.dateOnly(DateTime.now()))
                : !departure.isAfter(DateTime.now())))) {
      setState(() => _error = 'Choose a future departure date and time.');
      return;
    }
    if (pickup == null || destination == null || route == null || _routing) {
      setState(
          () => _error = 'Select both locations and calculate a valid route.');
      return;
    }
    final seats = int.parse(_seats.text.trim());
    if (widget.exploreTrips) {
      await Navigator.of(context).push(MaterialPageRoute<void>(
          builder: (_) => PassengerSearchResults(
              search: PassengerSearch(
                  origin: pickup.location,
                  destination: destination,
                  route: route,
                  userId: ref.read(authProvider).user?.id),
              seats: seats,
              budget: null,
              departure: departure,
              dateOnly: true)));
      return;
    }
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Find a driver?'),
                content: Text([
                  pickup.name,
                  ' → ',
                  destination.name,
                  '\n',
                  seats,
                  ' seats · ',
                  DateFormat('dd MMM yyyy · HH:mm').format(departure!),
                  '\nA driver who accepts will confirm your reservation.'
                ].join()),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Back')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Find a Driver'))
                ]));
    if (!mounted || confirmed != true) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await ref.read(rideRequestApiProvider).send('POST', data: {
        'origin': pickup.name,
        'destination': destination.name,
        'originAddress': pickup.address,
        'destinationAddress': destination.address,
        'originLatitude': pickup.location.latitude,
        'originLongitude': pickup.location.longitude,
        'destinationLatitude': destination.location.latitude,
        'destinationLongitude': destination.location.longitude,
        'departureAt': departure!.toUtc().toIso8601String(),
        'seats': seats,
        'notes': _notes.text.trim(),
        if (_price.text.trim().isNotEmpty)
          'contributionDh': double.parse(_price.text.trim()),
      });
      if (mounted) {
        ref.invalidate(myTripRequestsProvider);
        Navigator.pop(context, true);
      }
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.surface,
        appBar: AppBar(
            title:
                Text(widget.exploreTrips ? 'Search a Trip' : 'Request a Ride')),
        body: SafeArea(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 700),
                    child: Form(
                        key: _form,
                        child: ListView(
                            padding: const EdgeInsets.all(20),
                            children: [
                              Text(
                                  widget.exploreTrips
                                      ? 'Explore available rides published by drivers.'
                                      : 'Send a ride request and let available drivers find you.',
                                  style: Theme.of(context).textTheme.bodyLarge),
                              const SizedBox(height: 24),
                              JourneyLocationField(
                                  label: 'Pickup',
                                  value: _pickup,
                                  enabled: !_saving,
                                  onChanged: (p) => _select(true, p)),
                              JourneyLocationField(
                                  label: 'Destination',
                                  value: _destination,
                                  enabled: !_saving,
                                  onChanged: (p) => _select(false, p)),
                              if (_routing) const LinearProgressIndicator(),
                              if (_routeError != null)
                                TextButton.icon(
                                    onPressed: _loadRoute,
                                    icon: const Icon(Icons.refresh),
                                    label: Text(_routeError!)),
                              if (_route != null) ...[
                                SizedBox(
                                    height: 240,
                                    child: ClipRRect(
                                        borderRadius: BorderRadius.circular(16),
                                        child: CampusMap(
                                            location: _pickup!.location,
                                            destinationName: _destination!.name,
                                            onDestinationTap: () {},
                                            trips: const [],
                                            destination: _destination!.location,
                                            route: _route,
                                            retry: _loadRoute,
                                            openRide: (_) {}))),
                                Padding(
                                    padding: const EdgeInsets.symmetric(
                                        vertical: 12),
                                    child: Text(
                                        [
                                          _route!.distanceKm.toStringAsFixed(1),
                                          ' km · ',
                                          _route!.durationMinutes,
                                          ' min'
                                        ].join(),
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium)),
                              ],
                              const SizedBox(height: 12),
                              OutlinedButton.icon(
                                  onPressed: _saving ? null : _pickDeparture,
                                  icon:
                                      const Icon(Icons.calendar_today_outlined),
                                  label: Text(_departure == null
                                      ? (widget.exploreTrips
                                          ? 'Any departure date · choose a date'
                                          : 'Choose departure date and time')
                                      : DateFormat(widget.exploreTrips
                                              ? 'dd MMM yyyy'
                                              : 'dd MMM yyyy · HH:mm')
                                          .format(_departure!))),
                              TextFormField(
                                  controller: _seats,
                                  enabled: !_saving,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                      labelText: 'Seats required'),
                                  validator: (value) {
                                    final seats = int.tryParse(value ?? '');
                                    return seats == null ||
                                            seats < 1 ||
                                            seats > 4
                                        ? 'Choose between 1 and 4 seats.'
                                        : null;
                                  }),
                              if (!widget.exploreTrips) ...[
                                const SizedBox(height: 16),
                                TextFormField(
                                    controller: _price,
                                    enabled: !_saving,
                                    keyboardType:
                                        const TextInputType.numberWithOptions(
                                            decimal: true),
                                    decoration: const InputDecoration(
                                        labelText:
                                            'Proposed contribution per seat (DH, optional)',
                                        helperText:
                                            'Leave empty to use the route estimate.'),
                                    validator: (value) {
                                      if (value?.trim().isEmpty != false) {
                                        return null;
                                      }
                                      final n = double.tryParse(value!.trim());
                                      return n == null ||
                                              !n.isFinite ||
                                              n < 0 ||
                                              n > 40
                                          ? 'Enter a contribution from 0 to 40 DH.'
                                          : null;
                                    }),
                                const SizedBox(height: 16),
                                TextFormField(
                                    controller: _notes,
                                    enabled: !_saving,
                                    maxLength: 1000,
                                    maxLines: 3,
                                    decoration: const InputDecoration(
                                        labelText:
                                            'Additional notes (optional)',
                                        hintText:
                                            'Pickup instructions or luggage details')),
                              ],
                              if (_error != null)
                                Text(_error!,
                                    style: TextStyle(
                                        color: Theme.of(context)
                                            .colorScheme
                                            .error)),
                              const SizedBox(height: 20),
                              FilledButton.icon(
                                  onPressed:
                                      _saving || _routing ? null : _publish,
                                  icon: _saving
                                      ? const SizedBox.square(
                                          dimension: 18,
                                          child: CircularProgressIndicator(
                                              strokeWidth: 2))
                                      : Icon(widget.exploreTrips
                                          ? Icons.directions_car_outlined
                                          : Icons.route_outlined),
                                  label: Text(_saving
                                      ? 'Publishing…'
                                      : widget.exploreTrips
                                          ? 'Explore Trips'
                                          : 'Find a Driver')),
                            ]))))),
      );
}

Widget _passengerPhoto(Map<String, dynamic> request) {
  final photo = request['passengerPhoto'] as String?;
  ImageProvider? image;
  if (photo != null && photo.isNotEmpty) {
    try {
      image = MemoryImage(base64Decode(photo));
    } on FormatException {
      image = null;
    }
  }
  return CircleAvatar(
      backgroundImage: image,
      child: image == null ? const Icon(Icons.person_outline) : null);
}

String _routeLabel(Map<String, dynamic> r) =>
    [r['origin'], r['destination']].join(' → ');
String _fareLabel(Map<String, dynamic> r) =>
    [r['seats'], ' seats · ', r['contributionDh'], ' DH per seat'].join();
String _driverLabel(Map<String, dynamic> r) => [
      'Driver: ',
      r['trip']['driver']?['fullName'] ?? 'Assigned',
      ' · Trip: ',
      r['trip']['status']
    ].join();

class MyRideRequestsPage extends ConsumerStatefulWidget {
  const MyRideRequestsPage({super.key});
  @override
  ConsumerState<MyRideRequestsPage> createState() => _MyRideRequestsPageState();
}

class _MyRideRequestsPageState extends ConsumerState<MyRideRequestsPage> {
  Timer? _timer;
  bool _busy = false;
  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (!_busy && !ref.read(myTripRequestsProvider).isLoading) {
        ref.invalidate(myTripRequestsProvider);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _cancel(String id) async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
                title: const Text('Cancel this request?'),
                content:
                    const Text('Drivers will no longer be able to accept it.'),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Keep request')),
                  FilledButton(
                      onPressed: () => Navigator.pop(context, true),
                      child: const Text('Cancel request'))
                ]));
    if (!mounted || confirmed != true) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(rideRequestApiProvider)
          .send('POST', action: ['/', id, '/cancel'].join(), data: {});
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_errorMessage(error))));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        ref.invalidate(myTripRequestsProvider);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final requests = ref.watch(myTripRequestsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('My Trip Requests'), actions: [
        IconButton(
            onPressed: () => ref.invalidate(myTripRequestsProvider),
            icon: const Icon(Icons.refresh))
      ]),
      floatingActionButton: FloatingActionButton(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<bool>(
              builder: (_) => const PublishRideRequestPage())),
          child: const Icon(Icons.add)),
      body: requests.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
            child: TextButton(
                onPressed: () => ref.invalidate(myTripRequestsProvider),
                child: Text([_errorMessage(error), ' Tap to retry.'].join()))),
        data: (items) => RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(myTripRequestsProvider);
            await ref.read(myTripRequestsProvider.future);
          },
          child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
              physics: const AlwaysScrollableScrollPhysics(),
              children: [
                if (items.isEmpty)
                  const Text(
                      'No ride requests yet. Create a request to find a driver.'),
                for (final r in items)
                  Card(
                      child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(_routeLabel(r),
                                    style: Theme.of(context)
                                        .textTheme
                                        .titleMedium),
                                Text(DateFormat('dd MMM yyyy · HH:mm').format(
                                    DateTime.parse(r['departureAt'] as String)
                                        .toLocal())),
                                Text(_fareLabel(r)),
                                Text(['Status: ', r['status']].join()),
                                TextButton(
                                    onPressed: () => Navigator.of(context).push(
                                        MaterialPageRoute<void>(
                                            builder: (_) =>
                                                RideRequestDetailsPage(
                                                    request: r))),
                                    child:
                                        const Text('View details and route')),
                                if (r['trip'] != null) ...[
                                  Text(_driverLabel(r)),
                                  if (r['trip']['vehicle'] != null)
                                    Text([
                                      r['trip']['vehicle']['make'],
                                      r['trip']['vehicle']['model'],
                                      r['trip']['vehicle']['color']
                                    ].whereType<String>().join(' · ')),
                                  if (r['acceptedAt'] != null)
                                    Text([
                                      'Confirmed: ',
                                      DateFormat('dd MMM yyyy · HH:mm').format(
                                          DateTime.parse(
                                                  r['acceptedAt'] as String)
                                              .toLocal())
                                    ].join()),
                                ],
                                if (r['status'] == 'PENDING' ||
                                    r['status'] == 'OPEN')
                                  TextButton(
                                      onPressed: _busy
                                          ? null
                                          : () => _cancel(r['id'] as String),
                                      child: const Text('Cancel request')),
                              ]))),
              ]),
        ),
      ),
    );
  }
}

class RideRequestDetailsPage extends ConsumerStatefulWidget {
  const RideRequestDetailsPage(
      {super.key, required this.request, this.onAccept});
  final Map<String, dynamic> request;
  final VoidCallback? onAccept;
  @override
  ConsumerState<RideRequestDetailsPage> createState() =>
      _RideRequestDetailsPageState();
}

class _RideRequestDetailsPageState
    extends ConsumerState<RideRequestDetailsPage> {
  RoadRoute? _route;
  String? _error;
  bool _loading = false;
  MapLocation? _point(String prefix) {
    final lat = widget.request[[prefix, 'Latitude'].join()] as num?;
    final lng = widget.request[[prefix, 'Longitude'].join()] as num?;
    return lat == null || lng == null
        ? null
        : MapLocation(latitude: lat.toDouble(), longitude: lng.toDouble());
  }

  @override
  void initState() {
    super.initState();
    Future.microtask(_load);
  }

  Future<void> _load() async {
    final start = _point('origin'), end = _point('destination');
    if (!mounted || _loading || start == null || end == null) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = widget.request;
      if (r['routeGeometry'] is Map &&
          r['routeDistanceKm'] != null &&
          r['routeDurationMinutes'] != null) {
        final route = RoadRoute.fromJson({
          'route': {
            'geometry': r['routeGeometry'],
            'distanceKm': r['routeDistanceKm'],
            'durationMinutes': r['routeDurationMinutes'],
            'durationSeconds': (r['routeDurationMinutes'] as num) * 60
          }
        });
        setState(() => _route = route);
        return;
      }
      final json = await ref.read(journeyApiProvider).directions(
          startLat: start.latitude,
          startLng: start.longitude,
          endLat: end.latitude,
          endLng: end.longitude);
      if (mounted) {
        setState(() => _route = RoadRoute.fromJson(json));
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Route unavailable. Tap to retry.');
      }
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.request;
    return Scaffold(
        appBar: AppBar(title: const Text('Ride request details')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Text(_routeLabel(r), style: Theme.of(context).textTheme.titleLarge),
          Text(r['departureAt'] == null
              ? 'As soon as possible'
              : DateFormat('dd MMM yyyy · HH:mm').format(
                  DateTime.parse(r['departureAt'] as String).toLocal())),
          if ((r['originAddress'] as String?)?.isNotEmpty == true)
            Text(['Pickup: ', r['originAddress']].join()),
          if ((r['destinationAddress'] as String?)?.isNotEmpty == true)
            Text(['Destination: ', r['destinationAddress']].join()),
          Text(_fareLabel(r)),
          Text(['Status: ', r['status']].join()),
          if (r['passengerName'] != null)
            ListTile(
                contentPadding: EdgeInsets.zero,
                leading: _passengerPhoto(r),
                title: Text(r['passengerName'] as String)),
          if ((r['notes'] as String?)?.isNotEmpty == true)
            Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text(r['notes'] as String)),
          if (r['createdAt'] != null)
            Text([
              'Requested: ',
              DateFormat('dd MMM yyyy · HH:mm')
                  .format(DateTime.parse(r['createdAt'] as String).toLocal())
            ].join()),
          if (r['passengerUniversity'] != null)
            Text(r['passengerUniversity'] as String),
          if (r['trip'] != null) ...[
            Text(_driverLabel(r)),
            if (r['trip']['vehicle'] != null)
              Text([
                r['trip']['vehicle']['make'],
                r['trip']['vehicle']['model'],
                r['trip']['vehicle']['color']
              ].whereType<String>().join(' · ')),
            if (r['acceptedAt'] != null)
              Text([
                'Confirmed: ',
                DateFormat('dd MMM yyyy · HH:mm')
                    .format(DateTime.parse(r['acceptedAt'] as String).toLocal())
              ].join()),
          ],
          if (r['reservationId'] != null)
            FilledButton.icon(
                onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                        builder: (_) => RideJourney(
                            reservationId: r['reservationId'] as String))),
                icon: const Icon(Icons.directions_car_outlined),
                label: const Text('View confirmed ride')),
          if (widget.onAccept != null)
            FilledButton(
                onPressed: widget.onAccept,
                child: const Text('Accept request')),
          if (_route != null)
            Text([
              _route!.distanceKm.toStringAsFixed(1),
              ' km · ',
              _route!.durationMinutes,
              ' min'
            ].join()),
          if (_loading) const LinearProgressIndicator(),
          if (_error != null)
            TextButton(onPressed: _load, child: Text(_error!)),
          if (_point('origin') != null && _point('destination') != null)
            SizedBox(
                height: 340,
                child: CampusMap(
                    location: _point('origin'),
                    destinationName: r['destination'] as String,
                    onDestinationTap: () {},
                    trips: const [],
                    destination: _point('destination'),
                    route: _route,
                    retry: _load,
                    openRide: (_) {})),
        ]));
  }
}
