import 'package:flutter/material.dart';

import '../../../vehicles/presentation/vehicle_form_art.dart';
import '../../domain/entities/trip.dart';

class TripPublishConfirmation extends StatelessWidget {
  const TripPublishConfirmation({
    super.key,
    required this.isPreview,
    required this.onDone,
    this.trip,
  });

  final bool isPreview;
  final VoidCallback onDone;
  final Trip? trip;

  @override
  Widget build(BuildContext context) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const VehicleSaveCheck(),
            const SizedBox(height: 14),
            Text('Trip published',
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontSize: 30)),
            const SizedBox(height: 8),
            if (isPreview)
              const Text('Saved to the local preview',
                  textAlign: TextAlign.center),
            if (trip?.details.estimatedTotalCostDh != null) ...[
              const SizedBox(height: 14),
              _PricingSummary(trip: trip!),
            ],
            const SizedBox(height: 14),
            FilledButton(onPressed: onDone, child: const Text('Done')),
          ]),
        ),
      );
}

class _PricingSummary extends StatelessWidget {
  const _PricingSummary({required this.trip});

  final Trip trip;

  @override
  Widget build(BuildContext context) {
    final details = trip.details;
    String money(double? value) =>
        value == null ? '—' : '${value.toStringAsFixed(2)} DH';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Estimated trip cost',
              style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Text(
              'Route · ${details.routeDistanceKm?.toStringAsFixed(2) ?? '—'} km'),
          Text(
              'Vehicle · ${details.vehicleCategory ?? '—'} · ${details.fuelType ?? '—'}'),
          Text(
              'Fuel · ${money(details.fuelPriceDh)}/L · ${details.fuelConsumptionLPer100Km?.toStringAsFixed(1) ?? '—'} L/100 km'),
          Text('Estimated fuel cost · ${money(details.estimatedTotalCostDh)}'),
          Text('Confirmed passengers · ${details.confirmedPassengerCount}'),
          Text('Occupants · ${details.totalOccupants} including driver'),
          const Divider(),
          Text('Your estimated share · ${money(details.contributionDh)}',
              style: Theme.of(context).textTheme.titleSmall),
        ]),
      ),
    );
  }
}
