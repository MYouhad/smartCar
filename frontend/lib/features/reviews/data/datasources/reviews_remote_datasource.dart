import 'package:dio/dio.dart';

import '../../../../core/services/firebase_auth_service.dart';
import '../../domain/entities/review.dart';

class ReviewsRemoteDataSource {
  ReviewsRemoteDataSource(this._dio, FirebaseAuthService auth)
      : _getIdToken = auth.getIdToken;

  final Dio _dio;
  final Future<String?> Function() _getIdToken;

  Future<Options> _authorization() async {
    final token = await _getIdToken();
    if (token == null || token.isEmpty) {
      throw StateError('Sign in again to use reviews.');
    }
    return Options(headers: {'Authorization': 'Bearer $token'});
  }

  Future<Review> create({
    required String tripId,
    required String revieweeId,
    required int rating,
    String? comment,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/reviews',
      data: {
        'tripId': tripId,
        'revieweeId': revieweeId,
        'rating': rating,
        'comment': comment?.trim() ?? '',
      },
      options: await _authorization(),
    );
    return _decode(response.data!);
  }

  Future<List<Review>> listByTrip(String tripId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/reviews/trip/${Uri.encodeComponent(tripId)}',
      options: await _authorization(),
    );
    final values = response.data?['reviews'] as List<dynamic>? ?? const [];
    return values
        .map((value) => _decode(value as Map<String, dynamic>))
        .toList();
  }

  Future<List<Review>> listByUser(String userId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/reviews/user/${Uri.encodeComponent(userId)}',
      options: await _authorization(),
    );
    final values = response.data?['reviews'] as List<dynamic>? ?? const [];
    return values
        .map((value) => _decode(value as Map<String, dynamic>))
        .toList();
  }

  Future<ReviewSummary> summaryForUser(String userId) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/reviews/user/${Uri.encodeComponent(userId)}/summary',
      options: await _authorization(),
    );
    return _summary(response.data!);
  }

  Future<ReviewSummary> meSummary() async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/reviews/me/summary',
      options: await _authorization(),
    );
    return _summary(response.data!);
  }

  ReviewSummary _summary(Map<String, dynamic> value) {
    return ReviewSummary(
      averageRating: (value['averageRating'] as num? ?? 0).toDouble(),
      reviewCount: (value['reviewCount'] as num? ?? 0).toInt(),
    );
  }

  Review _decode(Map<String, dynamic> value) {
    final reviewer = value['reviewer'] as Map<String, dynamic>?;
    final reviewee = value['reviewee'] as Map<String, dynamic>?;
    return Review(
      id: value['id'] as String,
      tripId: value['tripId'] as String,
      reviewerId: value['reviewerId'] as String,
      revieweeId: value['revieweeId'] as String,
      rating: (value['rating'] as num).toInt(),
      comment: value['comment'] as String?,
      createdAt: DateTime.tryParse(value['createdAt']?.toString() ?? ''),
      reviewerName: reviewer?['fullName'] as String?,
      revieweeName: reviewee?['fullName'] as String?,
    );
  }
}
