import 'package:smartcar/features/home/presentation/widgets/app_drawer.dart';
import 'pickup_sharing.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../vehicles/domain/vehicle.dart';
import '../../../vehicles/presentation/vehicle_provider.dart';
import '../../../vehicles/presentation/vehicle_theme.dart';
import '../../domain/entities/trip.dart';
import '../../../maps/presentation/widgets/live_trip_publisher_host.dart';
import '../../../maps/presentation/providers/maps_provider.dart';
import '../providers/trip_provider.dart';
import '../trip_api_error.dart';
import '../widgets/trip_publish_controls.dart';
import 'active_trip_page.dart';
import 'publish_trip_page.dart';

String tripDateLabel(DateTime departure) {
  return DateFormat('EEE, MMM d, y · h:mm a', 'en_US')
      .format(departure.toLocal());
}

String tripStatusLabel(Trip trip, DateTime now) {
  return switch (trip.status) {
    TripStatus.published =>
      trip.isUpcoming(now) ? 'Published' : 'Ready to start',
    TripStatus.cancelled => 'Cancelled',
    TripStatus.inProgress => 'In progress',
    TripStatus.completed => 'Completed',
  };
}

String tripContributionLabel(Trip trip) {
  final amount = trip.details.contributionDh;
  final formattedAmount = NumberFormat('0.00', 'en_US').format(amount ?? 0);
  return amount == null || amount == 0 ? 'Free' : '$formattedAmount DH';
}

Future<T> completeTripAndStopPublisher<T>({
  required Future<T> Function() complete,
  required Future<void> Function() stopPublisher,
}) async {
  final result = await complete();
  await stopPublisher();
  return result;
}

enum TripDetailsAction { edit, cancel }

class TripDetailsPage extends ConsumerStatefulWidget {
  const TripDetailsPage({
    super.key,
    required this.trip,
    this.isPreview = false,
    this.backTooltip = 'Back to trips',
    this.originCoordinates,
    this.destinationCoordinates,
    this.initialAction,
  });

  final Trip trip;
  final bool isPreview;
  final String backTooltip;
  final String? originCoordinates;
  final String? destinationCoordinates;
  final TripDetailsAction? initialAction;

  @override
  ConsumerState<TripDetailsPage> createState() => _TripDetailsPageState();
}

class _TripDetailsPageState extends ConsumerState<TripDetailsPage> {
  late Trip trip = widget.trip;
  bool _changingStatus = false;
  bool _loading = false;
  String? _loadError;
  Timer? _departureTimer;
  bool _initialActionHandled = false;

  @override
  void initState() {
    super.initState();
    if (widget.isPreview) {
      _watchDeparture();
      _scheduleInitialAction();
    } else {
      _loadTrip();
    }
  }

