import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_theme.dart';
import 'presentation/pages/passenger_trip_discovery_map.dart';
import 'presentation/providers/passenger_map_preview_provider.dart';

void main() {
  runApp(const ProviderScope(child: PassengerMapDiscoveryPreviewApp()));
}

class PassengerMapDiscoveryPreviewApp extends StatelessWidget {
  const PassengerMapDiscoveryPreviewApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'SmartCar Passenger Map Preview',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: const _PassengerMapDiscoveryPreviewPage(),
    );
  }
}

class _PassengerMapDiscoveryPreviewPage extends ConsumerWidget {
  const _PassengerMapDiscoveryPreviewPage();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trips = ref.watch(passengerMapDemoTripsProvider);
    final selection = ref.watch(passengerMapPreviewSelectionProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Passenger trip discovery'),
      ),
      body: SafeArea(
        child: PassengerTripDiscoveryMap(
          trips: trips,
          demoPreview: true,
          selection: selection,
          onSelectionChanged: (next) {
            ref.read(passengerMapPreviewSelectionProvider.notifier).state =
                next;
          },
        ),
      ),
    );
  }
}
