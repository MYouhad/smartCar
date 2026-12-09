import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../reservations/presentation/pages/reservation_details_page.dart';
import '../../domain/entities/search_trips.dart';
import '../../domain/entities/trip_search_filter.dart';
import '../providers/trip_search_provider.dart';
import 'trip_filter_sheet.dart';

class TripSearchPage extends ConsumerStatefulWidget {
  const TripSearchPage({super.key});

  @override
  ConsumerState<TripSearchPage> createState() => _TripSearchPageState();
}

class _TripSearchPageState extends ConsumerState<TripSearchPage> {
  late final TextEditingController _originController;
  late final TextEditingController _destinationController;

  @override
  void initState() {
    super.initState();
    final current = ref.read(tripSearchFilterProvider);
    _originController = TextEditingController(text: current.origin);
    _destinationController = TextEditingController(text: current.destination);
  }

  @override
  void dispose() {
    _originController.dispose();
    _destinationController.dispose();
    super.dispose();
  }

  void _applyTextSearch() {
    final current = ref.read(tripSearchFilterProvider);
    ref.read(tripSearchFilterProvider.notifier).state = current.copyWith(
      origin: _originController.text.trim(),
      destination: _destinationController.text.trim(),
    );
  }

  Future<void> _openFilterSheet() async {
    final current = ref.read(tripSearchFilterProvider);
    final updated = await showModalBottomSheet<TripSearchFilter>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => TripFilterSheet(initialFilter: current),
    );
    if (updated != null) {
      ref.read(tripSearchFilterProvider.notifier).state = updated;
    }
  }

  void _clearAll() {
    _originController.clear();
    _destinationController.clear();
    ref.read(tripSearchFilterProvider.notifier).state = const TripSearchFilter();
  }

  @override
  Widget build(BuildContext context) {
    final filter = ref.watch(tripSearchFilterProvider);
    final asyncTrips = ref.watch(tripSearchResultsProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text('Find a Ride', style: AppTypography.headlineSm),
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        actions: [
          if (filter.hasActiveFilters)
            TextButton(
              onPressed: _clearAll,
              child: const Text('Clear'),
            ),
          IconButton(
            onPressed: _openFilterSheet,
            icon: const Icon(Icons.tune_rounded),
            tooltip: 'Filters',
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.surfaceStroke),
              ),
              child: Column(
                children: [
                  TextField(
                    controller: _originController,
                    textInputAction: TextInputAction.next,
                    onSubmitted: (_) => _applyTextSearch(),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.trip_origin_rounded),
                      hintText: 'Departure (e.g. Agadir Centre)',
                      filled: true,
                      fillColor: AppColors.surfaceContainerLow,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _destinationController,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _applyTextSearch(),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.location_on_rounded),
                      hintText: 'Destination (e.g. Campus Ibn Zohr)',
                      filled: true,
                      fillColor: AppColors.surfaceContainerLow,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _applyTextSearch,
                          icon: const Icon(Icons.search_rounded),
                          label: const Text('Search Trips'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      OutlinedButton.icon(
                        onPressed: _openFilterSheet,
                        icon: const Icon(Icons.filter_list_rounded),
                        label: const Text('Filters'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: asyncTrips.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (err, _) => Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline_rounded,
                          size: 40, color: AppColors.error),
                      const SizedBox(height: 12),
                      Text(
                        err.toString().replaceFirst('Bad state: ', ''),
                        textAlign: TextAlign.center,
                        style: AppTypography.bodyMd,
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () =>
                            ref.invalidate(tripSearchResultsProvider),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              ),
              data: (trips) {
                if (trips.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.directions_car_outlined,
                              size: 48, color: AppColors.outline),
                          const SizedBox(height: 12),
                          Text(
                            'No matching trips found',
                            style: AppTypography.headlineSm,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Try adjusting your route or filter criteria.',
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
                    ref.invalidate(tripSearchResultsProvider);
                    await ref.read(tripSearchResultsProvider.future);
                  },
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    itemCount: trips.length,
                    itemBuilder: (context, index) => _TripSearchCard(
                      trip: trips[index],
                      onTap: () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                ReservationDetailsPage(tripId: trips[index].id),
                          ),
                        );
                      },
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _TripSearchCard extends StatelessWidget {
  const _TripSearchCard({
    required this.trip,
    required this.onTap,
  });

  final SearchTripItem trip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final local = trip.departureAt.toLocal();
    final dateStr =
        '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
    final timeStr =
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';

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
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${trip.origin} → ${trip.destination}',
                      style: AppTypography.headlineSm,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: AppColors.primaryFixed,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      trip.contributionDh != null
                          ? '${trip.contributionDh} DH'
                          : 'Free',
                      style: AppTypography.labelMd
                          .copyWith(color: AppColors.onPrimaryFixedVariant),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  _MetaChip(
                    icon: Icons.calendar_today_rounded,
                    label: '$dateStr · $timeStr',
                  ),
                  _MetaChip(
                    icon: Icons.event_seat_rounded,
                    label:
                        '${trip.availableSeats} seat${trip.availableSeats == 1 ? '' : 's'} left',
                  ),
                  const _MetaChip(
                    icon: Icons.payments_outlined,
                    label: 'Cash',
                  ),
                ],
              ),
              if (trip.driver != null) ...[
                const Divider(height: 20, color: AppColors.surfaceStroke),
                Row(
                  children: [
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: AppColors.primaryFixed,
                      child: Text(
                        trip.driver!.fullName.isNotEmpty
                            ? trip.driver!.fullName[0].toUpperCase()
                            : 'D',
                        style: AppTypography.labelMd
                            .copyWith(color: AppColors.primary),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  trip.driver!.fullName,
                                  style: AppTypography.labelMd,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (trip.driver!.universityVerified) ...[
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.verified_rounded,
                                  size: 15,
                                  color: AppColors.success,
                                ),
                              ],
                            ],
                          ),
                          if (trip.vehicle != null)
                            Text(
                              '${trip.vehicle!.displayLabel} · ${trip.vehicle!.color}',
                              style: AppTypography.bodySm,
                            ),
                        ],
                      ),
                    ),
                    if (trip.driver!.averageRating != null)
                      Row(
                        children: [
                          const Icon(Icons.star_rounded,
                              size: 18, color: AppColors.warning),
                          const SizedBox(width: 3),
                          Text(
                            trip.driver!.averageRating!.toStringAsFixed(1),
                            style: AppTypography.labelMd,
                          ),
                        ],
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

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: AppColors.onSurfaceVariant),
        const SizedBox(width: 4),
        Text(label, style: AppTypography.bodySm),
      ],
    );
  }
}
