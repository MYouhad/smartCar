import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../messaging/presentation/pages/conversations_page.dart';
import '../../../reviews/presentation/pages/review_form.dart';
import '../../domain/entities/reservation.dart';
import '../providers/reservation_provider.dart';

class ReservationPage extends ConsumerStatefulWidget {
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
  ConsumerState<ReservationPage> createState() => _ReservationPageState();
}

class _ReservationPageState extends ConsumerState<ReservationPage> {
  int _seats = 1;
  bool _submitting = false;
  String? _message;

  Future<void> _submit() async {
    if (_submitting) return;
    if (widget.maximumSeats != null && _seats > widget.maximumSeats!) {
      setState(() => _message = 'The selected seat count is unavailable.');
      return;
    }

    setState(() {
      _submitting = true;
      _message = null;
    });

    try {
      await ref.read(reservationsRepositoryProvider).create(
            tripId: widget.tripId,
            seatsBooked: _seats,
          );
      ref.invalidate(myReservationsProvider);
      if (!mounted) return;
      setState(() {
        _message = 'Reservation request sent.';
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _message = 'Could not send reservation: $error');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final maximum = widget.maximumSeats ?? 8;
    return Scaffold(
      appBar: AppBar(title: const Text('Reserve seats')),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.routeLabel,
                  style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              Row(
                children: [
                  const Text('Seats'),
                  const Spacer(),
                  IconButton(
                    onPressed:
                        _seats > 1 ? () => setState(() => _seats -= 1) : null,
                    icon: const Icon(Icons.remove),
                  ),
                  Text('$_seats'),
                  IconButton(
                    onPressed: _seats < maximum
                        ? () => setState(() => _seats += 1)
                        : null,
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                  'Payment: Cash. Pay the driver directly outside SmartCar. SmartCar does not process this payment.'),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: _submitting ? null : _submit,
                  child: _submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2))
                      : const Text('Request reservation'),
                ),
              ),
              if (_message != null) ...[
                const SizedBox(height: 12),
                Text(_message!),
              ],
              const SizedBox(height: 24),
              const Expanded(child: _MyReservationsList()),
            ],
          ),
        ),
      ),
    );
  }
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
        appBar: AppBar(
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
    return item.status == ReservationStatus.completed ||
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
              final canCancel =
                  (item.status == ReservationStatus.pending ||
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
                      if (trip?.contributionDh != null) ...[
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
                          if (canCancel)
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