  Future<void> _loadTrip() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final latest = await ref.read(tripRepositoryProvider).getById(trip.id);
      if (!mounted) return;
      setState(() => trip = latest);
      _watchDeparture();
      _scheduleInitialAction();
    } catch (error) {
      if (mounted) {
        setState(() => _loadError =
            tripApiErrorMessage(error, 'Could not load this trip.'));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _departureTimer?.cancel();
    super.dispose();
  }

  void _scheduleInitialAction() {
    final action = widget.initialAction;
    if (action == null || _initialActionHandled) return;
    _initialActionHandled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !trip.isUpcoming(DateTime.now())) return;
      switch (action) {
        case TripDetailsAction.edit:
          unawaited(_editTrip());
        case TripDetailsAction.cancel:
          unawaited(_cancelTrip(context));
      }
    });
  }

  Future<void> _cancelTrip(BuildContext context) {
    if (!trip.isUpcoming(DateTime.now())) return Future.value();
    return _confirmStatusChange(
      context,
      action: 'Cancel trip',
      confirmation: 'Confirm cancellation',
      dismissLabel: 'Keep trip',
      description: 'The trip will remain visible in your cancelled trips.',
      changeStatus: ref.read(tripRepositoryProvider).cancel,
    );
  }

  void _watchDeparture() {
    _departureTimer?.cancel();
    final now = DateTime.now();
    if (trip.isUpcoming(now)) {
      _departureTimer = Timer(trip.details.departureAt.difference(now), () {
        setState(() {});
      });
    }
  }

  void _refreshTrip(Trip updatedTrip) {
    setState(() => trip = updatedTrip);
    _watchDeparture();
    ref.invalidate(myTripsProvider);
  }

  Future<void> _editTrip() async {
    if (!trip.isUpcoming(DateTime.now())) return;
    final updatedTrip = await Navigator.of(context).push<Trip>(
      MaterialPageRoute(
        builder: (_) =>
            PublishTripPage(isPreview: widget.isPreview, tripToEdit: trip),
      ),
    );
    if (mounted && updatedTrip != null) _refreshTrip(updatedTrip);
  }

  Future<void> _confirmStatusChange(
    BuildContext themedContext, {
    required String action,
    required String confirmation,
    required Future<Trip> Function(String id) changeStatus,
    String dismissLabel = 'Back',
    String? description,
  }) async {
    if (_changingStatus) return;
    setState(() => _changingStatus = true);
    try {
      final confirmed = await showDialog<bool>(
        context: themedContext,
        builder: (context) => AlertDialog(
          title: Text('$action ?'),
          content: description == null ? null : Text(description),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(dismissLabel)),
            FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(confirmation)),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
      final updatedTrip = await changeStatus(trip.id);
      if (mounted) _refreshTrip(updatedTrip);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(tripApiErrorMessage(
            error,
            'Could not update the trip status. Please try again.',
          ))),
        );
      }
    } finally {
      if (mounted) setState(() => _changingStatus = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading || _loadError != null) {
      return Theme(
        data: driverTheme(),
        child: Scaffold(
          drawer: const AppDrawer(),
          appBar: AppBar(
            leadingWidth: 96,
            leading: const DrawerNavigation(),
          ),
          body: Center(
            child: _loading
                ? const CircularProgressIndicator(
                    semanticsLabel: 'Loading trip')
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_loadError!, textAlign: TextAlign.center),
                      TextButton(
                          onPressed: _loadTrip, child: const Text('Try again')),
                    ],
                  ),
          ),
        ),
      );
    }
    final vehicles =
        ref.watch(vehiclesProvider).valueOrNull ?? const <Vehicle>[];
    final details = trip.details;
    final hasContribution = (details.contributionDh ?? 0) > 0;
    final originCoordinates = details.origin == widget.trip.details.origin
        ? widget.originCoordinates
        : null;
    final destinationCoordinates =
        details.destination == widget.trip.details.destination
            ? widget.destinationCoordinates
            : null;
    final vehicle = vehicles
        .where((vehicle) => vehicle.id == details.vehicleId)
        .firstOrNull;
    final now = DateTime.now();
    final vehicleApproved =
        vehicle?.verificationStatus == VehicleVerificationStatus.approved ||
            (widget.isPreview && vehicle?.verificationStatus == null);
    if (trip.status == TripStatus.inProgress) {
      return LiveTripPublisherHost(
        tripId: trip.id,
        isActive: trip.status == TripStatus.inProgress,
        onUnavailable: (error) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Localisation indisponible: $error')),
          );
        },
        child: ActiveTripPage(
          trip: trip,
          departureLabel: tripDateLabel(details.departureAt),
          vehicleLabel: vehicle?.name ?? 'Véhicule indisponible',
          backTooltip: widget.backTooltip,
          onComplete: _changingStatus
              ? null
              : (context) => _confirmStatusChange(
                    context,
                    action: 'Terminer le trajet',
                    confirmation: 'Confirmer la fin du trajet',
                    changeStatus: (id) async {
                      return completeTripAndStopPublisher(
                        complete: () =>
                            ref.read(tripRepositoryProvider).complete(id),
                        stopPublisher: () => ref
                            .read(liveTripLocationServiceProvider(id))
                            .stop(),
                      );
                    },
                  ),
        ),
      );
    }
    return Theme(
      data: driverTheme(),
      child: Builder(
          builder: (context) => Scaffold(
                drawer: const AppDrawer(),
                backgroundColor: driverSurface,
                body: SafeArea(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(
                            driverPageMargin, 24, driverPageMargin, 32),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(children: [
                              TripCircleButton(
                                tooltip: widget.backTooltip,
                                onPressed: () => Navigator.maybePop(context),
                                child: const Icon(Icons.chevron_left),
                              ),
                              const Expanded(
                                  child: Center(
                                      child:
                                          DriverSectionHeader('Trip details'))),
                              const SizedBox(width: 44, child: DrawerButton()),
                            ]),
                            DriverCard(
                              padding: 14,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(spacing: 8, runSpacing: 6, children: [
                                    TripPill(tripStatusLabel(trip, now)),
                                    DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: driverAccent,
                                        borderRadius: BorderRadius.circular(20),
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 10, vertical: 4),
                                        child: Text(
                                            hasContribution
                                                ? '${tripContributionLabel(trip)} / seat'
                                                : tripContributionLabel(trip),
                                            style: const TextStyle(
                                                color: driverOnAccent)),
                                      ),
                                    ),
                                  ]),
                                  if (hasContribution) ...[
                                    const SizedBox(height: 10),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: AppColors.surfaceContainerLow,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: const Text(
                                        'Estimated fuel cost shared equally between the driver and confirmed passengers. SmartCar does not collect payments.',
                                        style: TextStyle(
                                            color: AppColors.onSurfaceVariant),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 10),
                                  Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const DriverIconTile(
                                            Icons.alt_route_rounded,
                                            size: 34),
                                        const SizedBox(width: 8),
                                        Expanded(
                                            child: Text.rich(
                                          TextSpan(children: [
                                            TextSpan(text: details.origin),
                                            const TextSpan(text: ' → '),
                                            TextSpan(text: details.destination),
                                          ]),
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleLarge,
                                        )),
                                      ]),
                                  const SizedBox(height: 8),
                                  Row(children: [
                                    const Icon(Icons.schedule_outlined,
                                        color: driverAccent, size: 17),
                                    const SizedBox(width: 6),
                                    Expanded(
                                        child: TripNote(tripDateLabel(
                                            details.departureAt))),
                                  ]),
                                  if (originCoordinates case final coordinates?)
                                    TripNote('Departure · $coordinates'),
                                  if (destinationCoordinates
                                      case final coordinates?)
                                    TripNote('Destination · $coordinates'),
                                ],
                              ),
                            ),
                            if (details.estimatedTotalCostDh != null) ...[
                              const SizedBox(height: driverSectionGap),
                              DriverCard(
                                padding: 14,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Automatic cost sharing',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium),
                                    const SizedBox(height: 8),
                                    Text(
                                        'Route · ${details.routeDistanceKm?.toStringAsFixed(2) ?? '—'} km'),
                                    Text(
                                        'Vehicle · ${details.vehicleCategory ?? '—'} · ${details.fuelType ?? '—'}'),
                                    Text(
                                        'Fuel · ${details.fuelPriceDh?.toStringAsFixed(2) ?? '—'} DH/L · ${details.fuelConsumptionLPer100Km?.toStringAsFixed(1) ?? '—'} L/100 km'),
                                    Text(
                                        'Estimated total · ${details.estimatedTotalCostDh!.toStringAsFixed(2)} DH'),
                                    Text(
                                        'Passengers · ${details.confirmedPassengerCount} confirmed · ${details.totalOccupants} occupants including driver'),
                                    Text(
                                        'Estimated share per person · ${details.contributionDh?.toStringAsFixed(2) ?? '—'} DH'),
                                    if (details.pricingHistory.isNotEmpty) ...[
                                      const Divider(),
                                      ExpansionTile(
                                        tilePadding: EdgeInsets.zero,
                                        title: const Text(
                                            'Pricing adjustment history'),
                                        children: [
                                          for (final row in details
                                              .pricingHistory.reversed)
                                            ListTile(
                                              dense: true,
                                              contentPadding: EdgeInsets.zero,
                                              title: Text(
                                                  '${row['reason'] ?? 'Updated'} · ${((row['contributionDh'] as num?)?.toDouble() ?? 0).toStringAsFixed(2)} DH / person'),
                                              subtitle: Text(
                                                  row['previousContributionDh'] ==
                                                          null
                                                      ? 'Initial estimate'
                                                      : 'Changed by ${(((row['contributionDh'] as num).toDouble() - (row['previousContributionDh'] as num).toDouble()).abs()).toStringAsFixed(2)} DH · ${row['confirmedPassengerCount'] ?? 0} passengers confirmed'),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: driverSectionGap),
                            DriverCard(
                              padding: 12,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Row(children: [
                                    const SizedBox(
                                        width: 64,
                                        height: 36,
                                        child: TripVehicleDrawing()),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            const TripNote('Vehicle'),
                                            Text(
                                                vehicle?.name ??
                                                    'Vehicle unavailable',
                                                style: const TextStyle(
                                                    fontWeight:
                                                        FontWeight.w800)),
                                            if (vehicle != null)
                                              TripNote(vehicle
                                                  .details.registrationNumber),
                                          ]),
                                    ),
                                  ]),
                                  const Divider(height: 16),
                                  Row(children: [
                                    const Icon(Icons.event_seat_outlined,
                                        color: driverAccent, size: 18),
                                    const SizedBox(width: 8),
                                    Expanded(
                                        child: Text(
                                            trip.availableSeats == null
                                                ? 'Seats offered'
                                                : 'Seats available',
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w800))),
                                    Text(
                                        '${trip.availableSeats ?? details.seats}',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w800)),
                                  ]),
                                ],
                              ),
                            ),
                            if (trip.isUpcoming(now)) ...[
                              const SizedBox(height: driverSectionGap),
                              Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    OutlinedButton.icon(
                                        onPressed:
                                            _changingStatus ? null : _editTrip,
                                        icon: const Icon(Icons.edit_outlined),
                                        label: const Text('Edit')),
                                    const SizedBox(height: 8),
                                    OutlinedButton.icon(
                                        style: OutlinedButton.styleFrom(
                                            foregroundColor: driverError,
                                            side: const BorderSide(
                                                color: driverError)),
                                        onPressed: _changingStatus
                                            ? null
                                            : () => _cancelTrip(context),
                                        icon: const Icon(Icons.cancel_outlined),
                                        label: const Text('Cancel trip')),
                                  ]),
                            ],
                            if (trip.status == TripStatus.published)
                              PickupSharing(tripId: trip.id),
                            if (trip.canStart(now)) ...[
                              const SizedBox(height: driverSectionGap),
                              if (!vehicleApproved)
                                const TripNote(
                                    'The vehicle must be approved before you can start the trip.'),
                              FilledButton(
                                onPressed: _changingStatus || !vehicleApproved
                                    ? null
                                    : () => _confirmStatusChange(
                                          context,
                                          action: 'Start trip',
                                          confirmation: 'Confirm trip start',
                                          changeStatus: ref
                                              .read(tripRepositoryProvider)
                                              .start,
                                        ),
                                child: const Text('Start trip'),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              )),
    );
  }
}
