import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../trip_search/presentation/pages/trip_search_page.dart';
import '../../../trip_search/presentation/providers/trip_search_provider.dart';
import '../providers/reservation_provider.dart';
import 'reservation_details_page.dart';
import 'reservation_page.dart';

class PassengerDashboardView extends ConsumerWidget {
  const PassengerDashboardView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncUpcoming = ref.watch(upcomingReservationsProvider);
    final asyncTrips = ref.watch(tripSearchResultsProvider);

    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(upcomingReservationsProvider);
        ref.invalidate(tripSearchResultsProvider);
      },
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text('Find a campus ride', style: AppTypography.headlineLg),
          const SizedBox(height: 6),
          Text(
            'Search available university rides, reserve seats, and track your bookings.',
            style: AppTypography.bodyMd,
          ),
          const SizedBox(height: 18),

          // Search CTA Card
          InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const TripSearchPage(),
                ),
              );
            },
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.primary, AppColors.secondary],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.search_rounded,
                      color: Colors.white,
                      size: 26,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Search & Filter Trips',
                          style: AppTypography.headlineSm
                              .copyWith(color: Colors.white),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Filter by departure, destination, date, time, price & seats',
                          style: AppTypography.bodySm.copyWith(
                            color: Colors.white.withValues(alpha: 0.9),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Icon(
                    Icons.arrow_forward_ios_rounded,
                    color: Colors.white,
                    size: 16,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),

          // Quick Actions Row
          Row(
            children: [
              Expanded(
                child: _QuickActionCard(
                  icon: Icons.event_available_rounded,
                  title: 'My Reservations',
                  subtitle: 'Upcoming & status',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ReservationPage(initialTabIndex: 0),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _QuickActionCard(
                  icon: Icons.history_rounded,
                  title: 'Ride History',
                  subtitle: 'Completed & reviews',
                  onTap: () {
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const ReservationPage(initialTabIndex: 1),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Cash Payment Info Banner
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: AppColors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.surfaceStroke),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.payments_outlined,
                  color: AppColors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Cash payment only: pay your contribution directly to the driver in person. No in-app or card payment.',
                    style: AppTypography.bodySm,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),

          // Upcoming Reservations Section
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Upcoming Reservations', style: AppTypography.headlineSm),
              TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ReservationPage(initialTabIndex: 0),
                    ),
                  );
                },
                child: const Text('See all'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          asyncUpcoming.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (_, __) => Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                'Unable to load reservations right now.',
                style: AppTypography.bodySm,
              ),
            ),
            data: (reservations) {
              if (reservations.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    'No upcoming reservations yet.',
                    style: AppTypography.bodyMd,
                  ),
                );
              }
              return Column(
                children: reservations.take(2).map((res) {
                  final trip = res.trip;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    elevation: 0,
                    color: AppColors.surfaceContainerLowest,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: AppColors.surfaceStroke),
                    ),
                    child: ListTile(
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                ReservationDetailsPage(tripId: res.tripId),
                          ),
                        );
                      },
                      leading: const Icon(Icons.directions_car_rounded,
                          color: AppColors.primary),
                      title: Text(
                        trip != null
                            ? '${trip.origin} → ${trip.destination}'
                            : 'Trip #${res.tripId}',
                        style: AppTypography.labelMd,
                      ),
                      subtitle: Text(
                        '${res.status.label} · ${res.seatsBooked} seat(s)',
                        style: AppTypography.bodySm,
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                    ),
                  );
                }).toList(),
              );
            },
          ),
          const SizedBox(height: 22),

          // Available Trips Preview
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Available Rides', style: AppTypography.headlineSm),
              TextButton(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const TripSearchPage(),
                    ),
                  );
                },
                child: const Text('Browse all'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          asyncTrips.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (_, __) => Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                'Unable to load available trips right now.',
                style: AppTypography.bodySm,
              ),
            ),
            data: (trips) {
              if (trips.isEmpty) {
                return Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    'No trips available yet. Check back soon!',
                    style: AppTypography.bodyMd,
                  ),
                );
              }
              return Column(
                children: trips.take(3).map((trip) {
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    elevation: 0,
                    color: AppColors.surfaceContainerLowest,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: AppColors.surfaceStroke),
                    ),
                    child: ListTile(
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                ReservationDetailsPage(tripId: trip.id),
                          ),
                        );
                      },
                      leading: const Icon(Icons.route_rounded,
                          color: AppColors.brandIndigo),
                      title: Text(
                        '${trip.origin} → ${trip.destination}',
                        style: AppTypography.labelMd,
                      ),
                      subtitle: Text(
                        '${trip.availableSeats} seat(s) left · ${trip.contributionDh != null ? '${trip.contributionDh} DH' : 'Free'} · Cash',
                        style: AppTypography.bodySm,
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  const _QuickActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.surfaceStroke),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, color: AppColors.primary, size: 24),
            const SizedBox(height: 10),
            Text(title, style: AppTypography.labelMd),
            const SizedBox(height: 2),
            Text(subtitle, style: AppTypography.bodySm),
          ],
        ),
      ),
    );
  }
}
