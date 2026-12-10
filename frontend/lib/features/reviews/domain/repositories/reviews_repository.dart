import '../entities/review.dart';

abstract interface class ReviewsRepository {
  Future<Review> create({
    required String tripId,
    required String revieweeId,
    required int rating,
    String? comment,
  });

  Future<List<Review>> listByTrip(String tripId);
  Future<List<Review>> listByUser(String userId);
  Future<ReviewSummary> summaryForUser(String userId);
  Future<ReviewSummary> meSummary();
}
