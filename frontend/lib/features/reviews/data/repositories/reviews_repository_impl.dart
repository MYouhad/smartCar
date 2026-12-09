import '../../domain/entities/review.dart';
import '../../domain/repositories/reviews_repository.dart';
import '../datasources/reviews_remote_datasource.dart';

class ReviewsRepositoryImpl implements ReviewsRepository {
  ReviewsRepositoryImpl(this._datasource);

  final ReviewsRemoteDatasource _datasource;

  @override
  Future<ReviewItem> createReview({
    required String tripId,
    required int rating,
    String? comment,
  }) {
    return _datasource.createReview(
      tripId: tripId,
      rating: rating,
      comment: comment,
    );
  }

  @override
  Future<DriverReviewsSummary> getDriverReviews(String driverId) {
    return _datasource.getDriverReviews(driverId);
  }

  @override
  Future<List<ReviewItem>> getMyReviews() {
    return _datasource.getMyReviews();
  }
}
