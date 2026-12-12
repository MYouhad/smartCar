import 'package:smartcar/features/home/presentation/widgets/app_drawer.dart';
import 'package:flutter/material.dart';

import '../../../reservations/presentation/pages/reservation_page.dart';
import '../../../reviews/presentation/pages/reviews_page.dart';
import '../../domain/entities/search_trips.dart';

class PassengerTripDetailsPage extends StatelessWidget {
  const PassengerTripDetailsPage({
    super.key,
    required this.trip,
  });

  final SearchTripResult trip;

  @override
  Widget build(BuildContext context) {
    final driver = trip.driver;
    final vehicle = trip.vehicle;
    final price = trip.contributionDh;

    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
          leadingWidth: 96,
          leading: const DrawerNavigation(),
          title: const Text('Trip Details')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${trip.origin} -> ${trip.destination}',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Departure: ${trip.departureAt.toLocal().toString().split('.').first}',
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Available seats: ${trip.availableSeats} / ${trip.capacity}',
                    ),
                    if (price != null) ...[
                      const SizedBox(height: 4),
                      Text(
                          'Estimated contribution: ${price.toStringAsFixed(2)} DH / person'),
                    ],
                    if (trip.routeDistanceKm != null) ...[
                      const SizedBox(height: 10),
                      const Divider(),
                      Text('Automatic cost sharing',
                          style: Theme.of(context).textTheme.titleSmall),
                      Text(
                          'Actual route · ${trip.routeDistanceKm!.toStringAsFixed(2)} km'),
                      Text(
                          'Vehicle · ${trip.vehicleCategory ?? vehicle?.vehicleType ?? '—'} · ${trip.fuelType ?? vehicle?.fuelType ?? '—'}'),
                      Text(
                          'Fuel · ${trip.fuelPriceDh?.toStringAsFixed(2) ?? '—'} DH/L · ${trip.fuelConsumptionLPer100Km?.toStringAsFixed(1) ?? '—'} L/100 km'),
                      Text(
                          'Estimated fuel cost · ${trip.estimatedTotalCostDh?.toStringAsFixed(2) ?? '—'} DH'),
                      Text(
                          'Confirmed passengers · ${trip.confirmedPassengerCount} · ${trip.totalOccupants} occupants including driver'),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Driver',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 6),
                    Text(driver.fullName ?? 'SmartCar Driver'),
                    if (driver.university?.isNotEmpty == true) ...[
                      const SizedBox(height: 4),
                      Text(driver.university!),
                    ],
                    if (driver.universityVerified) ...[
                      const SizedBox(height: 4),
                      const Text('University verified'),
                    ],
                    if (driver.id?.isNotEmpty == true) ...[
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => ReviewsPage(
                                userId: driver.id!,
                                title: driver.fullName != null
                                    ? '${driver.fullName} — Reviews'
                                    : 'Driver Reviews',
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.star_outline_rounded),
                        label: const Text('View driver reviews'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            if (vehicle != null) ...[
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Vehicle',
                          style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 6),
                      Text(
                        '${vehicle.make} ${vehicle.model}${vehicle.year != null ? ' (${vehicle.year})' : ''}',
                      ),
                      if (vehicle.color?.isNotEmpty == true)
                        Text('Color: ${vehicle.color}'),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Payment',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 6),
                    Text('Method: ${trip.paymentMethod}'),
                    const SizedBox(height: 4),
                    const Text(
                      'Pay the driver directly in cash outside the app. SmartCar does not process this payment.',
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: trip.availableSeats > 0
                    ? () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => ReservationPage(
                              tripId: trip.id,
                              routeLabel:
                                  '${trip.origin} -> ${trip.destination}',
                              maximumSeats: trip.availableSeats,
                            ),
                          ),
                        );
                      }
                    : null,
                child: const Text('Request reservation'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
