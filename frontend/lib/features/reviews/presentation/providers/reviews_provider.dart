import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../data/datasources/reviews_remote_datasource.dart';
import '../../data/repositories/reviews_repository_impl.dart';
import '../../domain/entities/review.dart';
import '../../domain/repositories/reviews_repository.dart';

final reviewsRepositoryProvider = Provider<ReviewsRepository>((ref) {
  final dataSource = ReviewsRemoteDataSource(
    ref.watch(driverApiDioProvider),
    FirebaseAuthService(),
  );
  return ApiReviewsRepository(dataSource);
});

final tripReviewsProvider =
    FutureProvider.autoDispose.family<List<Review>, String>((ref, tripId) {
  return ref.watch(reviewsRepositoryProvider).listByTrip(tripId);
});

final myReviewSummaryProvider =
    FutureProvider.autoDispose<ReviewSummary>((ref) {
  return ref.watch(reviewsRepositoryProvider).meSummary();
});

final userReviewsProvider =
    FutureProvider.autoDispose.family<List<Review>, String>((ref, userId) {
  return ref.watch(reviewsRepositoryProvider).listByUser(userId);
});

final userReviewSummaryProvider =
    FutureProvider.autoDispose.family<ReviewSummary, String>((ref, userId) {
  return ref.watch(reviewsRepositoryProvider).summaryForUser(userId);
});
