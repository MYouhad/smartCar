import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../shared/widgets/smartcar_logo.dart';
import '../../../trips/domain/entities/trip.dart';
import '../../../trips/presentation/pages/trip_details_page.dart';
import '../../../vehicles/presentation/vehicle_theme.dart';
import '../widgets/driver_avatar.dart';

/// An isolated Driver screen. Callbacks can be wired by the host when ready.
class DriverDashboardPage extends StatefulWidget {
  const DriverDashboardPage({
    super.key,
    this.onPublish,
    this.onTripDetails,
    this.onProfile,
    this.onTrips,
    this.onHistory,
    this.onVehicles,
    this.onRequests,
    this.tripOverview,
    this.confirmedRideSection,
    this.passengerRideRequests,
    this.showLocalData = false,
    this.vehicleCount,
    this.vehiclesLoading = false,
    this.onRetryVehicles,
    this.tripsLoading = false,
    this.onRetryTrips,
    this.driverName = _demoDriverName,
    this.driverPhotoUrl,
    this.firstRiderPhotoUrl,
    this.secondRiderPhotoUrl,
  });

  final VoidCallback? onPublish;
  final VoidCallback? onTripDetails;
  final VoidCallback? onProfile;
  final VoidCallback? onTrips;
  final VoidCallback? onHistory;
  final VoidCallback? onVehicles;
  final VoidCallback? onRequests;
  final bool showLocalData;
  final int? vehicleCount;
  final bool vehiclesLoading;
  final VoidCallback? onRetryVehicles;
  final bool tripsLoading;
  final VoidCallback? onRetryTrips;
  final ({
    Trip? featured,
    DateTime? nextDeparture,
    int upcoming,
    int inProgress,
    int completed
  })? tripOverview;
  final Widget? confirmedRideSection;
  final Widget? passengerRideRequests;
  static const _demoDriverName = 'Yassine';

  final String driverName;
  final String? driverPhotoUrl;
  final String? firstRiderPhotoUrl;
  final String? secondRiderPhotoUrl;

  @override
  State<DriverDashboardPage> createState() => _DriverDashboardPageState();
}

