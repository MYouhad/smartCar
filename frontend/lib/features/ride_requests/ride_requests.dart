import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:maplibre/maplibre.dart';

import '../../app/theme/app_colors.dart';
import '../../core/network/dio_client.dart';
import '../../core/services/firebase_auth_service.dart';
import '../home/presentation/pages/passenger_home.dart' show CampusMap;
import '../maps/data/services/place_search_service.dart';
import '../maps/domain/entities/map_location.dart';
import '../maps/domain/entities/place_suggestion.dart';
import '../trips/presentation/providers/trip_provider.dart';
import '../vehicles/domain/vehicle.dart';
import '../vehicles/presentation/vehicle_provider.dart';

final _apiProvider = Provider((ref) => _RideRequestApi(
      ref.watch(driverApiDioProvider),
      FirebaseAuthService().getIdToken,
    ));

final _requestsProvider = FutureProvider.autoDispose((ref) async {
  final cancellation = CancelToken();
  ref.onDispose(cancellation.cancel);
  final response =
      await ref.watch(_apiProvider).send('GET', cancellation: cancellation);
  return (response.data as List<dynamic>)
      .cast<Map<String, dynamic>>()
      .map(_RideRequest.fromJson)
      .toList();
});

class _RideRequestApi {
  const _RideRequestApi(this.dio, this.getToken);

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
      : id = json['id'] as String,
        isMatching = json['source'] == 'matching',
        passenger = json['passengerName'] as String,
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
        (force || !ref.read(_requestsProvider).isLoading)) {
      ref.invalidate(_requestsProvider);
    }
  }

  Future<void> _accept(_RideRequest request) async {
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
      await ref.read(_apiProvider).send('POST',
          action: '$prefix/${request.id}/accept',
          data: {'vehicleId': vehicle.id});
      if (!mounted) return;
      setState(() => _acceptedRequestIds.add(request.id));
      ref.invalidate(_requestsProvider);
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
    final requests = ref.watch(_requestsProvider);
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
              child: Text('Passenger ride requests',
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
                  Text(request.passenger,
                      style: Theme.of(context).textTheme.titleSmall),
                  Text('${request.origin} → ${request.destination}'),
                  Text(request.departure == null
                      ? 'As soon as possible'
                      : DateFormat('dd MMM yyyy · HH:mm')
                          .format(request.departure!)),
                  Text('${request.seats} seats · ${request.price} DH per seat'),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      onPressed: _accepting ? null : () => _accept(request),
                      child: const Text('Accept'),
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
  const PublishRideRequestPage({super.key});

  @override
  ConsumerState<PublishRideRequestPage> createState() =>
      _PublishRideRequestPageState();
}

class _PublishRideRequestPageState
    extends ConsumerState<PublishRideRequestPage> {
  final _form = GlobalKey<FormState>();
  final _origin = TextEditingController();
  final _destination = TextEditingController();
  final _seats = TextEditingController(text: '1');
  final _price = TextEditingController();
  DateTime? _departure;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    for (final controller in [_origin, _destination, _seats, _price]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _pickDeparture() async {
    final now = DateTime.now();
    final date = await showDatePicker(
        context: context,
        initialDate: _departure ?? now,
        firstDate: DateUtils.dateOnly(now),
        lastDate: DateTime(now.year + 2));
    if (!mounted || date == null) return;
    final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.fromDateTime(_departure ?? now));
    if (!mounted || time == null) return;
    setState(() => _departure =
        DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  Future<void> _publish() async {
    if (!_form.currentState!.validate()) return;
    final departure = _departure;
    if (departure == null || !departure.isAfter(DateTime.now())) {
      setState(() => _error = 'Choose a future departure date and time.');
      return;
    }
    setState(() {
      _error = null;
      _saving = true;
    });
    try {
      await ref.read(_apiProvider).send('POST', data: {
        'origin': _origin.text.trim(),
        'destination': _destination.text.trim(),
        'departureAt': departure.toUtc().toIso8601String(),
        'seats': int.parse(_seats.text.trim()),
        'contributionDh': int.parse(_price.text.trim()),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) setState(() => _error = _errorMessage(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(title: const Text('Request a ride')),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              _place('Departure', _origin),
              _place('Destination', _destination),
              OutlinedButton.icon(
                onPressed: _saving ? null : _pickDeparture,
                icon: const Icon(Icons.calendar_today_outlined),
                label: Text(_departure == null
                    ? 'Choose departure date and time'
                    : DateFormat('dd MMM yyyy · HH:mm').format(_departure!)),
              ),
              _number('Seats', _seats, 1, 4294967295),
              _number('Proposed price per seat (DH)', _price, 0, 40),
              if (_error != null)
                Text(_error!,
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error)),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _saving ? null : _publish,
                child: Text(_saving ? 'Publishing…' : 'Publish request'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _place(String label, TextEditingController controller) =>
      TextFormField(
        controller: controller,
        maxLength: 255,
        decoration: InputDecoration(labelText: label),
        validator: (value) =>
            value?.trim().isNotEmpty == true ? null : 'Required',
      );

  Widget _number(
          String label, TextEditingController controller, int min, int max) =>
      TextFormField(
        controller: controller,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(labelText: label),
        validator: (value) {
          final number = int.tryParse(value?.trim() ?? '');
          if (number == null || number < min || number > max) {
            return min == 0
                ? 'Enter a price from 0 to 40 DH.'
                : 'Enter a valid number of seats.';
          }
          return null;
        },
      );
}
