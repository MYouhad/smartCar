import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../notifications/presentation/providers/notifications_provider.dart';
import '../../../ride_requests/ride_requests.dart';
import '../../../trips/domain/entities/trip.dart';
import '../../../trips/presentation/pages/my_trips_page.dart';
import '../../../trips/presentation/pages/publish_trip_page.dart';
import '../../../trips/presentation/pages/trip_details_page.dart';
import '../../../trips/presentation/providers/trip_provider.dart';
import '../../../vehicles/presentation/vehicle_provider.dart';
import '../../../vehicles/presentation/vehicles_page.dart';
import '../../data/driver_reservation_repository.dart';
import '../widgets/driver_confirmed_ride_banner.dart';
import 'driver_confirmed_ride_page.dart';
import 'driver_dashboard_page.dart';
import 'driver_reservation_requests_page.dart';

/// Composes the Driver routes within the repository scope supplied by the host.
class DriverHomePage extends ConsumerStatefulWidget {
  const DriverHomePage(
      {super.key,
      this.isPreview = false,
      this.driverName,
      this.driverPhotoUrl,
      this.reservationRepository});

  final bool isPreview;
  final String? driverName;
  final String? driverPhotoUrl;
  final DriverReservationRepository? reservationRepository;

  @override
  ConsumerState<DriverHomePage> createState() => _DriverHomePageState();
}

class _DriverHomePageState extends ConsumerState<DriverHomePage> {
  List<Map<String, dynamic>> _confirmed = const [];
  Set<String>? _knownConfirmedIds;
  final Set<String> _autoOpenedIds = {};
  Timer? _pollTimer;
  AppLifecycleListener? _lifecycle;
  bool _isCurrentRoute = true;
  bool _checkingConfirmed = false;

  bool get _supportsLiveConfirmed =>
      !widget.isPreview &&
      widget.reservationRepository is ApiDriverReservationRepository;

  @override
  void initState() {
    super.initState();
    if (_supportsLiveConfirmed) {
      unawaited(_checkConfirmed(initial: true));
      _lifecycle = AppLifecycleListener(
        onResume: () {
          if (_isCurrentRoute) unawaited(_checkConfirmed());
        },
      );
      _pollTimer = Timer.periodic(const Duration(seconds: 8), (_) {
        if (_isCurrentRoute) unawaited(_checkConfirmed());
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final wasCurrent = _isCurrentRoute;
    _isCurrentRoute = ModalRoute.isCurrentOf(context) ?? true;
    if (!wasCurrent && _isCurrentRoute && _supportsLiveConfirmed) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) unawaited(_checkConfirmed());
      });
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }

  Future<void> _checkConfirmed({
    bool initial = false,
    String? forceOpenReservationId,
  }) async {
    final repo = widget.reservationRepository;
    if (!_supportsLiveConfirmed ||
        repo is! ApiDriverReservationRepository ||
        _checkingConfirmed) {
      return;
    }
    _checkingConfirmed = true;
    try {
      final rows = await repo.listConfirmed();
      if (!mounted) return;
      final ids = rows
          .map((row) => row['id']?.toString())
          .whereType<String>()
          .toSet();
      final previous = _knownConfirmedIds;
      // Keep unseen confirmations pending while another route covers the dashboard.
      if (_isCurrentRoute || previous == null) _knownConfirmedIds = ids;

      Map<String, dynamic>? newlyConfirmed;
      if (forceOpenReservationId != null) {
        newlyConfirmed = rows
            .where((row) => row['id']?.toString() == forceOpenReservationId)
            .firstOrNull;
      }
      newlyConfirmed ??= (!initial && previous != null)
          ? rows.where((row) {
              final id = row['id']?.toString();
              return id != null &&
                  !previous.contains(id) &&
                  !_autoOpenedIds.contains(id);
            }).firstOrNull
          : null;

      setState(() => _confirmed = rows);

      if (newlyConfirmed != null) {
        ref.invalidate(myTripsProvider);
        if (_isCurrentRoute && mounted) {
          final id = newlyConfirmed['id'].toString();
          if (_autoOpenedIds.add(id)) {
            await _openConfirmedRide(newlyConfirmed);
          }
        }
      } else if (forceOpenReservationId != null) {
        ref.invalidate(myTripsProvider);
      }
    } catch (_) {
      // Background confirmed polling is non-fatal when offline or unavailable.
    } finally {
      _checkingConfirmed = false;
    }
  }

