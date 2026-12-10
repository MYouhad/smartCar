abstract final class ApiEndpoints {
  static const String tripSearch = '/trips/search';
  static String tripDetails(String tripId) =>
      '/trips/${Uri.encodeComponent(tripId)}/details';

  static const String reservations = '/reservations';
  static const String myReservations = '/reservations/me';
  static String reservationById(String id) =>
      '/reservations/${Uri.encodeComponent(id)}';
  static const String driverReservationRequests = '/reservations/driver/requests';
  static const String driverIncomingReservations =
      '/reservations/driver/incoming';
  static String acceptReservation(String id) =>
      '/reservations/${Uri.encodeComponent(id)}/accept';
  static String rejectReservation(String id) =>
      '/reservations/${Uri.encodeComponent(id)}/reject';
  static String cancelReservation(String id) =>
      '/reservations/${Uri.encodeComponent(id)}/cancel';

  static const String reviews = '/reviews';
  static const String myReviews = '/reviews/me';
  static const String myReviewsSummary = '/reviews/me/summary';
  static String driverReviews(String driverId) =>
      '/reviews/driver/${Uri.encodeComponent(driverId)}';
  static String userReviews(String userId) =>
      '/reviews/user/${Uri.encodeComponent(userId)}';
  static String userReviewsSummary(String userId) =>
      '/reviews/user/${Uri.encodeComponent(userId)}/summary';
  static String tripReviews(String tripId) =>
      '/reviews/trip/${Uri.encodeComponent(tripId)}';
}
