import '../entities/review.dart';

abstract interface class ReviewsRepository {
  Future<ReviewItem> createReview({
    required String tripId,
    required int rating,
    String? comment,
  });

  Future<DriverReviewsSummary> getDriverReviews(String driverId);

  Future<List<ReviewItem>> getMyReviews();
}
