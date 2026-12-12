import 'package:smartcar/features/home/presentation/widgets/app_drawer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
      drawer: const AppDrawer(),
      appBar: AppBar(
          leadingWidth: 96,
          leading: const DrawerNavigation(),
          title: Text(title ?? 'Reviews & Ratings')),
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
                loading: () => const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
                error: (error, _) => Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('Could not load rating summary: $error'),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              reviewsAsync.when(
                data: (reviews) => reviews.isEmpty
                    ? const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(child: Text('No reviews yet.')),
                      )
                    : Column(
                        children: reviews
                            .map((review) => _ReviewCard(review: review))
                            .toList(),
                      ),
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (error, _) => Text('Could not load reviews: $error'),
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
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Icon(Icons.star_rounded, color: Colors.amber, size: 36),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  summary.reviewCount == 0
                      ? 'No ratings yet'
                      : '${summary.averageRating.toStringAsFixed(1)} / 5.0',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(
                  '${summary.reviewCount} review${summary.reviewCount == 1 ? '' : 's'}',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ReviewCard extends StatelessWidget {
  const _ReviewCard({required this.review});
  final Review review;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    review.reviewerName?.trim().isNotEmpty == true
                        ? review.reviewerName!
                        : 'SmartCar Member',
                    style: Theme.of(context).textTheme.titleSmall,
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
              Text(review.comment!),
            ],
            if (review.createdAt != null) ...[
              const SizedBox(height: 6),
              Text(
                review.createdAt!.toLocal().toString().split('.').first,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
