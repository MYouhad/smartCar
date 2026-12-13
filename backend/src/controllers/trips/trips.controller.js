const { tripsRepository } = require('../../repositories/trips/trips.repository');

const service = require('../../services/trips/trips.service');

function tripResponse(trip) {
  const {
    origin, destination, originLatitude, originLongitude,
    destinationLatitude, destinationLongitude, departureAt, vehicleId, seats, contributionDh,
    routeDistanceKm, vehicleCategory, fuelType, fuelPriceDh,
    fuelConsumptionLPer100Km, estimatedTotalCostDh,
    confirmedPassengerCount, totalOccupants, pricingFinalizedAt, pricingHistory,
  } = trip.details;
  return {
    id: trip.id,
    status: trip.status,
    confirmedPassengerNames: trip.confirmedPassengerNames,
    details: {
      origin,
      destination,
      originLatitude,
      originLongitude,
      destinationLatitude,
      destinationLongitude,
      departureAt,
      vehicleId,
      seats,
      availableSeats: trip.details.availableSeats,
      contributionDh: contributionDh ?? null,
      routeDistanceKm,
      vehicleCategory,
      fuelType,
      fuelPriceDh,
      fuelConsumptionLPer100Km,
      estimatedTotalCostDh,
      confirmedPassengerCount,
      totalOccupants,
      pricingFinalizedAt,
      pricingHistory,
      paymentMethod: 'CASH',
      paymentTiming: 'DIRECT_BETWEEN_DRIVER_AND_PASSENGER',
    },
  };
}

async function list(req, res) {
  const trips = await tripsRepository.list(req.user.uid);
  return res.json(trips.map(tripResponse));
}

async function get(req, res) {
  const trip = await tripsRepository.find(req.user.uid, req.params.id);
  if (!trip) return res.status(404).json({ error: 'Trip not found' });
  return res.json(tripResponse(trip));
}

async function search(req, res) {
  return res.json(await tripsRepository.search(req.query, { firebaseUid: req.user?.uid }));
}

async function driverPhoto(req, res) {
  const trip = await tripsRepository.findPassengerTrip(req.params.id);
  if (!trip) return res.status(404).json({ error: 'Trip not found' });
  const photo = await require('../../services/trips/driver-photo')(trip.driver.id);
  return res.json({ photo });
}

async function searchDetails(req, res) {
  const trip = await tripsRepository.findPassengerTrip(req.params.id);
  if (!trip) return res.status(404).json({ error: 'Trip not found' });
  return res.json(trip);
}

async function create(req, res) {
  const trip = await service.publish(req.user.uid, req.body);
  if (process.env.NODE_ENV === 'development') console.debug('[trips/publish] committed', { status: trip.status, seats: trip.details.seats });
  return res.status(201).json(tripResponse(trip));
}

async function update(req, res) {
  const trip = await service.update(req.user.uid, req.params.id, req.body);
  return res.json(tripResponse(trip));
}

async function cancel(req, res) {
  const trip = await service.cancel(req.user.uid, req.params.id);
  return res.status(200).json(tripResponse(trip));
}

async function start(req, res) {
  const trip = await service.start(req.user.uid, req.params.id);
  return res.status(200).json(tripResponse(trip));
}

async function complete(req, res) {
  const trip = await service.complete(req.user.uid, req.params.id);
  return res.status(200).json(tripResponse(trip));
}

module.exports = { driverPhoto, list, get, search, searchDetails, create, update, cancel, start, complete };
