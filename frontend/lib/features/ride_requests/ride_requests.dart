import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../app/theme/app_colors.dart';
import '../authentication/presentation/providers/auth_provider.dart';
import '../maps/domain/entities/map_location.dart';
import '../maps/domain/entities/road_route.dart';
import '../maps/presentation/pages/trip_map_page.dart';
import '../home/presentation/pages/passenger_home.dart' show CampusMap;
import '../reservations/data/journey_api.dart';
import '../../core/network/dio_client.dart';
import '../../core/services/firebase_auth_service.dart';
import '../trips/presentation/providers/trip_provider.dart';
import '../vehicles/domain/vehicle.dart';
import '../vehicles/presentation/vehicle_provider.dart';

final _apiProvider = Provider((ref) {
  ref.watch(authProvider.select((state) => state.user?.id));
  return _RideRequestApi(
      ref.watch(driverApiDioProvider), FirebaseAuthService().getIdToken);
});

final _myRequestsProvider = FutureProvider.autoDispose((ref) async {
  final response = await ref.watch(_apiProvider).send('GET', action: '/me');
  return (response.data as List).cast<Map<String, dynamic>>();
});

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
      : json = json,
        id = json['id'] as String,
        isMatching = json['source'] == 'matching',
        passenger = json['passengerName'] as String? ?? 'Passenger',
        origin = json['origin'] as String,
        destination = json['destination'] as String,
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
  final DateTime? departure;
  final int seats;
  final num price;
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

  void _refresh({bool force = false}) {
    if (_isCurrentRoute == true &&
        !_accepting &&
        (force || !ref.read(_requestsProvider).isLoading)) {
      ref.invalidate(_requestsProvider);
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
      await ref.read(_apiProvider).send('POST',
          action: '$prefix/${request.id}/accept', data: {'vehicleId': vehicle.id});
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
        .where((request) => !_acceptedRequestIds.contains(request.id));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(children: [
          Expanded(
              child: Text('Passenger ride requests',
                  style: Theme.of(context).textTheme.titleMedium)),
          IconButton(
            tooltip: 'Refresh ride requests',
            onPressed: requests.isLoading || _accepting ? null : _refresh,
            icon: const Icon(Icons.refresh, color: AppColors.primary),
          ),
        ]),
        if (requests.isLoading && !requests.hasValue)
          const LinearProgressIndicator(),
        if (requests.hasError) Text(_errorMessage(requests.error!)),
        if (requests.hasValue && visibleRequests.isEmpty)
          const Text('No open ride requests.'),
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
  MapLocation? _originPoint, _destinationPoint;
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
        'originLatitude': _originPoint?.latitude,
        'originLongitude': _originPoint?.longitude,
        'destinationLatitude': _destinationPoint?.latitude,
        'destinationLongitude': _destinationPoint?.longitude,
        'origin': _origin.text.trim(),
        'destination': _destination.text.trim(),
        'departureAt': departure.toUtc().toIso8601String(),
        'seats': int.parse(_seats.text.trim()),
        'contributionDh': int.parse(_price.text.trim()),
      });
      if (mounted) {
        ref.invalidate(_myRequestsProvider);
        Navigator.pop(context, true);
      }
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
        enabled: !_saving,
        maxLength: 255,
        onChanged: (_) => setState(() {
          if (controller == _origin) {
            _originPoint = null;
          } else {
            _destinationPoint = null;
          }
        }),
        decoration: InputDecoration(
            labelText: label,
            suffixIcon: IconButton(
              tooltip: 'Choose location on map',
              icon: const Icon(Icons.location_searching),
              onPressed: _saving
                  ? null
                  : () async {
                      final point = await Navigator.of(context)
                          .push<MapLocation>(MaterialPageRoute(
                              builder: (_) => const TripMapPage()));
                      if (!mounted || point == null) return;
                      setState(() {
                        controller.text = [
                          point.latitude.toStringAsFixed(6),
                          point.longitude.toStringAsFixed(6)
                        ].join(', ');
                        if (controller == _origin) {
                          _originPoint = point;
                        } else {
                          _destinationPoint = point;
                        }
                      });
                    },
            )),
        validator: (value) {
          if (value?.trim().isNotEmpty != true) return 'Required';
          if (controller == _destination &&
              value!.trim().toLowerCase() ==
                  _origin.text.trim().toLowerCase()) {
            return 'Choose a different destination.';
          }
          return null;
        },
      );
  Widget _number(
          String label, TextEditingController controller, int min, int max) =>
      TextFormField(
        controller: controller,
        enabled: !_saving,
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
      if (!_busy && !ref.read(_myRequestsProvider).isLoading) {
        ref.invalidate(_myRequestsProvider);
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _cancel(String id) async {
    setState(() => _busy = true);
    try {
      await ref
          .read(_apiProvider)
          .send('POST', action: ['/', id, '/cancel'].join(), data: {});
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(_errorMessage(error))));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
        ref.invalidate(_myRequestsProvider);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final requests = ref.watch(_myRequestsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('My ride requests'), actions: [
        IconButton(
            onPressed: () => ref.invalidate(_myRequestsProvider),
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
                onPressed: () => ref.invalidate(_myRequestsProvider),
                child: Text([_errorMessage(error), ' Tap to retry.'].join()))),
        data: (items) => RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(_myRequestsProvider);
            await ref.read(_myRequestsProvider.future);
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
                                if (r['trip'] != null) Text(_driverLabel(r)),
                                if (r['status'] == 'OPEN')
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
          Text(DateFormat('dd MMM yyyy · HH:mm')
              .format(DateTime.parse(r['departureAt'] as String).toLocal())),
          Text(_fareLabel(r)),
          Text(['Status: ', r['status']].join()),
          if (r['passengerName'] != null)
            Text(['Passenger: ', r['passengerName']].join()),
          if (r['passengerUniversity'] != null)
            Text(r['passengerUniversity'] as String),
          if (r['trip'] != null) Text(_driverLabel(r)),
          if (widget.onAccept != null)
            FilledButton(
                onPressed: widget.onAccept,
                child: const Text('Accept request')),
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
