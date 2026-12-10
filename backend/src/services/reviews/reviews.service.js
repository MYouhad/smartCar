const repository = require('../../repositories/reviews/reviews.repository');

module.exports = {
  create: (firebaseUid, body) => repository.create(firebaseUid, body),
  listByTrip: (tripId) => repository.listByTrip(tripId),
  listByUser: (userId) => repository.listByUser(userId),
  summaryForUser: (userId) => repository.summaryForUser(userId),
  meSummary: (firebaseUid) => repository.meSummary(firebaseUid),
};
