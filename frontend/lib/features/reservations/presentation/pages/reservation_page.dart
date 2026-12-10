import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
              Expanded(child: _MyReservations()),
            ],
          ),
        ),
      ),
    );
  }
}

class _MyReservations extends ConsumerWidget {
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reservations = ref.watch(myReservationsProvider);
    return reservations.when(
      data: (items) => items.isEmpty
          ? const Text('No reservation history yet.')
          : ListView.builder(
              itemCount: items.length,
              itemBuilder: (context, index) {
                final item = items[index];
                return Card(
                  child: ListTile(
                    title: Text(item.trip == null
                        ? 'Reservation'
                        : '${item.trip!.origin} -> ${item.trip!.destination}'),
                    subtitle: Text(
                        '${item.status.name} · ${item.seatsBooked} seat(s)'),
                    trailing: item.status == ReservationStatus.pending ||
                            item.status == ReservationStatus.confirmed
                        ? TextButton(
                            onPressed: () async {
                              await ref
                                  .read(reservationsRepositoryProvider)
                                  .cancel(item.id);
                              ref.invalidate(myReservationsProvider);
                            },
                            child: const Text('Cancel'),
                          )
                        : null,
                  ),
                );
              },
            ),
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Text('Could not load reservations: $error'),
    );
  }
}
