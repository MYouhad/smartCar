import 'package:smartcar/features/home/presentation/widgets/app_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../messaging/presentation/pages/conversations_page.dart';
import '../../../reviews/presentation/pages/review_form.dart';
import '../../domain/entities/reservation.dart';
import '../providers/reservation_provider.dart';

import 'ride_journey.dart';

class ReservationPage extends StatelessWidget {
  const ReservationPage({
    super.key,
    required this.tripId,
    required this.routeLabel,
    this.maximumSeats,
  });

  final String tripId;
  final String routeLabel;
  final int? maximumSeats;

  @override
  Widget build(BuildContext context) => RideJourney(tripId: tripId);
}

class MyReservationsPage extends StatelessWidget {
  const MyReservationsPage({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      initialIndex: initialTab,
      child: Scaffold(
        drawer: const AppDrawer(selectedLabel: 'History'),
        appBar: AppBar(
          leadingWidth: 96,
          leading: const DrawerNavigation(),
          title: const Text('My Reservations'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Upcoming'),
              Tab(text: 'History'),
            ],
          ),
        ),
        body: const SafeArea(
          child: TabBarView(
            children: [
              Padding(
                padding: EdgeInsets.all(16),
                child: _MyReservationsList(historyOnly: false),
              ),
              Padding(
                padding: EdgeInsets.all(16),
                child: _MyReservationsList(historyOnly: true),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MyReservationsList extends ConsumerStatefulWidget {
  const _MyReservationsList({this.historyOnly});

  final bool? historyOnly;

  @override
  ConsumerState<_MyReservationsList> createState() =>
      _MyReservationsListState();
}

class _MyReservationsListState extends ConsumerState<_MyReservationsList> {
  final Set<String> _cancellingIds = <String>{};

  bool _isHistoryItem(Reservation item) {
    final tripStatus = item.trip?.status;
    return item.expired ||
        item.status == ReservationStatus.completed ||
        item.status == ReservationStatus.cancelled ||
        item.status == ReservationStatus.rejected ||
        tripStatus == 'completed' ||
        tripStatus == 'cancelled';
  }

  Future<void> _cancel(Reservation item) async {
    if (_cancellingIds.contains(item.id)) return;
    setState(() => _cancellingIds.add(item.id));
    try {
      await ref.read(reservationsRepositoryProvider).cancel(item.id);
      ref.invalidate(myReservationsProvider);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not cancel reservation: $error')),
      );
    } finally {
      if (mounted) setState(() => _cancellingIds.remove(item.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final reservations = ref.watch(myReservationsProvider);
    return reservations.when(
      data: (items) {
        final filtered = widget.historyOnly == null
            ? items
            : items
                .where((item) => _isHistoryItem(item) == widget.historyOnly)
                .toList();

        if (filtered.isEmpty) {
          return RefreshIndicator(
            onRefresh: () async => ref.invalidate(myReservationsProvider),
            child: ListView(
              children: const [
                SizedBox(height: 32),
                Center(child: Text('No reservations found.')),
              ],
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: () async => ref.invalidate(myReservationsProvider),
          child: ListView.builder(
            itemCount: filtered.length,
            itemBuilder: (context, index) {
              final item = filtered[index];
              final trip = item.trip;
              final isCancelling = _cancellingIds.contains(item.id);
              final canCancel = (item.status == ReservationStatus.pending ||
                      item.status == ReservationStatus.confirmed) &&
                  trip?.status != 'completed' &&
                  trip?.status != 'cancelled';
              final driverId = trip?.driver?.id;
              final canReview = item.status == ReservationStatus.completed &&
                  driverId != null &&
                  driverId.isNotEmpty;

              return Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        trip == null
                            ? 'Reservation'
                            : '${trip.origin} -> ${trip.destination}',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${item.status.name.toUpperCase()} · ${item.seatsBooked} seat(s)',
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                      if (trip?.departureAt != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Departure: ${trip!.departureAt!.toLocal().toString().split('.').first}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                      if (trip?.driver?.fullName != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Driver: ${trip!.driver!.fullName}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                      if (item.offeredPrice != null)
                        Text(
                            "Fare · ${item.acceptedPrice ?? item.offeredPrice} MAD per seat")
                      else if (trip?.contributionDh != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          'Contribution: ${trip!.contributionDh} DH',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                      if (item.status == ReservationStatus.rejected &&
                          item.rejectionReason?.trim().isNotEmpty == true) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Reason: ${item.rejectionReason!.trim()}',
                          style: const TextStyle(color: Colors.redAccent),
                        ),
                      ],
                      const SizedBox(height: 6),
                      Text(
                        'Payment: Cash · Pay the driver directly outside SmartCar.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (item.offeredPrice != null)
                            FilledButton(
                                onPressed: () => Navigator.push(
                                    context,
                                    MaterialPageRoute<void>(
                                        builder: (_) => RideJourney(
                                            reservationId: item.id))),
                                child: Text(item.expired
                                    ? 'Expired'
                                    : item.status ==
                                                ReservationStatus.pending &&
                                            item.driverPrice != null
                                        ? 'View offer'
                                        : 'Ride details')),
                          if (canCancel && item.offeredPrice == null)
                            OutlinedButton(
                              onPressed:
                                  isCancelling ? null : () => _cancel(item),
                              child: isCancelling
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2),
                                    )
                                  : const Text('Cancel'),
                            ),
                          if (item.status == ReservationStatus.confirmed)
                            FilledButton.icon(
                              onPressed: () {
                                Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const ConversationsPage(),
                                  ),
                                );
                              },
                              icon: const Icon(Icons.chat_bubble_outline,
                                  size: 16),
                              label: const Text('Message Driver'),
                            ),
                          if (canReview)
                            FilledButton.icon(
                              onPressed: () async {
                                final submitted =
                                    await Navigator.of(context).push<bool>(
                                  MaterialPageRoute<bool>(
                                    builder: (_) => ReviewFormPage(
                                      tripId: item.tripId,
                                      revieweeId: driverId,
                                      revieweeName: trip?.driver?.fullName,
                                      routeLabel: trip == null
                                          ? null
                                          : '${trip.origin} -> ${trip.destination}',
                                    ),
                                  ),
                                );
                                if (submitted == true) {
                                  ref.invalidate(myReservationsProvider);
                                }
                              },
                              icon: const Icon(Icons.star_outline_rounded,
                                  size: 16),
                              label: const Text('Leave Review'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Text('Could not load reservations: $error'),
    );
  }
}
