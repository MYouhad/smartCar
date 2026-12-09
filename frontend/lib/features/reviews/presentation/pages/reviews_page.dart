import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../providers/reviews_provider.dart';

class DriverReviewsPage extends ConsumerWidget {
  const DriverReviewsPage({
    super.key,
    required this.driverId,
    required this.driverName,
  });

  final String driverId;
  final String driverName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncSummary = ref.watch(driverReviewsProvider(driverId));

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text('Reviews · $driverName', style: AppTypography.headlineSm),
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
      ),
      body: asyncSummary.when(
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
                  onPressed: () => ref.invalidate(driverReviewsProvider(driverId)),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
        data: (summary) {
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: AppColors.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.surfaceStroke),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.warning.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.star_rounded,
                        color: AppColors.warning,
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          summary.averageRating != null
                              ? '${summary.averageRating!.toStringAsFixed(1)} / 5.0'
                              : 'No ratings yet',
                          style: AppTypography.headlineMd,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${summary.reviewCount} review${summary.reviewCount == 1 ? '' : 's'}',
                          style: AppTypography.bodySm,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              if (summary.reviews.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Center(
                    child: Text(
                      'No passenger reviews for this driver yet.',
                      style: AppTypography.bodyMd,
                    ),
                  ),
                )
              else
                ...summary.reviews.map(
                  (review) => Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    elevation: 0,
                    color: AppColors.surfaceContainerLow,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: AppColors.surfaceStroke),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  review.reviewerName,
                                  style: AppTypography.labelMd,
                                ),
                              ),
                              Row(
                                children: List.generate(
                                  5,
                                  (i) => Icon(
                                    i < review.rating
                                        ? Icons.star_rounded
                                        : Icons.star_border_rounded,
                                    size: 18,
                                    color: AppColors.warning,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (review.comment != null &&
                              review.comment!.trim().isNotEmpty) ...[
                            const SizedBox(height: 8),
                            Text(review.comment!, style: AppTypography.bodyMd),
                          ],
                          const SizedBox(height: 6),
                          Text(
                            '${review.createdAt.toLocal().year}-${review.createdAt.toLocal().month.toString().padLeft(2, '0')}-${review.createdAt.toLocal().day.toString().padLeft(2, '0')}',
                            style: AppTypography.bodySm,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}
