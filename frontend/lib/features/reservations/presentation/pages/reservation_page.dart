import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../reviews/presentation/pages/review_form.dart';
import '../../domain/entities/reservation.dart';
import '../providers/reservation_provider.dart';
import 'reservation_details_page.dart';

class ReservationPage extends ConsumerWidget {
  const ReservationPage({super.key, this.initialTabIndex = 0});

  final int initialTabIndex;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      initialIndex: initialTabIndex.clamp(0, 1),
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          title: Text('My Reservations', style: AppTypography.headlineSm),
          backgroundColor: AppColors.background,
          surfaceTintColor: Colors.transparent,
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Upcoming'),
              Tab(text: 'History'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _ReservationsListTab(isHistory: false),
            _ReservationsListTab(isHistory: true),
          ],
        ),
      ),
    );
  }
}

class _ReservationsListTab extends ConsumerWidget {
  const _ReservationsListTab({required this.isHistory});

  final bool isHistory;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = isHistory
        ? historyReservationsProvider
        : upcomingReservationsProvider;
    final asyncList = ref.watch(provider);

    return asyncList.when(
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
                onPressed: () => ref.invalidate(provider),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
      data: (items) {
        if (items.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isHistory ? Icons.history_rounded : Icons.event_note_rounded,
                    size: 48,
                    color: AppColors.outline,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    isHistory
                        ? 'No past reservations yet'
                        : 'No upcoming reservations',
                    style: AppTypography.headlineSm,
                  ),
                  const SizedBox(height: 6),
                  Text(
                    isHistory
                        ? 'Completed, cancelled, and rejected rides appear here.'
                        : 'Search for a campus ride and reserve your seat.',
                    style: AppTypography.bodyMd,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        }

        return RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(provider);
            await ref.read(provider.future);
          },
          child: ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: items.length,
            itemBuilder: (context, index) => _ReservationCard(
              reservation: items[index],
            ),
          ),
        );
      },
    );
  }
}

class _ReservationCard extends ConsumerWidget {
  const _ReservationCard({required this.reservation});

  final ReservationItem reservation;

  Color _statusColor(ReservationStatus status) {
    switch (status) {
      case ReservationStatus.confirmed:
      case ReservationStatus.completed:
        return AppColors.success;
      case ReservationStatus.pending:
        return AppColors.warning;
      case ReservationStatus.rejected:
      case ReservationStatus.cancelled:
        return AppColors.error;
    }
  }

  Future<void> _handleCancel(BuildContext context, WidgetRef ref) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancel Reservation'),
        content: const Text(
          'Do you want to cancel this reservation? If confirmed, your seat(s) will be released.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Keep'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    if (confirm != true || !context.mounted) return;

    try {
      await ref.read(reservationActionsProvider).cancelReservation(
            reservationId: reservation.id,
            tripId: reservation.tripId,
          );
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Reservation cancelled.')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Bad state: ', '')),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Future<void> _handleReview(BuildContext context) async {
    final trip = reservation.trip;
    if (trip == null || trip.driver == null) return;
    await showDialog<bool>(
      context: context,
      builder: (_) => ReviewFormDialog(
        tripId: reservation.tripId,
        driverId: trip.driver!.id,
        driverName: trip.driver!.fullName,
        routeLabel: '${trip.origin} → ${trip.destination}',
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = reservation.trip;
    final badgeColor = _statusColor(reservation.status);
    final local = trip?.departureAt.toLocal();
    final dateTimeLabel = local == null
        ? ''
        : '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year} · ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      color: AppColors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: AppColors.surfaceStroke),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) =>
                  ReservationDetailsPage(tripId: reservation.tripId),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      trip != null
                          ? '${trip.origin} → ${trip.destination}'
                          : 'Trip #${reservation.tripId}',
                      style: AppTypography.headlineSm,
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      reservation.status.label,
                      style: AppTypography.labelSm.copyWith(color: badgeColor),
                    ),
                  ),
                ],
              ),
              if (dateTimeLabel.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(dateTimeLabel, style: AppTypography.bodySm),
              ],
              const SizedBox(height: 6),
              Text(
                '${reservation.seatsBooked} seat(s) · ${trip?.contributionDh != null ? '${trip!.contributionDh} DH' : 'Free'} · Cash (${reservation.paymentMethod})',
                style: AppTypography.bodyMd,
              ),
              if (trip?.driver != null) ...[
                const SizedBox(height: 4),
                Text(
                  'Driver: ${trip!.driver!.fullName}',
                  style: AppTypography.bodySm,
                ),
              ],
              if (reservation.canCancel ||
                  reservation.canReview ||
                  reservation.hasReviewed) ...[
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (reservation.canCancel)
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.error,
                          side: const BorderSide(color: AppColors.error),
                        ),
                        onPressed: () => _handleCancel(context, ref),
                        icon: const Icon(Icons.cancel_outlined, size: 18),
                        label: const Text('Cancel'),
                      ),
                    if (reservation.canReview)
                      FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                        ),
                        onPressed: () => _handleReview(context),
                        icon: const Icon(Icons.star_rate_rounded, size: 18),
                        label: const Text('Leave Review'),
                      ),
                    if (reservation.hasReviewed)
                      const Chip(
                        avatar: Icon(Icons.check_circle_rounded,
                            size: 16, color: AppColors.success),
                        label: Text('Reviewed'),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
