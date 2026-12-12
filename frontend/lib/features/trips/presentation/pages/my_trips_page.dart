import 'package:smartcar/features/home/presentation/widgets/app_drawer.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../vehicles/domain/vehicle.dart';
import '../../../vehicles/presentation/vehicle_provider.dart';
import '../../../vehicles/presentation/vehicle_theme.dart';
import '../../domain/entities/trip.dart';
import '../providers/trip_provider.dart';
import '../widgets/trip_publish_controls.dart';
import 'publish_trip_page.dart';
import 'trip_details_page.dart';

enum _TripFilter { upcoming, past, cancelled, allHistory }

class MyTripsPage extends ConsumerStatefulWidget {
  const MyTripsPage({
    super.key,
    this.isPreview = false,
    this.showHistory = false,
    this.onPublish,
    this.coordinateLabels,
  });

  final bool isPreview;
  final bool showHistory;
  final Future<void> Function(BuildContext context)? onPublish;
  final ({String? origin, String? destination}) Function(Trip trip)?
      coordinateLabels;

  @override
  ConsumerState<MyTripsPage> createState() => _MyTripsPageState();
}

class _MyTripsPageState extends ConsumerState<MyTripsPage> {
  late _TripFilter _filter =
      widget.showHistory ? _TripFilter.allHistory : _TripFilter.upcoming;

  List<Trip> _visibleTrips(List<Trip> trips, DateTime now) {
    final matching = trips
        .where((trip) => switch (_filter) {
              _TripFilter.upcoming =>
                trip.isUpcoming(now) || trip.status == TripStatus.inProgress,
              _TripFilter.past => trip.status == TripStatus.completed ||
                  (!widget.showHistory && trip.canStart(now)),
              _TripFilter.allHistory => trip.status == TripStatus.completed ||
                  trip.status == TripStatus.cancelled,
              _TripFilter.cancelled => trip.status == TripStatus.cancelled,
            })
        .toList();
    matching.sort((first, second) => _filter == _TripFilter.upcoming
        ? first.details.departureAt.compareTo(second.details.departureAt)
        : second.details.departureAt.compareTo(first.details.departureAt));
    return matching;
  }

