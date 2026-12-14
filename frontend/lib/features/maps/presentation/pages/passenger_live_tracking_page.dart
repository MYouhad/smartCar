import '../../../../app/theme/app_colors.dart';
import 'package:smartcar/features/home/presentation/widgets/app_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:maplibre/maplibre.dart';

import '../../domain/entities/active_booked_trip.dart';
import '../../domain/entities/live_driver_position.dart';
import '../providers/maps_provider.dart';

class PassengerLiveTrackingPage extends ConsumerStatefulWidget {
  const PassengerLiveTrackingPage({required this.trip, super.key});
  final ActiveBookedTrip trip;

  @override
  ConsumerState<PassengerLiveTrackingPage> createState() =>
      _PassengerLiveTrackingPageState();
}

class _PassengerLiveTrackingPageState
    extends ConsumerState<PassengerLiveTrackingPage> {
  MapController? _mapController;

  static const _styleUrl =
      'https://basemaps.cartocdn.com/gl/dark-matter-gl-style/style.json';

  @override
  Widget build(BuildContext context) {
    final trip = widget.trip;
    final positionProvider = liveTripPositionProvider(trip.tripId);
    final location = ref.watch(positionProvider);
    ref.listen(positionProvider, (previous, next) {
      final position = next.valueOrNull;
      if (position != null) _centerOn(position);
    });
    return Scaffold(
      drawer: const AppDrawer(),
      appBar: AppBar(
          leadingWidth: 96,
          leading: const DrawerNavigation(),
          title: const Text('Live trip tracking')),
      body: Column(
        children: [
          ListTile(
            leading: const Icon(Icons.route),
            title: Text(trip.origin),
            subtitle: Text('To ${trip.destination}'),
          ),
          Expanded(
            child: location.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => _TrackingMessage(
                text:
                    'Could not access this live trip. Check your connection and booking, then retry.',
                onRetry: () => ref.invalidate(positionProvider),
              ),
              data: (position) => Stack(
                children: [
                  MapLibreMap(
                    options: MapOptions(
                      style: MapStyle.url(_styleUrl),
                      initCamera: CameraUpdate.position(
                        center: _center(position),
                        zoom: position == null ? 5 : 14,
                      ),
                    ),
                    onMapCreated: (controller) {
                      _mapController = controller;
                      final position = location.valueOrNull;
                      if (position != null) _centerOn(position);
                    },
                    children: [
                      if (shouldShowLiveDriverPosition(position))
                        WidgetLayer(
                          markers: [
                            Marker(
                              point: Geographic(
                                lon: position!.location.longitude,
                                lat: position.location.latitude,
                              ),
                              size: const Size(48, 48),
                              child: const Icon(Icons.directions_car,
                                  color: AppColors.secondary, size: 42),
                            ),
                          ],
                          allowInteraction: false,
                        ),
                    ],
                  ),
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Text(position == null
                            ? 'Waiting for the driver to share a location…'
                            : 'Driver location updated ${_age(position)} ago'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Geographic _center(LiveDriverPosition? position) => position == null
      ? const Geographic(lon: -7.9811, lat: 31.6295)
      : Geographic(
          lon: position.location.longitude, lat: position.location.latitude);

  void _centerOn(LiveDriverPosition position) {
    _mapController?.animateCamera(
      CameraUpdate.position(center: _center(position), zoom: 14),
    );
  }

  String _age(LiveDriverPosition position) {
    final seconds = DateTime.now().difference(position.updatedAt).inSeconds;
    if (seconds < 5) return 'just now';
    return '$seconds seconds';
  }
}

class _TrackingMessage extends StatelessWidget {
  const _TrackingMessage({required this.text, required this.onRetry});
  final String text;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(text, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            FilledButton(onPressed: onRetry, child: const Text('Retry')),
          ]),
        ),
      );
}
