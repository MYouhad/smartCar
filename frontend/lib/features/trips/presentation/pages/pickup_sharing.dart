import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../maps/data/datasources/maps_remote_datasource.dart';
import '../../../reservations/data/journey_api.dart';

class PickupSharing extends ConsumerStatefulWidget {
  const PickupSharing({super.key, required this.tripId});
  final String tripId;
  @override
  ConsumerState<PickupSharing> createState() => _PickupSharingState();
}

class _PickupSharingState extends ConsumerState<PickupSharing>
    with WidgetsBindingObserver {
  Timer? timer;
  late Future<List<RideData>> rows = load();
  bool sending = false;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed && timer != null) stop();
  }

  Future<List<RideData>> load() async {
    final result = await ref.read(journeyApiProvider).request(
        '/reservations/driver/requests',
        query: {'tripId': widget.tripId, 'status': 'CONFIRMED'});
    return (result as List).cast<RideData>();
  }

  void stop() {
    timer?.cancel();
    setState(() => timer = null);
  }

  Future<void> send(String id, {bool arrived = false}) async {
    if (sending) return;
    sending = true;
    try {
      final point = await MapsRemoteDataSource().getCurrentLocation();
      if (!mounted || (!arrived && timer == null)) return;
      await ref.read(journeyApiProvider).patch(id, 'approach', {
        'latitude': point.latitude,
        'longitude': point.longitude,
        'arrived': arrived
      });
      if (mounted && arrived) setState(() => rows = load());
    } catch (_) {
      if (mounted) {
        stop();
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Could not share pickup location. Check permission and retry.')));
      }
    } finally {
      sending = false;
    }
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<RideData>>(
      future: rows,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return TextButton(
              onPressed: () => setState(() => rows = load()),
              child: const Text('Retry pickup details'));
        }
        final passengers = snapshot.data;
        if (passengers == null || passengers.isEmpty) {
          return const SizedBox.shrink();
        }
        return Column(children: [
          const Text(
              'Share GPS with confirmed passengers while this screen is open. Marking arrival also sends your current location.'),
          OutlinedButton(
              onPressed: timer != null
                  ? stop
                  : () {
                      final id = passengers.first['id'];
                      setState(() => timer = Timer.periodic(
                          const Duration(seconds: 8), (_) => send(id)));
                      send(id);
                    },
              child: Text(
                  timer == null ? 'Share pickup location' : 'Stop sharing')),
          for (final p in passengers)
            ListTile(
                title: Text(p['passenger']?['fullName'] ?? 'Passenger'),
                subtitle: Text(p['pickup_latitude'] == null
                    ? p['trip']['origin']
                    : '${p["pickup_latitude"]}, ${p["pickup_longitude"]}'),
                trailing: TextButton(
                    onPressed: p['arrivedAt'] != null
                        ? null
                        : () => send(p['id'], arrived: true),
                    child: Text(
                        p['arrivedAt'] == null ? 'I have arrived' : 'Arrived')))
        ]);
      });
}
