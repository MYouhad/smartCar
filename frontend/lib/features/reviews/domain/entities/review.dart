class Review {
  const Review({
    required this.id,
    required this.tripId,
    required this.reviewerId,
    required this.revieweeId,
    required this.rating,
    required this.comment,
    required this.createdAt,
    this.reviewerName,
    this.revieweeName,
  });

  final String id;
  final String tripId;
  final String reviewerId;
  final String revieweeId;
  final int rating;
  final String? comment;
  final DateTime? createdAt;
  final String? reviewerName;
  final String? revieweeName;
}

class ReviewSummary {
  const ReviewSummary({
    required this.averageRating,
    required this.reviewCount,
  });

  final double averageRating;
  final int reviewCount;
}