  Future<void> _openPublication(BuildContext context) async {
    final onPublish = widget.onPublish;
    if (onPublish != null) {
      await onPublish(context);
    } else {
      await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) => PublishTripPage(isPreview: widget.isPreview),
      ));
    }
    if (!mounted) return;
    setState(() => _filter = _TripFilter.upcoming);
  }

  void _openDetails(BuildContext context, Trip trip,
      {TripDetailsAction? action}) {
    final coordinates = widget.coordinateLabels?.call(trip);
    final reduced = MediaQuery.disableAnimationsOf(context);
    Navigator.of(context).push(PageRouteBuilder<void>(
      transitionDuration:
          reduced ? Duration.zero : const Duration(milliseconds: 500),
      reverseTransitionDuration:
          reduced ? Duration.zero : const Duration(milliseconds: 250),
      pageBuilder: (context, animation, secondaryAnimation) => TripDetailsPage(
        trip: trip,
        initialAction: action,
        isPreview: widget.isPreview,
        originCoordinates: coordinates?.origin,
        destinationCoordinates: coordinates?.destination,
      ),
      transitionsBuilder: (context, animation, secondaryAnimation, child) =>
          FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: animation.drive(Tween(begin: .97, end: 1.0)),
          child: child,
        ),
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final trips = ref.watch(myTripsProvider);
    final vehicles =
        ref.watch(vehiclesProvider).valueOrNull ?? const <Vehicle>[];
    final vehicleNames = {
      for (final vehicle in vehicles) vehicle.id: vehicle.name
    };
    final now = DateTime.now();
    final count =
        trips.valueOrNull?.where((trip) => trip.isUpcoming(now)).length;
    return Theme(
      data: driverTheme(),
      child: Builder(
          builder: (context) => Scaffold(
                drawer: const AppDrawer(),
                backgroundColor: driverSurface,
                body: SafeArea(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Stack(children: [
                        const Positioned(
                            top: -70,
                            right: -70,
                            child: TripHalo(color: driverHighlight)),
                        const Positioned(
                            bottom: 30,
                            left: -80,
                            child: TripHalo(color: driverOutline)),
                        Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                    driverPageMargin,
                                    24,
                                    driverPageMargin,
                                    driverSectionGap),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(children: [
                                        SizedBox(
                                          width: 44,
                                          child: Navigator.canPop(context)
                                              ? TripCircleButton(
                                                  tooltip: 'Back',
                                                  onPressed: () =>
                                                      Navigator.maybePop(
                                                          context),
                                                  child: const Icon(
                                                      Icons.chevron_left),
                                                )
                                              : null,
                                        ),
                                        Expanded(
                                            child: Center(
                                                child: DriverSectionHeader(
                                          widget.showHistory
                                              ? 'History'
                                              : 'My trips',
                                        ))),
                                        const SizedBox(
                                            width: 44, child: DrawerButton()),
                                      ]),
                                      if (!widget.showHistory && count != null)
                                        Align(
                                            alignment: Alignment.centerRight,
                                            child: TripPill('$count upcoming')),
                                      if (widget.isPreview) ...[
                                        const SizedBox(height: 4),
                                        const TripNote('Local preview'),
                                      ],
                                      const SizedBox(height: 14),
                                      _TripsTabs(
                                        history: widget.showHistory,
                                        selected: _filter,
                                        onSelected: (next) =>
                                            setState(() => _filter = next),
                                      ),
                                    ]),
                              ),
                              Expanded(
                                child: AnimatedSwitcher(
                                  duration:
                                      MediaQuery.disableAnimationsOf(context)
                                          ? Duration.zero
                                          : const Duration(milliseconds: 220),
                                  child: trips.when(
                                    loading: () => const Center(
                                      key: ValueKey('loading'),
                                      child: CircularProgressIndicator(),
                                    ),
                                    error: (error, stackTrace) => Center(
                                      key: const ValueKey('error'),
                                      child: TextButton(
                                        onPressed: () =>
                                            ref.invalidate(myTripsProvider),
                                        child: const Text(
                                            'Could not load trips. Try again.'),
                                      ),
                                    ),
                                    data: (allTrips) {
                                      final visible =
                                          _visibleTrips(allTrips, now);
                                      return ListView.separated(
                                        key: ValueKey(_filter),
                                        padding: const EdgeInsets.fromLTRB(
                                            driverPageMargin,
                                            0,
                                            driverPageMargin,
                                            driverSectionGap),
                                        itemCount: visible.isEmpty
                                            ? 1
                                            : visible.length,
                                        separatorBuilder: (context, index) =>
                                            const SizedBox(height: 10),
                                        itemBuilder: (context, index) {
                                          if (visible.isEmpty) {
                                            return const DriverCard(
                                              child: _TripsEmpty(),
                                            );
                                          }
                                          final trip = visible[index];
                                          return TweenAnimationBuilder<double>(
                                            key: ValueKey(trip.id),
                                            tween: Tween(begin: 0, end: 1),
                                            duration:
                                                MediaQuery.disableAnimationsOf(
                                                        context)
                                                    ? Duration.zero
                                                    : Duration(
                                                        milliseconds: 700 +
                                                            math.min(index, 5) *
                                                                80),
                                            curve: Curves.easeOutCubic,
                                            child: _TripCard(
                                              history: widget.showHistory,
                                              onEdit: !widget.showHistory &&
                                                      trip.isUpcoming(now)
                                                  ? () => _openDetails(
                                                      context, trip,
                                                      action: TripDetailsAction
                                                          .edit)
                                                  : null,
                                              onCancel: !widget.showHistory &&
                                                      trip.isUpcoming(now)
                                                  ? () => _openDetails(
                                                      context, trip,
                                                      action: TripDetailsAction
                                                          .cancel)
                                                  : null,
                                              trip: trip,
                                              date: tripDateLabel(
                                                  trip.details.departureAt),
                                              status:
                                                  tripStatusLabel(trip, now),
                                              vehicle: vehicleNames[
                                                      trip.details.vehicleId] ??
                                                  'Vehicle unavailable',
                                              onTap: () =>
                                                  _openDetails(context, trip),
                                            ),
                                            builder: (_, value, child) =>
                                                Opacity(
                                              opacity: value,
                                              child: Transform.translate(
                                                  offset: Offset(
                                                      0, 16 * (1 - value)),
                                                  child: child),
                                            ),
                                          );
                                        },
                                      );
                                    },
                                  ),
                                ),
                              ),
                              if (!widget.showHistory &&
                                  widget.onPublish != null)
                                Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                      driverPageMargin,
                                      4,
                                      driverPageMargin,
                                      driverSectionGap),
                                  child: TripPress(
                                    child: FilledButton(
                                      onPressed: () =>
                                          _openPublication(context),
                                      child: const Text('Publish a trip'),
                                    ),
                                  ),
                                ),
                            ]),
                      ]),
                    ),
                  ),
                ),
              )),
    );
  }
}

class _TripsTabs extends StatelessWidget {
  const _TripsTabs(
      {required this.history,
      required this.selected,
      required this.onSelected});

  final bool history;

  final _TripFilter selected;
  final ValueChanged<_TripFilter> onSelected;