class _DriverDashboardPageState extends State<DriverDashboardPage>
    with TickerProviderStateMixin {
  // Prototype fixtures. Replace these with the Driver API response.
  static const _origin = 'Marrakech Train Station';
  static const _destination = 'Campus';
  static const _fare = 15;
  static const _availableSeats = 2;
  static const _metrics = [
    ('Trips', 12.0),
    ('Passengers', 31.0),
    ('Rating', 4.8)
  ];

  late final DateTime _demoCountdownEnd;
  late final Timer _timer;
  final _clock = ValueNotifier(DateTime.now());
  final _scrollController = ScrollController();

  late final _entrance = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1180),
  );

  bool? _reduceMotion;

  @override
  void initState() {
    super.initState();
    _demoCountdownEnd = _clock.value.add(const Duration(hours: 2, minutes: 14));
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      _clock.value = DateTime.now();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion == reduceMotion) return;
    _reduceMotion = reduceMotion;
    if (reduceMotion) {
      _entrance.value = 1;
    } else {
      _entrance.forward();
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    _clock.dispose();
    _scrollController.dispose();
    _entrance.dispose();
    super.dispose();
  }

  Widget _reveal(int index, Widget child) {
    final start = index * 80 / 1180;
    final progress = _entrance.drive(
      CurveTween(
          curve:
              Interval(start, start + 700 / 1180, curve: Curves.easeOutCubic)),
    );
    return FadeTransition(
      opacity: progress,
      child: SlideTransition(
        position: progress
            .drive(Tween(begin: const Offset(0, .15), end: Offset.zero)),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = driverTheme();
    final display = theme.textTheme.displayLarge!;
    return Theme(
      data: theme,
      child: Scaffold(
        backgroundColor: driverSurface,
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Stack(
              fit: StackFit.expand,
              children: [
                const Positioned.fill(
                    child: DecoratedBox(
                        decoration:
                            BoxDecoration(gradient: driverCanvasGradient))),
                SafeArea(
                  child: Builder(builder: (context) {
                    final text = Theme.of(context).textTheme;
                    final overview = widget.tripOverview;
                    final featured = overview?.featured;
                    final details = featured?.details;
                    final availableSeats = featured?.availableSeats;
                    final seatsLabel = switch ((availableSeats, details)) {
                      (final int seats, _) =>
                        '$seats seat${seats == 1 ? '' : 's'} available',
                      (_, final details?) =>
                        '${details.seats} seat${details.seats == 1 ? '' : 's'} offered',
                      _ => '$_availableSeats seats available',
                    };
                    final contribution = details?.contributionDh;
                    final price = overview == null
                        ? '$_fare DH / seat'
                        : (contribution == null || contribution == 0
                            ? 'Free'
                            : '$contribution DH / seat');
                    final metrics = overview == null
                        ? _metrics
                        : [
                            ('Upcoming', overview.upcoming.toDouble()),
                            ('In progress', overview.inProgress.toDouble()),
                            ('Completed', overview.completed.toDouble()),
                          ];
                    return Stack(
                      children: [
                        SingleChildScrollView(
                          controller: _scrollController,
                          padding: const EdgeInsets.fromLTRB(
                              driverPageMargin, 16, driverPageMargin, 90),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Align(
                                alignment: Alignment.centerLeft,
                                child: SmartCarLogo(
                                    variant: SmartCarLogoVariant.horizontal,
                                    symbolSize: 29,
                                    wordmarkFontSize: 22),
                              ),
                              const SizedBox(height: 12),
                              if (!widget.tripsLoading &&
                                  widget.onRetryTrips == null)
                                _reveal(
                                    4,
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        for (final (index, (label, value))
                                            in metrics.indexed)
                                          Expanded(
                                            child: Padding(
                                              padding: EdgeInsets.only(
                                                  right: index ==
                                                          metrics.length - 1
                                                      ? 0
                                                      : 8),
                                              child: _Metric(
                                                  label: label,
                                                  value: value,
                                                  onTap: switch (label) {
                                                    'Upcoming' =>
                                                      widget.onTrips,
                                                    'In progress'
                                                        when featured?.status ==
                                                            TripStatus
                                                                .inProgress =>
                                                      widget.onTripDetails,
                                                    'In progress' =>
                                                      widget.onTrips,
                                                    'Completed' =>
                                                      widget.onHistory,
                                                    _ => null,
                                                  },
                                                  animate: !(_reduceMotion ??
                                                      false)),
                                            ),
                                          ),
                                      ],
                                    )),
                              const SizedBox(height: 12),
                              if (widget.tripsLoading)
                                const DriverCard(
                                    child: Center(
                                        child: CircularProgressIndicator(
                                  semanticsLabel: 'Loading trips',
                                )))
                              else if (widget.onRetryTrips != null)
                                DriverCard(
                                  child: Column(children: [
                                    const Text('Could not load your trips.'),
                                    TextButton(
                                        onPressed: widget.onRetryTrips,
                                        child: const Text('Try again')),
                                  ]),
                                )
                              else if (overview == null ||
                                  featured != null) ...[
                                _reveal(
                                    3,
                                    DriverCard(
                                      padding: 12,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          _reveal(
                                              2,
                                              ValueListenableBuilder<DateTime>(
                                                valueListenable: _clock,
                                                builder: (_, now, child) {
                                                  if (featured != null &&
                                                      !featured
                                                          .isUpcoming(now)) {
                                                    final next =
                                                        overview?.nextDeparture;
                                                    return Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Text(
                                                            tripStatusLabel(
                                                                featured, now),
                                                            style: display
                                                                .copyWith(
                                                                    fontSize:
                                                                        22)),
                                                        if (next != null &&
                                                            next.isAfter(now))
                                                          Text(
                                                              'Next departure in ${_countdownLabel(next, now)}',
                                                              style: text
                                                                  .bodyMedium),
                                                      ],
                                                    );
                                                  }
                                                  final departure =
                                                      overview?.nextDeparture ??
                                                          _demoCountdownEnd;
                                                  return Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                          'Your next departure in',
                                                          style:
                                                              text.bodyMedium),
                                                      FittedBox(
                                                        fit: BoxFit.scaleDown,
                                                        alignment: Alignment
                                                            .centerLeft,
                                                        child: Text(
                                                          _countdownLabel(
                                                              departure, now),
                                                          style:
                                                              display.copyWith(
                                                                  fontSize: 22),
                                                        ),
                                                      ),
                                                    ],
                                                  );
                                                },
                                              )),
                                          const Divider(height: 14),
                                          Wrap(
                                            alignment:
                                                WrapAlignment.spaceBetween,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            spacing: 8,
                                            runSpacing: 6,
                                            children: [
                                              _Pill(details == null
                                                  ? 'Tomorrow · 08:00'
                                                  : tripDateLabel(
                                                      details.departureAt)),
                                              Text(price,
                                                  style: text.titleSmall
                                                      ?.copyWith(
                                                          fontWeight:
                                                              FontWeight.w800)),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          if (details?.estimatedTotalCostDh !=
                                              null) ...[
                                            Text(
                                                'Estimated trip cost · ${details!.estimatedTotalCostDh!.toStringAsFixed(2)} DH'),
                                            Text(
                                                '${details.confirmedPassengerCount} confirmed passengers · ${details.totalOccupants} occupants including you'),
                                            if (details
                                                .pricingHistory.isNotEmpty)
                                              Text(
                                                'Latest adjustment · ${details.pricingHistory.last['reason']} · ${details.pricingHistory.last['previousContributionDh'] == null ? 'initial estimate' : '${((details.pricingHistory.last['previousContributionDh'] as num).toDouble()).toStringAsFixed(2)} → ${((details.pricingHistory.last['contributionDh'] as num).toDouble()).toStringAsFixed(2)} DH / person'}',
                                                style: text.bodySmall,
                                              ),
                                            const SizedBox(height: 8),
                                          ],
                                          Row(
                                            children: [
                                              const DriverIconTile(
                                                  Icons.alt_route_rounded),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                        details?.origin ??
                                                            _origin,
                                                        style:
                                                            text.titleMedium),
                                                    Text(
                                                        details?.destination ??
                                                            _destination,
                                                        style: text.bodyMedium),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          Wrap(
                                            alignment:
                                                WrapAlignment.spaceBetween,
                                            crossAxisAlignment:
                                                WrapCrossAlignment.center,
                                            spacing: 10,
                                            runSpacing: 6,
                                            children: [
                                              if (overview == null)
                                                SizedBox(
                                                  width: 62,
                                                  height: 36,
                                                  child: Stack(children: [
                                                    DriverAvatar('S',
                                                        photoUrl: widget
                                                            .firstRiderPhotoUrl,
                                                        background:
                                                            driverOutline),
                                                    Positioned(
                                                        left: 26,
                                                        child: DriverAvatar('O',
                                                            photoUrl: widget
                                                                .secondRiderPhotoUrl)),
                                                  ]),
                                                ),
                                              Text(seatsLabel,
                                                  style: text.bodySmall),
                                              if (widget.onTripDetails
                                                  case final openDetails?)
                                                FilledButton(
                                                  style: FilledButton.styleFrom(
                                                      backgroundColor:
                                                          driverAccent,
                                                      foregroundColor:
                                                          driverOnAccent),
                                                  onPressed: openDetails,
                                                  child:
                                                      const Text('View trip'),
                                                ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    )),
                              ] else
                                const DriverCard(
                                    child: Text(
                                        'No ready, upcoming, or active trips yet')),
                              const SizedBox(height: driverSectionGap),
                              if (widget.vehicleCount case final count?) ...[
                                const SizedBox(height: driverSectionGap),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: InkWell(
                                    onTap: widget.onVehicles,
                                    borderRadius: BorderRadius.circular(16),
                                    child: _Pill(count == 1
                                        ? '1 vehicle'
                                        : '$count vehicles'),
                                  ),
                                ),
                              ] else if (widget.vehiclesLoading) ...[
                                const SizedBox(height: driverSectionGap),
                                const Text('Loading vehicles…'),
                              ] else if (widget.onRetryVehicles != null)
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: TextButton(
                                    onPressed: widget.onRetryVehicles,
                                    child: const Text(
                                        'Vehicles unavailable · Try again'),
                                  ),
                                ),
                              if (widget.confirmedRideSection != null) ...[
                                const SizedBox(height: 14),
                                widget.confirmedRideSection!,
                              ],
                              if (widget.passengerRideRequests != null) ...[
                                const SizedBox(height: 14),
                                widget.passengerRideRequests!,
                              ],
                              if (widget.onVehicles != null ||
                                  widget.onPublish != null ||
                                  widget.onTrips != null ||
                                  widget.onRequests != null) ...[
                                const SizedBox(height: 14),
                                Text('Quick access', style: text.titleMedium),
                                const SizedBox(height: 8),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (final (label, icon, action) in [
                                      (
                                        'My vehicles',
                                        Icons.directions_car_outlined,
                                        widget.onVehicles
                                      ),
                                      (
                                        'Publish',
                                        Icons.send_outlined,
                                        widget.onPublish
                                      ),
                                      (
                                        'My trips',
                                        Icons.calendar_month_outlined,
                                        widget.onTrips
                                      ),
                                      (
                                        'Received requests',
                                        Icons.inbox_outlined,
                                        widget.onRequests
                                      ),
                                    ])
                                      if (action != null)
                                        Expanded(
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 3),
                                            child: DriverCard(
                                              padding: 6,
                                              onTap: action,
                                              child: Column(
                                                children: [
                                                  Icon(icon,
                                                      color: driverAccent,
                                                      size: 22),
                                                  const SizedBox(height: 6),
                                                  Text(label,
                                                      textAlign:
                                                          TextAlign.center,
                                                      style: text.labelSmall),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ),
                                  ],
                                ),
                              ],
                              if (overview == null || widget.showLocalData) ...[
                                const SizedBox(height: 24),
                                _reveal(
                                    5,
                                    Text(
                                        overview == null
                                            ? 'Demo data'
                                            : 'Local data · this session only',
                                        style: text.bodySmall)),
                              ],
                            ],
                          ),
                        ),
                        Positioned(
                          left: 12,
                          right: 12,
                          bottom: 14,
                          child: _BottomBar(
                              onHome: () => _scrollController.animateTo(0,
                                  duration: const Duration(milliseconds: 250),
                                  curve: Curves.easeOut),
                              onPublish: widget.onPublish,
                              onProfile: widget.onProfile,
                              onTrips: widget.onTrips,
                              onVehicles: widget.onVehicles,
                              onRequests: widget.onRequests),
                        ),
                      ],
                    );
                  }),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _countdownLabel(DateTime departure, DateTime now) {
  final remaining = departure.difference(now);
  final duration = remaining.isNegative ? Duration.zero : remaining;
  final minutes = (duration.inMinutes % 60).toString().padLeft(2, '0');
  final seconds = (duration.inSeconds % 60).toString().padLeft(2, '0');
  return '${duration.inHours}:$minutes:$seconds';
}

class _Metric extends StatelessWidget {
  const _Metric(
      {required this.label,
      required this.value,
      required this.animate,
      this.onTap});

  final String label;
  final double value;
  final bool animate;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return DriverCard(
      padding: 8,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            switch (label) {
              'Upcoming' => Icons.calendar_today_outlined,
              'In progress' => Icons.alt_route_rounded,
              'Completed' => Icons.task_alt_rounded,
              'Rating' => Icons.star_outline,
              _ => Icons.directions_car_outlined,
            },
            color: driverAccent,
            size: 16,
          ),
          const SizedBox(height: 2),
          TweenAnimationBuilder<double>(
            tween: Tween(begin: animate ? 0 : value, end: value),
            duration: Duration(milliseconds: animate ? 1300 : 0),
            curve: Curves.easeOutCubic,
            builder: (_, current, child) => Text(
              current.toStringAsFixed(label == 'Rating' ? 1 : 0),
              style: text.headlineSmall
                  ?.copyWith(fontSize: 20, fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 3),
          Text(label, style: text.labelMedium),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          border: Border.all(color: driverHighlight),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
                child: Text(label,
                    style: Theme.of(context)
                        .textTheme
                        .labelSmall
                        ?.copyWith(fontWeight: FontWeight.w600))),
          ],
        ),
      );
}

class _BottomBar extends StatelessWidget {
  final VoidCallback onHome;
  const _BottomBar(
      {required this.onHome,
      this.onPublish,
      this.onProfile,
      this.onTrips,
      this.onVehicles,
      this.onRequests});

  final VoidCallback? onPublish;
  final VoidCallback? onProfile;
  final VoidCallback? onTrips;
  final VoidCallback? onVehicles;
  final VoidCallback? onRequests;

  @override
  Widget build(BuildContext context) => Material(
        color: driverSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 3,
        shadowColor: driverAccent.withValues(alpha: .16),
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: driverOutline),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Row(
            children: [
              _BarItem(
                  icon: Icons.home_rounded,
                  label: 'Home',
                  onTap: onHome,
                  selected: true),
              _BarItem(
                  icon: Icons.alt_route_outlined,
                  label: 'Trips',
                  onTap: onTrips),
              Expanded(
                child: Center(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: onPublish == null ? null : driverActionGradient,
                      color: onPublish == null ? driverHighlight : null,
                      shape: BoxShape.circle,
                    ),
                    child: IconButton(
                      onPressed: onPublish,
                      tooltip: 'Publish a trip',
                      color: driverOnAccent,
                      disabledColor: driverText.withValues(alpha: .55),
                      icon: const Icon(Icons.add_rounded),
                    ),
                  ),
                ),
              ),
              if (onRequests != null)
                _BarItem(
                    icon: Icons.inbox_outlined,
                    label: 'Demandes',
                    onTap: onRequests)
              else
                const Spacer(),
              _BarItem(
                icon: onVehicles == null
                    ? Icons.person_outline
                    : Icons.directions_car_outlined,
                label: onVehicles == null ? 'Profile' : 'Vehicles',
                onTap: onVehicles ?? onProfile,
              ),
            ],
          ),
        ),
      );
}

class _BarItem extends StatelessWidget {
  const _BarItem(
      {required this.icon,
      required this.label,
      this.selected = false,
      this.onTap});

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Semantics(
          selected: selected,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Ink(
              height: 52,
              decoration: BoxDecoration(
                color: selected ? driverHighlight : Colors.transparent,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon,
                      size: 21, color: selected ? driverAccent : driverText),
                  const SizedBox(height: 2),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(label,
                          maxLines: 1,
                          style:
                              Theme.of(context).textTheme.labelSmall?.copyWith(
                                    color: selected ? driverAccent : driverText,
                                  )),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
}
