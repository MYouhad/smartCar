const reviewsRepository = require('../../repositories/reviews/reviews.repository');

function reviewError(statusCode, publicMessage) {
  return Object.assign(new Error(publicMessage), { statusCode, publicMessage });
}

async function create(firebaseUid, { tripId, rating, comment }) {
  return reviewsRepository.transaction(async (transaction) => {
    const reviewerId = await reviewsRepository.resolveUserId(firebaseUid, transaction);
    const trip = await reviewsRepository.findTrip(tripId, transaction);
    if (!trip) {
      throw reviewError(404, 'Trip not found');
    }

    if (trip.driverId === reviewerId) {
      throw reviewError(403, 'Drivers cannot review their own trip');
    }

    const booking = await reviewsRepository.findEligibleBooking(tripId, reviewerId, transaction);
    if (!booking || (trip.status !== 'completed' && booking.status !== 'COMPLETED')) {
      throw reviewError(409, 'You can only review a completed trip that you joined');
    }

    const existing = await reviewsRepository.findExistingReview(tripId, reviewerId, transaction);
    if (existing) {
      throw reviewError(409, 'You have already reviewed this trip');
    }

    return reviewsRepository.createReview({
      tripId,
      bookingId: booking.id,
      reviewerId,
      driverId: trip.driverId,
      rating,
      comment,
    }, transaction);
  });
}

async function listByDriver(driverId) {
  return reviewsRepository.listByDriver(driverId);
}

async function getMySummary(firebaseUid) {
  const userId = await reviewsRepository.resolveUserId(firebaseUid);
  return reviewsRepository.listByDriver(userId);
}

async function listByTrip(tripId) {
  return reviewsRepository.listByTrip(tripId);
}

async function listMine(firebaseUid) {
  return reviewsRepository.listMine(firebaseUid);
}

module.exports = {
  create,
  listByDriver,
  getMySummary,
  listByTrip,
  listMine,
};
