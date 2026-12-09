import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/network/dio_client.dart';
import '../../../../core/services/firebase_auth_service.dart';
import '../../../reservations/presentation/providers/reservation_provider.dart';
import '../../../trip_search/presentation/providers/trip_search_provider.dart';
import '../../data/datasources/reviews_remote_datasource.dart';
import '../../data/repositories/reviews_repository_impl.dart';
import '../../domain/entities/review.dart';
import '../../domain/repositories/reviews_repository.dart';

final reviewsRepositoryProvider = Provider<ReviewsRepository>((ref) {
  return ReviewsRepositoryImpl(
    ReviewsRemoteDatasource(
      ref.watch(driverApiDioProvider),
      FirebaseAuthService().getIdToken,
    ),
  );
});

final driverReviewsProvider =
    FutureProvider.autoDispose.family<DriverReviewsSummary, String>(
  (ref, driverId) {
    return ref.watch(reviewsRepositoryProvider).getDriverReviews(driverId);
  },
);

final myReviewsProvider = FutureProvider.autoDispose<List<ReviewItem>>((ref) {
  return ref.watch(reviewsRepositoryProvider).getMyReviews();
});

class ReviewActions {
  ReviewActions(this._ref);

  final Ref _ref;

  Future<ReviewItem> submitReview({
    required String tripId,
    required String driverId,
    required int rating,
    String? comment,
  }) async {
    final result = await _ref.read(reviewsRepositoryProvider).createReview(
          tripId: tripId,
          rating: rating,
          comment: comment,
        );
    _ref.invalidate(historyReservationsProvider);
    _ref.invalidate(allReservationsProvider);
    _ref.invalidate(myReviewsProvider);
    _ref.invalidate(driverReviewsProvider(driverId));
    _ref.invalidate(tripDetailsProvider(tripId));
    _ref.invalidate(tripSearchResultsProvider);
    return result;
  }
}

final reviewActionsProvider = Provider<ReviewActions>((ref) {
  return ReviewActions(ref);
});
