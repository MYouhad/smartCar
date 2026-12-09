import '../../domain/entities/review.dart';

class ReviewModel {
  static ReviewItem fromJson(Map<String, dynamic> json) {
    return ReviewItem(
      id: json['id'] as String,
      tripId: json['tripId'] as String,
      bookingId: json['bookingId'] as String?,
      reviewerId: json['reviewerId'] as String,
      driverId: json['driverId'] as String,
      rating: (json['rating'] as num).toInt(),
      comment: json['comment'] as String?,
      reviewerName: json['reviewerName'] as String? ?? 'Student',
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }

  static DriverReviewsSummary driverSummaryFromJson(Map<String, dynamic> json) {
    final reviewsRaw = json['reviews'] as List<dynamic>? ?? const [];
    return DriverReviewsSummary(
      driverId: json['driverId'] as String,
      averageRating: (json['averageRating'] as num?)?.toDouble(),
      reviewCount: (json['reviewCount'] as num?)?.toInt() ?? 0,
      reviews: reviewsRaw
          .map((item) => fromJson(item as Map<String, dynamic>))
          .toList(),
    );
  }
}
