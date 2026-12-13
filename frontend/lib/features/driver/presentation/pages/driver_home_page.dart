import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../ride_requests/ride_requests.dart';
import '../../../trips/domain/entities/trip.dart';
import '../../../trips/presentation/pages/my_trips_page.dart';
import '../../../trips/presentation/pages/publish_trip_page.dart';
import '../../../trips/presentation/pages/trip_details_page.dart';
import '../../../trips/presentation/providers/trip_provider.dart';
import '../../../vehicles/presentation/vehicle_provider.dart';
import '../../../vehicles/presentation/vehicles_page.dart';
import '../../data/driver_reservation_repository.dart';
import 'driver_dashboard_page.dart';
import 'driver_reservation_requests_page.dart';

/// Composes the Driver routes within the repository scope supplied by the host.
class DriverHomePage extends ConsumerWidget {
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

  Future<void> _openPublication(BuildContext context) =>
      Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => PublishTripPage(isPreview: isPreview),
      ));

  void _openTrips(BuildContext context, {bool showHistory = false}) {
    Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (_) => MyTripsPage(
        isPreview: isPreview,
        showHistory: showHistory,
        onPublish: _openPublication,
      ),
    ));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tripState = ref.watch(myTripsProvider);
    final overview = ref.watch(_driverTripOverviewProvider);
    final featured = overview.featured;

    final vehicles = isPreview ? null : ref.watch(vehiclesProvider);
    final requests = reservationRepository;
    return DriverDashboardPage(
      passengerRideRequests: isPreview ? null : const DriverRideRequests(),
      onRequests: isPreview && requests == null
          ? null
          : () async {
              await Navigator.of(context).push<void>(MaterialPageRoute(
                builder: (_) => DriverReservationRequestsPage(
                  repository: requests,
                  isPreview:
                      isPreview || requests is DemoDriverReservationRepository,
                ),
              ));
              if (context.mounted) ref.invalidate(myTripsProvider);
            },
      driverName: driverName?.trim().isNotEmpty == true
          ? driverName!.trim()
          : 'Driver',
      driverPhotoUrl: driverPhotoUrl,
      showLocalData: isPreview,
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
                    isPreview: isPreview,
                    backTooltip: 'Back to dashboard'),
              )),
      onPublish: () => _openPublication(context),
      onTrips: () => _openTrips(context),
      onHistory: () => _openTrips(context, showHistory: true),
      onVehicles: () => Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => VehiclesPage(isDemo: isPreview),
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