  @override
  Widget build(BuildContext context) {
    final tabs = history
        ? [
            (_TripFilter.allHistory, 'Tous'),
            (_TripFilter.past, 'Completed'),
            (_TripFilter.cancelled, 'Cancelled')
          ]
        : [
            (_TripFilter.upcoming, 'Upcoming'),
            (_TripFilter.past, 'Past'),
            (_TripFilter.cancelled, 'Cancelled')
          ];
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(999),
        color: driverSurface,
        border: Border.all(color: driverOutline),
      ),
      child: Stack(children: [
        Positioned.fill(
          child: AnimatedAlign(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 400),
            curve: Curves.easeOutCubic,
            alignment: Alignment(
                tabs.indexWhere((tab) => tab.$1 == selected).toDouble() - 1, 0),
            child: FractionallySizedBox(
              widthFactor: 1 / 3,
              heightFactor: 1,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: driverAccent,
                  borderRadius: BorderRadius.circular(999),
                ),
              ),
            ),
          ),
        ),
        Row(children: [
          for (final (filter, label) in tabs)
            Expanded(
              child: Semantics(
                selected: selected == filter,
                button: true,
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => onSelected(filter),
                  child: Padding(
                    padding:
                        const EdgeInsets.symmetric(vertical: 8, horizontal: 3),
                    child: Text(
                      label,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color:
                              selected == filter ? driverOnAccent : driverText,
                          fontSize: 12,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      ]),
    );
  }
}

class _TripsEmpty extends StatelessWidget {
  const _TripsEmpty();

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(children: [
          const DriverIconTile(Icons.event_busy_outlined, size: 48),
          const SizedBox(height: 12),
          Text('Rien ici',
              style: Theme.of(context)
                  .textTheme
                  .displaySmall
                  ?.copyWith(fontSize: 30)),
          const TripNote('No trips in this category'),
        ]),
      );
}

class _TripCard extends StatelessWidget {
  const _TripCard({
    required this.history,
    this.onEdit,
    this.onCancel,
    required this.trip,
    required this.date,
    required this.status,
    required this.vehicle,
    required this.onTap,
  });

  final bool history;
  final VoidCallback? onEdit;
  final VoidCallback? onCancel;
  final Trip trip;
  final String date;
  final String status;
  final String vehicle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => DriverCard(
        onTap: onTap,
        padding: 12,
        child: history
            ? Row(
                children: [
                  const DriverIconTile(Icons.event_outlined, size: 34),
                  const SizedBox(width: 8),
                  Expanded(
                      child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(trip.details.origin,
                          style: Theme.of(context).textTheme.titleMedium),
                      Text(trip.details.destination,
                          style: Theme.of(context).textTheme.bodyMedium),
                      TripNote(date),
                    ],
                  )),
                  const SizedBox(width: 6),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      color: trip.status == TripStatus.cancelled
                          ? Theme.of(context).colorScheme.errorContainer
                          : driverHighlight,
                    ),
                    child: TripPill(status),
                  ),
                ],
              )
            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const DriverIconTile(Icons.alt_route_rounded, size: 34),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(trip.details.origin,
                          style: Theme.of(context).textTheme.labelLarge),
                      Text(trip.details.destination,
                          style: Theme.of(context).textTheme.bodyMedium),
                      TripNote(vehicle),
                    ],
                  )),
                  TripPill(status),
                ]),
                const SizedBox(height: 6),
                Wrap(spacing: 10, runSpacing: 4, children: [
                  _TripMeta(Icons.event_outlined, date.split(' · ').first),
                  if (date.contains(' · '))
                    _TripMeta(Icons.schedule_outlined, date.split(' · ').last),
                  _TripMeta(
                      Icons.event_seat_outlined,
                      trip.availableSeats == null
                          ? '${trip.details.seats} seats offered'
                          : '${trip.availableSeats} seats available'),
                  TripNote(tripContributionLabel(trip)),
                ]),
                if (onEdit != null && onCancel != null) ...[
                  const SizedBox(height: 8),
                  Row(children: [
                    Expanded(
                        child: OutlinedButton(
                            onPressed: onEdit, child: const Text('Edit'))),
                    const SizedBox(width: 8),
                    Expanded(
                        child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: driverError,
                        side: const BorderSide(color: driverError),
                      ),
                      onPressed: onCancel,
                      child: const Text('Cancel'),
                    )),
                  ]),
                ],
              ]),
      );
}

class _TripMeta extends StatelessWidget {
  const _TripMeta(this.icon, this.label);
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: driverAccent),
          const SizedBox(width: 4),
          Flexible(child: TripNote(label)),
        ],
      );
}
