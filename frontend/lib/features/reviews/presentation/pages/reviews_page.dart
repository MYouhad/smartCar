import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_typography.dart';
import '../../domain/entities/review.dart';
import '../providers/reviews_provider.dart';

class ReviewsPage extends ConsumerWidget {
  const ReviewsPage({
    super.key,
    required this.userId,
    this.title,
  });

  final String userId;
  final String? title;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final summaryAsync = ref.watch(userReviewSummaryProvider(userId));
    final reviewsAsync = ref.watch(userReviewsProvider(userId));

    return Scaffold(
      backgroundColor: const Color(0xFF090710),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Text(
          title ?? 'Reviews & Ratings',
          style: AppTypography.headlineSm.copyWith(color: Colors.white),
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(userReviewSummaryProvider(userId));
            ref.invalidate(userReviewsProvider(userId));
          },
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              summaryAsync.when(
                data: (summary) => _SummaryCard(summary: summary),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => Text(
                  'Could not load rating summary: $error',
                  style: const TextStyle(color: Colors.redAccent),
                ),
              ),
              const SizedBox(height: 16),
              reviewsAsync.when(
                data: (reviews) => reviews.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child: Text(
                            'No reviews yet.',
                            style: AppTypography.bodyMd
                                .copyWith(color: const Color(0xFFA7A1C4)),
                          ),
                        ),
                      )
                    : Column(
                        children: reviews
                            .map((review) => _ReviewCard(review: review))
                            .toList(),
                      ),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => Text(
                  'Could not load reviews: $error',
                  style: const TextStyle(color: Colors.redAccent),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.summary});
  final ReviewSummary summary;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF282058), Color(0xFF17132B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF3E3570)),
      ),
      child: Row(
        children: [
          const Icon(Icons.star_rounded, color: Colors.amber, size: 40),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                summary.reviewCount == 0
                    ? 'No ratings yet'
                    : '${summary.averageRating.toStringAsFixed(1)} / 5.0',
                style: AppTypography.headlineMd.copyWith(color: Colors.white),
              ),
              Text(
                '${summary.reviewCount} review${summary.reviewCount == 1 ? '' : 's'}',
                style: AppTypography.bodySm
                    .copyWith(color: const Color(0xFFBDB8D9)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.review});
  final Review review;

  @override
  Widget build(BuildContext context) {
    final reviewer = review.reviewerName?.trim().isNotEmpty == true
        ? review.reviewerName!
        : 'SmartCar Member';
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFF17132B),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFF2E284D)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: AppColors.primary,
                child: Text(
                  reviewer.characters.first.toUpperCase(),
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  reviewer,
                  style: AppTypography.labelMd.copyWith(color: Colors.white),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(
                  5,
                  (i) => Icon(
                    i < review.rating
                        ? Icons.star_rounded
                        : Icons.star_border_rounded,
                    color: Colors.amber,
                    size: 18,
                  ),
                ),
              ),
            ],
          ),
          if (review.comment?.trim().isNotEmpty == true) ...[
            const SizedBox(height: 8),
            Text(
              review.comment!,
              style: AppTypography.bodyMd
                  .copyWith(color: const Color(0xFFD6D2EE)),
            ),
          ],
          if (review.createdAt != null) ...[
            const SizedBox(height: 6),
            Text(
              review.createdAt!.toLocal().toString().split('.').first,
              style: AppTypography.bodySm
                  .copyWith(color: const Color(0xFFA7A1C4)),
            ),
          ],
        ],
      ),
    );
  }
}