  Future<void> _openConfirmedRide(Map<String, dynamic> reservation) async {
    final repo = widget.reservationRepository;
    final id = reservation['id']?.toString();
    if (id == null || !mounted) return;
    _autoOpenedIds.add(id);
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => DriverConfirmedRidePage(
          reservationId: id,
          initialReservation: reservation,
          repository: repo is ApiDriverReservationRepository ? repo : null,
          isPreview: widget.isPreview,
        ),
      ),
    );
    if (mounted && _supportsLiveConfirmed) {
      ref.invalidate(myTripsProvider);
      unawaited(_checkConfirmed());
    }
  }

  Future<void> _openPublication(BuildContext context) =>
      Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => PublishTripPage(isPreview: widget.isPreview),
      ));

  void _openTrips(BuildContext context, {bool showHistory = false}) {
    Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => MyTripsPage(
        isPreview: widget.isPreview,
        showHistory: showHistory,
        onPublish: _openPublication,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    if (_supportsLiveConfirmed) {
      ref.listen<({String notificationId, String? reservationId})?>(
        confirmedRideSignalProvider,
        (previous, next) {
          if (next != null) {
            unawaited(_checkConfirmed(
              forceOpenReservationId: next.reservationId,
            ));
          }
        },
      );
    }

    final tripState = ref.watch(myTripsProvider);
    final overview = ref.watch(_driverTripOverviewProvider);
    final featured = overview.featured;

    final vehicles = widget.isPreview ? null : ref.watch(vehiclesProvider);
    final requests = widget.reservationRepository;
    return DriverDashboardPage(
      confirmedRideSection: _confirmed.isEmpty
          ? null
          : DriverConfirmedRideBanner(
              reservation: _confirmed.first,
              totalConfirmed: _confirmed.length,
              onTap: () => _openConfirmedRide(_confirmed.first),
            ),
      passengerRideRequests: widget.isPreview ? null : const DriverRideRequests(),
      onRequests: widget.isPreview && requests == null
          ? null
          : () async {
              await Navigator.of(context).push<void>(MaterialPageRoute(
                builder: (_) => DriverReservationRequestsPage(
                  repository: requests,
                  isPreview:
                      widget.isPreview || requests is DemoDriverReservationRepository,
                ),
              ));
              if (context.mounted) {
                ref.invalidate(myTripsProvider);
                if (_supportsLiveConfirmed) unawaited(_checkConfirmed());
              }
            },
      driverName: widget.driverName?.trim().isNotEmpty == true
          ? widget.driverName!.trim()
          : 'Driver',
      driverPhotoUrl: widget.driverPhotoUrl,
      showLocalData: widget.isPreview,
      vehicleCount: vehicles?.valueOrNull?.length,
      vehiclesLoading: vehicles?.isLoading == true && !vehicles!.hasValue,
      onRetryVehicles: vehicles?.hasError == true && !vehicles!.hasValue
          ? () => ref.invalidate(vehiclesProvider)
          : null,
      tripsLoading: tripState.isLoading && !tripState.hasValue,
      onRetryTrips: tripState.hasError && !tripState.hasValue
          ? () => ref.invalidate(myTripsProvider)
          : null,
      tripOverview: overview,
      onTripDetails: featured == null
          ? null
          : () => Navigator.of(context).push<void>(MaterialPageRoute(
                builder: (_) => TripDetailsPage(
                    trip: featured,
                    isPreview: widget.isPreview,
                    backTooltip: 'Back to dashboard'),
              )),
      onPublish: () => _openPublication(context),
      onTrips: () => _openTrips(context),
      onHistory: () => _openTrips(context, showHistory: true),
      onVehicles: () => Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => VehiclesPage(isDemo: widget.isPreview),
      )),
    );
  }
}

final _driverTripOverviewProvider = Provider.autoDispose((ref) {
  final trips = ref.watch(myTripsProvider).valueOrNull ?? const <Trip>[];
  final now = DateTime.now();
  final upcoming = trips.where((trip) => trip.isUpcoming(now)).toList()
    ..sort((first, second) =>
        first.details.departureAt.compareTo(second.details.departureAt));
  final nextTrip = upcoming.firstOrNull;
  if (nextTrip != null) {
    final timer =
        Timer(nextTrip.details.departureAt.difference(now), ref.invalidateSelf);
    ref.onDispose(timer.cancel);
  }
  final inProgress =
      trips.where((trip) => trip.status == TripStatus.inProgress);
  final ready = trips.where((trip) => trip.canStart(now)).toList()
    ..sort((first, second) =>
        second.details.departureAt.compareTo(first.details.departureAt));
  return (
    featured: inProgress.firstOrNull ?? ready.firstOrNull ?? nextTrip,
    nextDeparture: nextTrip?.details.departureAt,
    upcoming: upcoming.length,
    inProgress: inProgress.length,
    completed:
        trips.where((trip) => trip.status == TripStatus.completed).length,
  );
});
