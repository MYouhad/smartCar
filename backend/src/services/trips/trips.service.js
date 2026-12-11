const vehicles = require('../../repositories/vehicles/vehicles.repository');
const { tripsRepository } = require('../../repositories/trips/trips.repository');
const { clearTripLocation, notifyTripEndedSafely } = require('../../modules/live-trip-location/live-trip-location.cleanup');

function tripError(statusCode, publicMessage) {
  return Object.assign(new Error(publicMessage), { statusCode, publicMessage });
}

async function lockVehicle(ownerId, vehicleId, transaction) {
  const vehicle = await vehicles.find(ownerId, vehicleId, {
    transaction, includeImages: false,
  });
  if (!vehicle) throw tripError(404, 'Vehicle not found');
  return vehicle;
}

function requireApprovedVehicle(vehicle) {
  if (vehicle.verificationStatus !== 'APPROVED') {
    throw tripError(409, 'Vehicle must be approved');
  }
}

// When both rows are needed, lock vehicles before the trip, like admin rejection.
async function withTripVehicles(ownerId, id, replacementId, operation) {
  const initial = await tripsRepository.find(ownerId, id);
  if (!initial) throw tripError(404, 'Trip not found');
  const originalId = initial.details.vehicleId;
  const targetId = replacementId ?? originalId;
  return tripsRepository.transaction(async (transaction) => {
    const locked = new Map();
    for (const vehicleId of [...new Set([originalId, targetId])].sort()) {
      locked.set(vehicleId, await lockVehicle(ownerId, vehicleId, transaction));
    }
    const trip = await tripsRepository.find(ownerId, id, transaction);
    if (!trip) throw tripError(404, 'Trip not found');
    if (trip.details.vehicleId !== originalId) {
      throw tripError(409, 'Trip vehicle changed. Please retry');
    }
    return operation(trip, locked.get(targetId), transaction);
  });
}

function validateTripDetails(details, vehicle) {
  if (details.origin.toLowerCase() === details.destination.toLowerCase()) {
    throw tripError(400, 'Origin and destination must be different');
  }

  if (details.seats > vehicle.passengerCapacity) {
    throw tripError(400, 'Seats cannot exceed the vehicle passenger capacity');
  }
  if (Date.parse(details.departureAt) <= Date.now()) {
    throw tripError(400, 'Departure must be in the future');
  }
}

function publish(ownerId, details) {
  return tripsRepository.transaction(async (transaction) => {
    const vehicle = await lockVehicle(ownerId, details.vehicleId, transaction);
    requireApprovedVehicle(vehicle);
    validateTripDetails(details, vehicle);
    return tripsRepository.create(ownerId, {
      ...details,
      contributionDh: details.contributionDh || null,
    }, transaction);
  });
}

function withOwnedTrip(ownerId, id, operation) {
  return tripsRepository.transaction(async (transaction) => {
    const trip = await tripsRepository.find(ownerId, id, transaction);
    if (!trip) throw tripError(404, 'Trip not found');
    return operation(trip, transaction);
  });
}

function requireUpcomingTrip(trip, action) {
  if (trip.status !== 'published' || Date.parse(trip.details.departureAt) <= Date.now()) {
    throw tripError(409, `Only published trips with a future departure can be ${action}`);
  }
}

function update(ownerId, id, changes) {
  return withTripVehicles(ownerId, id, changes.vehicleId, (trip, vehicle, transaction) => {
    requireUpcomingTrip(trip, 'modified');
    const details = { ...trip.details, ...changes };
    if (details.vehicleId !== trip.details.vehicleId) requireApprovedVehicle(vehicle);
    validateTripDetails(details, vehicle);
    if (details.seats < trip.details.confirmedSeats) {
      throw tripError(409, 'Seats cannot be lower than the confirmed reservations');
    }
    return tripsRepository.update(ownerId, id, {
      origin: details.origin,
      destination: details.destination,
      departureAt: details.departureAt,
      vehicleId: details.vehicleId,
      seats: details.seats,
      contributionDh: details.contributionDh || null,
    }, transaction);
  });
}

function cancel(ownerId, id) {
  return withOwnedTrip(ownerId, id, async (trip, transaction) => {
    requireUpcomingTrip(trip, 'cancelled');
    await clearTripLocation(id, transaction);
    return tripsRepository.setStatus(ownerId, id, 'cancelled', transaction);
  }).then(async (trip) => { await notifyTripEndedSafely(id); return trip; });
}

function start(ownerId, id) {
  return withTripVehicles(ownerId, id, undefined, (trip, vehicle, transaction) => {
    const departureReached = Date.parse(trip.details.departureAt) <= Date.now();
    if (trip.status !== 'published' || !departureReached) {
      throw tripError(409, 'Only published trips at or after their scheduled departure can be started');
    }
    requireApprovedVehicle(vehicle);
    return tripsRepository.setStatus(ownerId, id, 'in_progress', transaction);
  });
}

function complete(ownerId, id) {
  return withOwnedTrip(ownerId, id, async (trip, transaction) => {
    if (trip.status !== 'in_progress') {
      throw tripError(409, 'Only trips in progress can be completed');
    }
    await clearTripLocation(id, transaction);
    return tripsRepository.setStatus(ownerId, id, 'completed', transaction);
  }).then(async (trip) => { await notifyTripEndedSafely(id); return trip; });
}

module.exports = { publish, update, cancel, start, complete };
