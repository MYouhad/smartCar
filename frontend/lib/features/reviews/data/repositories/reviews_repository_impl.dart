import '../../domain/entities/review.dart';
import '../../domain/repositories/reviews_repository.dart';
import '../datasources/reviews_remote_datasource.dart';

class ApiReviewsRepository implements ReviewsRepository {
  ApiReviewsRepository(this._dataSource);

  final ReviewsRemoteDataSource _dataSource;

  @override
  Future<Review> create({
    required String tripId,
    required String revieweeId,
    required int rating,
    String? comment,
  }) {
    return _dataSource.create(
      tripId: tripId,
      revieweeId: revieweeId,
      rating: rating,
      comment: comment,
    );
  }

  @override
  Future<List<Review>> listByTrip(String tripId) =>
      _dataSource.listByTrip(tripId);

  @override
  Future<List<Review>> listByUser(String userId) =>
      _dataSource.listByUser(userId);

  @override
  Future<ReviewSummary> summaryForUser(String userId) =>
      _dataSource.summaryForUser(userId);

  @override
  Future<ReviewSummary> meSummary() => _dataSource.meSummary();
}
