const tripSearchRepository = require('../../repositories/trips/trip_search.repository');

async function search(firebaseUid, filters) {
  return tripSearchRepository.searchPublishedTrips(firebaseUid, filters);
}

async function getDetails(firebaseUid, tripId) {
  const details = await tripSearchRepository.getPassengerTripDetails(firebaseUid, tripId);
  if (!details) {
    throw Object.assign(new Error('Trip not found'), {
      statusCode: 404,
      publicMessage: 'Trip not found',
    });
  }
  return details;
}

module.exports = { search, getDetails };
