import 'package:smartcar/features/home/presentation/widgets/app_drawer.dart';
import 'package:flutter/material.dart';

import '../../../vehicles/presentation/vehicle_theme.dart';
import '../../domain/entities/trip.dart';
import '../widgets/trip_publish_controls.dart';

class ActiveTripPage extends StatelessWidget {
  const ActiveTripPage({
    super.key,
    required this.trip,
    required this.departureLabel,
    required this.vehicleLabel,
    required this.backTooltip,
    required this.onComplete,
  });

  final Trip trip;
  final String departureLabel;
  final String vehicleLabel;
  final String backTooltip;
  final void Function(BuildContext)? onComplete;

  @override
  Widget build(BuildContext context) {
    final passengers = trip.confirmedPassengerNames;
    return Theme(
      data: driverTheme(),
      child: Builder(
        builder: (context) => Scaffold(
          drawer: const AppDrawer(),
          backgroundColor: driverSurface,
          bottomNavigationBar: SafeArea(
            minimum: const EdgeInsets.fromLTRB(
                driverPageMargin, 8, driverPageMargin, 16),
            child: Align(
              alignment: Alignment.center,
              heightFactor: 1,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 432),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed:
                        onComplete == null ? null : () => onComplete!(context),
                    child: const Text('Complete trip'),
                  ),
                ),
              ),
            ),
          ),
          body: SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(
                      driverPageMargin, 24, driverPageMargin, 32),
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        TripCircleButton(
                          tooltip: backTooltip,
                          onPressed: () => Navigator.maybePop(context),
                          child: const Icon(Icons.chevron_left),
                        ),
                        const Expanded(
                            child: Center(
                                child: DriverSectionHeader('Active trip'))),
                        const SizedBox(width: 44, child: DrawerButton()),
                      ],
                    ),
                    const SizedBox(height: driverSectionGap),
                    const Align(
                        alignment: Alignment.center,
                        child: TripPill('In progress')),
                    const SizedBox(height: driverSectionGap),
                    DriverCard(
                      padding: 12,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _ActiveTripStop(
                            icon: Icons.radio_button_checked,
                            label: 'Departure',
                            value: trip.details.origin,
                          ),
                          const SizedBox(height: 10),
                          _ActiveTripStop(
                            icon: Icons.location_on_outlined,
                            label: 'Destination',
                            value: trip.details.destination,
                          ),
                          const Divider(height: 16),
                          const TripNote('Scheduled date and time'),
                          Text(departureLabel),
                          const SizedBox(height: 8),
                          const TripNote('Vehicle'),
                          Text(vehicleLabel),
                        ],
                      ),
                    ),
                    const SizedBox(height: driverSectionGap),
                    DriverCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Confirmed passengers',
                              style: Theme.of(context).textTheme.titleSmall),
                          const SizedBox(height: 6),
                          if (passengers == null)
                            const TripNote('Passenger list unavailable')
                          else if (passengers.isEmpty)
                            const TripNote('No confirmed passengers')
                          else
                            for (final name in passengers)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 3),
                                child: Text(name),
                              ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActiveTripStop extends StatelessWidget {
  const _ActiveTripStop(
      {required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          DriverIconTile(icon, size: 34),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TripNote(label),
                Text(value, style: Theme.of(context).textTheme.titleMedium),
              ],
            ),
          ),
        ],
      );
}
