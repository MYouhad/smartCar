const vehicles = require('../../repositories/vehicles/vehicles.repository');
const { tripsRepository } = require('../../repositories/trips/trips.repository');
const tripPricing = require('./trip-pricing.service');
const TripPricingAdjustment = require('../../models/trip-pricing-adjustment');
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

async function publish(ownerId, details) {
  const preliminaryVehicle = await vehicles.find(ownerId, details.vehicleId, { includeImages: false });
  if (!preliminaryVehicle) throw tripError(404, 'Vehicle not found');
  requireApprovedVehicle(preliminaryVehicle);
  validateTripDetails(details, preliminaryVehicle);
  const pricing = await tripPricing.buildPublishedPricing(details, preliminaryVehicle);
  return tripsRepository.transaction(async (transaction) => {
    const vehicle = await lockVehicle(ownerId, details.vehicleId, transaction);
    requireApprovedVehicle(vehicle);
    validateTripDetails(details, vehicle);
    if (vehicle.vehicleType !== preliminaryVehicle.vehicleType || vehicle.fuelType !== preliminaryVehicle.fuelType) {
      throw tripError(409, 'Vehicle pricing profile changed. Please try again');
    }
    const trip = await tripsRepository.create(ownerId, {
      ...details,
      ...pricing,
    }, transaction);
    await tripPricing.recordInitialPricing(trip, transaction);
    return trip;
  });
}

function withOwnedTrip(ownerId, id, operation) {
  return tripsRepository.transaction(async (transaction) => {
    const trip = await tripsRepository.find(ownerId, id, transaction);
    if (!trip) throw tripError(404, 'Trip not found');
    return operation(trip, transaction);
  });
}

async function publishRequestedRide(ownerId, details, transaction) {
  const vehicle = await lockVehicle(ownerId, details.vehicleId, transaction);
  requireApprovedVehicle(vehicle);
  validateTripDetails(details, vehicle);
  const { Op } = require('sequelize');
  const Trip = require('../../models/trip');
  const driverId = await require('../../repositories/driver-owner').requireOwnerId(ownerId, transaction);
  const minute = Math.floor(Date.parse(details.departureAt) / 60000) * 60000;
  const conflict = await Trip.findOne({ where: { driverId, [Op.or]: [
    { status: 'in_progress' },
    { status: 'published', departureAt: { [Op.gte]: new Date(minute), [Op.lt]: new Date(minute + 60000) } },
  ] }, attributes: ['id'], transaction });
  if (conflict) throw tripError(409, 'You already have an active trip or a trip at this departure time');
  // The agreed price remains fixed. Regular publications use automatic pricing.
  return tripsRepository.create(ownerId, {
    ...details,
    pricingFinalizedAt: new Date(),
    confirmedPassengerCount: details.seats,
    totalOccupants: details.seats + 1,
  }, transaction);
}

function requireUpcomingTrip(trip, action) {
  if (trip.status !== 'published' || Date.parse(trip.details.departureAt) <= Date.now()) {
    throw tripError(409, `Only published trips with a future departure can be ${action}`);
  }
}

async function update(ownerId, id, changes) {
  const initial = await tripsRepository.find(ownerId, id);
  if (!initial) throw tripError(404, 'Trip not found');
  if (initial.passengerRequestId) throw tripError(409, 'Assigned passenger rides cannot be edited');
  const proposed = { ...initial.details, ...changes };
  const routeChanged = ['origin', 'destination', 'originLatitude', 'originLongitude',
    'destinationLatitude', 'destinationLongitude', 'vehicleId']
    .some((field) => proposed[field] !== initial.details[field]);
  let pricing;
  const fixedPrice = initial.details.pricingFinalizedAt != null &&
    initial.details.estimatedTotalCostDh == null;
  if (routeChanged && !fixedPrice) {
    const preliminaryVehicle = await vehicles.find(ownerId, proposed.vehicleId, { includeImages: false });
    if (!preliminaryVehicle) throw tripError(404, 'Vehicle not found');
    requireApprovedVehicle(preliminaryVehicle);
    pricing = await tripPricing.buildPublishedPricing(
      proposed,
      preliminaryVehicle,
      initial.details.confirmedSeats,
      initial.details.confirmedPassengerCount,
    );
  }
  return withTripVehicles(ownerId, id, changes.vehicleId, async (trip, vehicle, transaction) => {
    requireUpcomingTrip(trip, 'modified');
    const details = { ...trip.details, ...changes };
    if (details.vehicleId !== trip.details.vehicleId) requireApprovedVehicle(vehicle);
    if (routeChanged && ['origin', 'destination', 'originLatitude', 'originLongitude',
      'destinationLatitude', 'destinationLongitude', 'vehicleId']
      .some((field) => trip.details[field] !== initial.details[field])) {
      throw tripError(409, 'Trip route or vehicle changed. Please retry');
    }
    if (pricing && (vehicle.vehicleType !== pricing.vehicleCategory || vehicle.fuelType !== pricing.fuelType)) {
      throw tripError(409, 'Vehicle pricing profile changed. Please retry');
    }
    validateTripDetails(details, vehicle);
    if (details.seats < trip.details.confirmedSeats) {
      throw tripError(409, 'Seats cannot be lower than the confirmed reservations');
    }
    const updated = await tripsRepository.update(ownerId, id, {
      origin: details.origin,
      destination: details.destination,
      originLatitude: pricing ? pricing.originLatitude : details.originLatitude,
      originLongitude: pricing ? pricing.originLongitude : details.originLongitude,
      destinationLatitude: pricing ? pricing.destinationLatitude : details.destinationLatitude,
      destinationLongitude: pricing ? pricing.destinationLongitude : details.destinationLongitude,
      departureAt: details.departureAt,
      vehicleId: details.vehicleId,
      seats: details.seats,
      ...(pricing || {}),
    }, transaction);
    if (pricing && updated) {
      const adjustment = await TripPricingAdjustment.create({
        tripId: updated.id,
        reason: 'TRIP_UPDATED',
        previousContributionDh: trip.details.contributionDh,
        contributionDh: pricing.contributionDh,
        confirmedPassengerCount: pricing.confirmedPassengerCount,
        totalOccupants: pricing.totalOccupants,
        estimatedTotalCostDh: pricing.estimatedTotalCostDh,
        createdAt: new Date(),
      }, { transaction });
      updated.details.pricingHistory = [
        ...(updated.details.pricingHistory || []),
        {
          id: adjustment.id,
          reason: adjustment.reason,
          previousContributionDh: adjustment.previousContributionDh == null
            ? null : Number(adjustment.previousContributionDh),
          contributionDh: Number(adjustment.contributionDh),
          confirmedPassengerCount: adjustment.confirmedPassengerCount,
          totalOccupants: adjustment.totalOccupants,
          estimatedTotalCostDh: Number(adjustment.estimatedTotalCostDh),
          createdAt: adjustment.createdAt.toISOString(),
        },
      ];
    }
    return updated;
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
    await tripPricing.finalize(trip, transaction);
    await clearTripLocation(id, transaction);
    return tripsRepository.setStatus(ownerId, id, 'completed', transaction);
  }).then(async (trip) => { await notifyTripEndedSafely(id); return trip; });
}

module.exports = { publish, publishRequestedRide, update, cancel, start, complete };
