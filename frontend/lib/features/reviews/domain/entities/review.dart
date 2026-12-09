class ReviewItem {
  const ReviewItem({
    required this.id,
    required this.tripId,
    required this.reviewerId,
    required this.driverId,
    required this.rating,
    required this.reviewerName,
    required this.createdAt,
    this.bookingId,
    this.comment,
  });

  final String id;
  final String tripId;
  final String? bookingId;
  final String reviewerId;
  final String driverId;
  final int rating;
  final String? comment;
  final String reviewerName;
  final DateTime createdAt;
}

class DriverReviewsSummary {
  const DriverReviewsSummary({
    required this.driverId,
    required this.reviewCount,
    required this.reviews,
    this.averageRating,
  });

  final String driverId;
  final double? averageRating;
  final int reviewCount;
  final List<ReviewItem> reviews;
}
