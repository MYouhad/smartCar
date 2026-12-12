import 'package:smartcar/features/home/presentation/widgets/app_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/maps_provider.dart';
import 'passenger_live_tracking_page.dart';

class PassengerActiveTripsPage extends ConsumerWidget {
  const PassengerActiveTripsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trips = ref.watch(activeBookedTripsProvider);
    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
        leadingWidth: 96,
        leading: const DrawerNavigation(),
        title: const Text('Trips in progress'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => ref.invalidate(activeBookedTripsProvider),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: trips.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Could not load your active bookings.'),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: () => ref.invalidate(activeBookedTripsProvider),
              child: const Text('Retry'),
            ),
          ]),
        ),
        data: (items) => items.isEmpty
            ? const Center(child: Text('No confirmed trips are in progress.'))
            : RefreshIndicator(
                onRefresh: () => ref.refresh(activeBookedTripsProvider.future),
                child: ListView.builder(
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final trip = items[index];
                    return ListTile(
                      leading: const Icon(Icons.directions_car),
                      title: Text('${trip.origin} → ${trip.destination}'),
                      subtitle: Text(trip.departureAt.toLocal().toString()),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => PassengerLiveTrackingPage(trip: trip),
                        ),
                      ),
                    );
                  },
                ),
              ),
      ),
    );
  }
}
