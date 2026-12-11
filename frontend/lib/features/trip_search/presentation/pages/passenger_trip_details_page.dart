import 'package:flutter/material.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../../reservations/presentation/pages/reservation_page.dart';
import '../../../reviews/presentation/pages/reviews_page.dart';
import '../../domain/entities/search_trips.dart';

class PassengerTripDetailsPage extends StatelessWidget {
  const PassengerTripDetailsPage({
    super.key,
    required this.trip,
  });

  final SearchTripResult trip;

  @override
  Widget build(BuildContext context) {
    final driver = trip.driver;
    final vehicle = trip.vehicle;
    final price = trip.contributionDh;
    final driverName = driver.fullName ?? 'SmartCar Driver';
    final initial =
        driverName.isNotEmpty ? driverName.characters.first.toUpperCase() : 'D';

    return Scaffold(
      backgroundColor: const Color(0xFF090710),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Ride Details',
          style: AppTypography.headlineSm.copyWith(color: Colors.white),
        ),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            _DarkCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (trip.matchScore != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0x26B4F14E),
                            borderRadius: BorderRadius.circular(999),
                            border:
                                Border.all(color: const Color(0x66B4F14E)),
                          ),
                          child: Text(
                            'Smart Match ${trip.matchScore}%',
                            style: AppTypography.labelSm.copyWith(
                              color: const Color(0xFFB4F14E),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      const Spacer(),
                      if (price != null)
                        Text(
                          '$price DH',
                          style: AppTypography.headlineMd.copyWith(
                            color: const Color(0xFFB4F14E),
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Column(
                        children: [
                          const SizedBox(height: 4),
                          Container(
                            width: 10,
                            height: 10,
                            decoration: const BoxDecoration(
                              color: Color(0xFF22C55E),
                              shape: BoxShape.circle,
                            ),
                          ),
                          Container(
                            width: 1.5,
                            height: 20,
                            color: const Color(0xFF4B437A),
                          ),
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: AppColors.primaryContainer,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              trip.origin,
                              style: AppTypography.headlineSm
                                  .copyWith(color: Colors.white),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              trip.destination,
                              style: AppTypography.headlineSm
                                  .copyWith(color: Colors.white),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Text(
                    'Departure: ${trip.departureAt.toLocal().toString().split('.').first}',
                    style: AppTypography.bodyMd
                        .copyWith(color: const Color(0xFFD6D2EE)),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Available seats: ${trip.availableSeats} / ${trip.capacity}',
                    style: AppTypography.bodyMd
                        .copyWith(color: const Color(0xFFA7A1C4)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _DarkCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 20,
                        backgroundColor: AppColors.primary,
                        child: Text(
                          initial,
                          style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700),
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
                                    driverName,
                                    style: AppTypography.labelMd
                                        .copyWith(color: Colors.white),
                                  ),
                                ),
                                if (driver.universityVerified) ...[
                                  const SizedBox(width: 6),
                                  const Icon(Icons.verified_rounded,
                                      size: 16, color: Color(0xFF22C55E)),
                                ],
                              ],
                            ),
                            if (driver.university?.isNotEmpty == true)
                              Text(
                                driver.university!,
                                style: AppTypography.bodySm
                                    .copyWith(color: const Color(0xFFA7A1C4)),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (driver.id?.isNotEmpty == true) ...[
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: const BorderSide(color: Color(0xFF3A3263)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => ReviewsPage(
                                userId: driver.id!,
                                title: driver.fullName != null
                                    ? '${driver.fullName} — Reviews'
                                    : 'Driver Reviews',
                              ),
                            ),
                          );
                        },
                        icon: const Icon(Icons.star_outline_rounded,
                            color: Colors.amber),
                        label: const Text('View driver reviews'),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (vehicle != null) ...[
              const SizedBox(height: 12),
              _DarkCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Vehicle',
                        style: AppTypography.labelMd
                            .copyWith(color: Colors.white)),
                    const SizedBox(height: 6),
                    Text(
                      '${vehicle.make} ${vehicle.model}${vehicle.year != null ? ' (${vehicle.year})' : ''}',
                      style: AppTypography.bodyMd
                          .copyWith(color: const Color(0xFFD6D2EE)),
                    ),
                    if (vehicle.color?.isNotEmpty == true)
                      Text(
                        'Color: ${vehicle.color}',
                        style: AppTypography.bodySm
                            .copyWith(color: const Color(0xFFA7A1C4)),
                      ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            _DarkCard(
              child: Row(
                children: [
                  const Icon(Icons.payments_outlined,
                      color: Color(0xFFB4F14E)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Payment: ${trip.paymentMethod}',
                            style: AppTypography.labelMd
                                .copyWith(color: Colors.white)),
                        const SizedBox(height: 2),
                        Text(
                          'Pay the driver directly in cash outside the app. SmartCar does not process this payment.',
                          style: AppTypography.bodySm
                              .copyWith(color: const Color(0xFFA7A1C4)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: const Color(0xFFB4F14E),
                  foregroundColor: const Color(0xFF090710),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: trip.availableSeats > 0
                    ? () {
                        Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => ReservationPage(
                              tripId: trip.id,
                              routeLabel:
                                  '${trip.origin} -> ${trip.destination}',
                              maximumSeats: trip.availableSeats,
                            ),
                          ),
                        );
                      }
                    : null,
                child: const Text(
                  'Request reservation',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DarkCard extends StatelessWidget {
  const _DarkCard({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF17132B),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF2E284D)),
      ),
      child: child,
    );
  }
}
