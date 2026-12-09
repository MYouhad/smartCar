import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../reviews/presentation/pages/reviews_page.dart';
import '../../../trip_search/domain/entities/search_trips.dart';
import '../../../trip_search/presentation/providers/trip_search_provider.dart';
import '../providers/reservation_provider.dart';

class ReservationDetailsPage extends ConsumerStatefulWidget {
  const ReservationDetailsPage({super.key, required this.tripId});

  final String tripId;

  @override
  ConsumerState<ReservationDetailsPage> createState() =>
      _ReservationDetailsPageState();
}

class _ReservationDetailsPageState
    extends ConsumerState<ReservationDetailsPage> {
  int _selectedSeats = 1;
  bool _submitting = false;

  Future<void> _requestReservation(PassengerTripDetails details) async {
    setState(() => _submitting = true);
    try {
      await ref.read(reservationActionsProvider).requestReservation(
            tripId: details.id,
            seatsBooked: _selectedSeats,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Reservation request sent to the driver.'),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Bad state: ', '')),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _cancelReservation(
    PassengerTripDetails details,
    String bookingId,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancel Reservation'),
        content: const Text(
          'Are you sure you want to cancel your reservation for this trip?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Cancel Reservation'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _submitting = true);
    try {
      await ref.read(reservationActionsProvider).cancelReservation(
            reservationId: bookingId,
            tripId: details.id,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Reservation cancelled.')),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Bad state: ', '')),
          backgroundColor: AppColors.error,
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final asyncDetails = ref.watch(tripDetailsProvider(widget.tripId));

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text('Trip Details', style: AppTypography.headlineSm),
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: asyncDetails.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  err.toString().replaceFirst('Bad state: ', ''),
                  textAlign: TextAlign.center,
                  style: AppTypography.bodyMd,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () =>
                      ref.invalidate(tripDetailsProvider(widget.tripId)),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
        data: (details) {
          final local = details.departureAt.toLocal();
          final dateStr =
              '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
          final timeStr =
              '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
          final maxSelectable =
              details.availableSeats > 0 ? details.availableSeats : 1;
          if (_selectedSeats > maxSelectable) {
            _selectedSeats = maxSelectable;
          }

          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // Route & Schedule Card
              _SectionCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${details.origin} → ${details.destination}',
                      style: AppTypography.headlineMd,
                    ),
                    const SizedBox(height: 12),
                    _InfoRow(
                      icon: Icons.calendar_today_rounded,
                      label: 'Departure',
                      value: '$dateStr at $timeStr',
                    ),
                    const SizedBox(height: 8),
                    _InfoRow(
                      icon: Icons.event_seat_rounded,
                      label: 'Available seats',
                      value: '${details.availableSeats}',
                    ),
                    const SizedBox(height: 8),
                    _InfoRow(
                      icon: Icons.payments_outlined,
                      label: 'Contribution',
                      value: details.contributionDh != null
                          ? '${details.contributionDh} DH per seat'
                          : 'Free ride',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Cash Payment Information Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.primaryFixed.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.primaryFixedDim),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.payments_rounded,
                      color: AppColors.primary,
                      size: 24,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Cash Payment Only',
                            style: AppTypography.labelMd
                                .copyWith(color: AppColors.onPrimaryFixed),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            details.paymentNote,
                            style: AppTypography.bodySm.copyWith(
                              color: AppColors.onPrimaryFixedVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Driver Profile Card
              if (details.driver != null)
                _SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundColor: AppColors.primaryFixed,
                            child: Text(
                              details.driver!.fullName.isNotEmpty
                                  ? details.driver!.fullName[0].toUpperCase()
                                  : 'D',
                              style: AppTypography.headlineSm
                                  .copyWith(color: AppColors.primary),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        details.driver!.fullName,
                                        style: AppTypography.headlineSm,
                                      ),
                                    ),
                                    if (details.driver!.universityVerified) ...[
                                      const SizedBox(width: 6),
                                      const Icon(
                                        Icons.verified_rounded,
                                        size: 18,
                                        color: AppColors.success,
                                      ),
                                    ],
                                  ],
                                ),
                                if (details.driver!.university != null)
                                  Text(
                                    details.driver!.university!,
                                    style: AppTypography.bodySm,
                                  ),
                              ],
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => DriverReviewsPage(
                                    driverId: details.driver!.id,
                                    driverName: details.driver!.fullName,
                                  ),
                                ),
                              );
                            },
                            icon: const Icon(
                              Icons.star_rounded,
                              color: AppColors.warning,
                              size: 20,
                            ),
                            label: Text(
                              details.driver!.averageRating != null
                                  ? '${details.driver!.averageRating!.toStringAsFixed(1)} (${details.driver!.reviewCount})'
                                  : 'Reviews',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 14),

              // Vehicle Info Card
              if (details.vehicle != null)
                _SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Vehicle Information',
                          style: AppTypography.headlineSm),
                      const SizedBox(height: 10),
                      _InfoRow(
                        icon: Icons.directions_car_rounded,
                        label: 'Model',
                        value: details.vehicle!.displayLabel,
                      ),
                      const SizedBox(height: 6),
                      _InfoRow(
                        icon: Icons.palette_outlined,
                        label: 'Color',
                        value: details.vehicle!.color,
                      ),
                      const SizedBox(height: 6),
                      _InfoRow(
                        icon: Icons.airline_seat_recline_normal_rounded,
                        label: 'Capacity',
                        value: '${details.vehicle!.passengerCapacity} seats',
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 14),

              // Recent Reviews Preview
              if (details.recentReviews.isNotEmpty) ...[
                _SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Recent Driver Reviews',
                          style: AppTypography.headlineSm),
                      const SizedBox(height: 10),
                      ...details.recentReviews.take(3).map(
                            (r) => Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(r.reviewerName,
                                            style: AppTypography.labelMd),
                                      ),
                                      Text('${r.rating}/5 ★',
                                          style: AppTypography.labelSm),
                                    ],
                                  ),
                                  if (r.comment != null &&
                                      r.comment!.trim().isNotEmpty)
                                    Text(r.comment!,
                                        style: AppTypography.bodySm),
                                ],
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // Action Section: Own trip, Existing Booking, or Request Reservation
              if (details.isOwnTrip)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    'This is your published trip. You cannot reserve a seat on your own trip.',
                    style: AppTypography.bodyMd,
                    textAlign: TextAlign.center,
                  ),
                )
              else if (details.myBooking != null)
                _SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Your Reservation', style: AppTypography.headlineSm),
                      const SizedBox(height: 8),
                      Text(
                        'Status: ${details.myBooking!.status} · ${details.myBooking!.seatsBooked} seat(s)',
                        style: AppTypography.bodyMd,
                      ),
                      if ((details.myBooking!.status == 'PENDING' ||
                              details.myBooking!.status == 'CONFIRMED') &&
                          details.status == 'published') ...[
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          height: 46,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.error,
                              side: const BorderSide(color: AppColors.error),
                            ),
                            onPressed: _submitting
                                ? null
                                : () => _cancelReservation(
                                      details,
                                      details.myBooking!.id,
                                    ),
                            icon: const Icon(Icons.cancel_outlined),
                            label: const Text('Cancel Reservation'),
                          ),
                        ),
                      ],
                    ],
                  ),
                )
              else if (details.status != 'published' ||
                  details.availableSeats <= 0)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.errorContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    'No seats available for this trip.',
                    style: AppTypography.bodyMd
                        .copyWith(color: AppColors.onErrorContainer),
                    textAlign: TextAlign.center,
                  ),
                )
              else
                _SectionCard(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Reserve Seats', style: AppTypography.headlineSm),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Text('Seats to book:', style: AppTypography.bodyMd),
                          const Spacer(),
                          IconButton(
                            onPressed: _selectedSeats > 1 && !_submitting
                                ? () => setState(() => _selectedSeats--)
                                : null,
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                          Text('$_selectedSeats', style: AppTypography.headlineSm),
                          IconButton(
                            onPressed: _selectedSeats < maxSelectable &&
                                    !_submitting
                                ? () => setState(() => _selectedSeats++)
                                : null,
                            icon: const Icon(Icons.add_circle_outline),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      SizedBox(
                        width: double.infinity,
                        height: 48,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                          ),
                          onPressed: _submitting
                              ? null
                              : () => _requestReservation(details),
                          child: _submitting
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('Request Reservation'),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.surfaceStroke),
      ),
      child: child,
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: AppColors.onSurfaceVariant),
        const SizedBox(width: 8),
        Text('$label: ', style: AppTypography.bodySm),
        Expanded(
          child: Text(
            value,
            style: AppTypography.labelMd,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}
