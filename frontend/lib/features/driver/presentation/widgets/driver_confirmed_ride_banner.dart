import '../../../../app/theme/app_colors.dart';
import 'package:flutter/material.dart';

/// Compact Premium Dark Purple card linking to the Driver "Trajet confirmé" screen.
class DriverConfirmedRideBanner extends StatelessWidget {
  const DriverConfirmedRideBanner({
    super.key,
    required this.reservation,
    required this.onTap,
    this.totalConfirmed = 1,
  });

  final Map<String, dynamic> reservation;
  final VoidCallback onTap;
  final int totalConfirmed;

  @override
  Widget build(BuildContext context) {
    final passenger = reservation['passenger'] as Map?;
    final trip = reservation['trip'] as Map?;
    final passengerName =
        (passenger?['fullName'] as String?)?.trim().isNotEmpty == true
            ? (passenger!['fullName'] as String).trim()
            : 'Passager';
    final origin =
        (reservation['pickup_address'] as String?)?.trim().isNotEmpty == true
            ? (reservation['pickup_address'] as String).trim()
            : (trip?['origin'] as String? ?? '');
    final destination =
        (reservation['destination_address'] as String?)?.trim().isNotEmpty ==
                true
            ? (reservation['destination_address'] as String).trim()
            : (trip?['destination'] as String? ?? '');
    final seats = (reservation['seatsBooked'] as num?)?.toInt() ?? 1;
    final acceptedPrice = (reservation['accepted_price'] as num?)?.toDouble();
    final contribution =
        acceptedPrice ?? ((trip?['contributionDh'] as num?)?.toDouble() ?? 0);
    final total = contribution * seats;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.surfaceContainerLow,
                AppColors.surfaceContainerLowest
              ],
            ),
            borderRadius: BorderRadius.circular(20),
            border:
                Border.all(color: AppColors.secondary.withValues(alpha: 0.5)),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.2),
                blurRadius: 16,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Icon(
                  Icons.verified_rounded,
                  color: AppColors.inversePrimary,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Flexible(
                          child: Text(
                            'Trajet confirmé',
                            style: TextStyle(
                              color: AppColors.inversePrimary,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        if (totalConfirmed > 1) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceContainerHigh,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '+${totalConfirmed - 1}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$passengerName · ${total.toStringAsFixed(2)} DH',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (origin.isNotEmpty || destination.isNotEmpty)
                      Text(
                        '$origin → $destination · $seats place${seats > 1 ? 's' : ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: AppColors.onSurfaceVariant,
                          fontSize: 12,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.inversePrimary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
