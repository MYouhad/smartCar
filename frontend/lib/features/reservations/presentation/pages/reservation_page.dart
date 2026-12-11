import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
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
      backgroundColor: const Color(0xFF090710),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Reserve Seats',
          style: AppTypography.headlineSm.copyWith(color: Colors.white),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF17132B),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFF2E284D)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.routeLabel,
                      style:
                          AppTypography.headlineSm.copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Text('Seats',
                            style: AppTypography.labelMd
                                .copyWith(color: const Color(0xFFD6D2EE))),
                        const Spacer(),
                        IconButton(
                          color: Colors.white,
                          onPressed: _seats > 1
                              ? () => setState(() => _seats -= 1)
                              : null,
                          icon: const Icon(Icons.remove_circle_outline),
                        ),
                        Text(
                          '$_seats',
                          style: AppTypography.headlineSm
                              .copyWith(color: Colors.white),
                        ),
                        IconButton(
                          color: Colors.white,
                          onPressed: _seats < maximum
                              ? () => setState(() => _seats += 1)
                              : null,
                          icon: const Icon(Icons.add_circle_outline),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Payment: Cash. Pay the driver directly outside SmartCar. SmartCar does not process this payment.',
                      style: AppTypography.bodySm
                          .copyWith(color: const Color(0xFFA7A1C4)),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFB4F14E),
                          foregroundColor: const Color(0xFF090710),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        onPressed: _submitting ? null : _submit,
                        child: _submitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Color(0xFF090710),
                                ),
                              )
                            : const Text(
                                'Request reservation',
                                style: TextStyle(fontWeight: FontWeight.w700),
                              ),
                      ),
                    ),
                    if (_message != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _message!,
                        style: TextStyle(
                          color: _message!.startsWith('Could not')
                              ? Colors.redAccent
                              : const Color(0xFFB4F14E),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 18),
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
        backgroundColor: const Color(0xFF090710),
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          elevation: 0,
          title: Text(
            'My Rides',
            style: AppTypography.headlineSm.copyWith(color: Colors.white),
          ),
          bottom: const TabBar(
            labelColor: Color(0xFFB4F14E),
            unselectedLabelColor: Color(0xFFA7A1C4),
            indicatorColor: Color(0xFFB4F14E),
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

  Color _statusColor(ReservationStatus status) {
    switch (status) {
      case ReservationStatus.confirmed:
        return const Color(0xFF22C55E);
      case ReservationStatus.completed:
        return const Color(0xFFB4F14E);
      case ReservationStatus.pending:
        return const Color(0xFFF59E0B);
      case ReservationStatus.rejected:
      case ReservationStatus.cancelled:
        return Colors.redAccent;
    }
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
                SizedBox(height: 40),
                Center(
                  child: Text(
                    'No reservations found.',
                    style: TextStyle(color: Color(0xFFA7A1C4)),
                  ),
                ),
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
              final badgeColor = _statusColor(item.status);

              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF17132B),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFF2E284D)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: badgeColor.withValues(alpha: 0.16),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                                color: badgeColor.withValues(alpha: 0.5)),
                          ),
                          child: Text(
                            item.status.name.toUpperCase(),
                            style: TextStyle(
                              color: badgeColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${item.seatsBooked} seat(s)',
                          style: AppTypography.labelSm
                              .copyWith(color: const Color(0xFFD6D2EE)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(
                      trip == null
                          ? 'Reservation'
                          : '${trip.origin} -> ${trip.destination}',
                      style: AppTypography.headlineSm
                          .copyWith(color: Colors.white),
                    ),
                    if (trip?.departureAt != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Departure: ${trip!.departureAt!.toLocal().toString().split('.').first}',
                        style: AppTypography.bodySm
                            .copyWith(color: const Color(0xFFA7A1C4)),
                      ),
                    ],
                    if (trip?.driver?.fullName != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Driver: ${trip!.driver!.fullName}',
                        style: AppTypography.bodySm
                            .copyWith(color: const Color(0xFFD6D2EE)),
                      ),
                    ],
                    if (trip?.contributionDh != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Contribution: ${trip!.contributionDh} DH',
                        style: AppTypography.bodySm
                            .copyWith(color: const Color(0xFFB4F14E)),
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
                    const SizedBox(height: 8),
                    Text(
                      'Payment: Cash · Pay the driver directly outside SmartCar.',
                      style: AppTypography.bodySm
                          .copyWith(color: const Color(0xFFA7A1C4)),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        if (canCancel)
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(color: Color(0xFF3A3263)),
                            ),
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
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: Colors.white,
                            ),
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
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFFB4F14E),
                              foregroundColor: const Color(0xFF090710),
                            ),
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
              );
            },
          ),
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, _) => Text(
        'Could not load reservations: $error',
        style: const TextStyle(color: Colors.redAccent),
      ),
    );
  }
}
