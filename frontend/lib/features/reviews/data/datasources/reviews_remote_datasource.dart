import 'package:dio/dio.dart';

import '../../../../core/constants/api_endpoints.dart';
import '../../domain/entities/review.dart';
import '../models/review_model.dart';

class ReviewsRemoteDatasource {
  ReviewsRemoteDatasource(this._dio, this._getIdToken);

  final Dio _dio;
  final Future<String?> Function() _getIdToken;

  Future<Options> _authorization() async {
    final token = await _getIdToken();
    if (token == null || token.isEmpty) {
      throw StateError('Please sign in again to manage reviews.');
    }
    return Options(headers: {'Authorization': 'Bearer $token'});
  }

  Future<ReviewItem> createReview({
    required String tripId,
    required int rating,
    String? comment,
  }) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        ApiEndpoints.reviews,
        data: {
          'tripId': tripId,
          'rating': rating,
          'comment': comment?.trim().isEmpty == true ? null : comment?.trim(),
        },
        options: await _authorization(),
      );
      return ReviewModel.fromJson(response.data!);
    } on DioException catch (error) {
      throw StateError(_extractErrorMessage(error));
    }
  }

  Future<DriverReviewsSummary> getDriverReviews(String driverId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        ApiEndpoints.driverReviews(driverId),
        options: await _authorization(),
      );
      return ReviewModel.driverSummaryFromJson(response.data!);
    } on DioException catch (error) {
      throw StateError(_extractErrorMessage(error));
    }
  }

  Future<List<ReviewItem>> getMyReviews() async {
    try {
      final response = await _dio.get<List<dynamic>>(
        ApiEndpoints.myReviews,
        options: await _authorization(),
      );
      return (response.data ?? const [])
          .map((item) => ReviewModel.fromJson(item as Map<String, dynamic>))
          .toList();
    } on DioException catch (error) {
      throw StateError(_extractErrorMessage(error));
    }
  }

  static String _extractErrorMessage(DioException error) {
    final data = error.response?.data;
    if (data is Map<String, dynamic>) {
      final err = data['error'];
      if (err is String && err.isNotEmpty) return err;
      if (err is List && err.isNotEmpty) return err.first.toString();
    }
    return error.message ?? 'Unexpected network error.';
  }
}
