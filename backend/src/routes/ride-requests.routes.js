const express = require('express');
const Joi = require('joi');
const { Op } = require('sequelize');
const authenticate = require('../middlewares/auth.middleware');
const validate = require('../middlewares/validate.middleware');
const asyncHandler = require('../utils/async-handler');
const { create: tripSchema } = require('../validators/trips/trips.validator');
const RideRequest = require('../models/ride-request');
const RideMatch = require('../models/ride-match');
const Booking = require('../models/booking');
const { User } = require('../services/authentication/authentication.service');
const reservations = require('../repositories/reservations/reservations.repository');
const { publishRequestedRide } = require('../services/trips/trips.service');
const { km, thresholds } = require('../services/trips/proximity');

const Trip = require('../models/trip');
const Vehicle = require('../models/vehicle');
const routing = require('../services/routing/routing.service');
const pricing = require('../services/trips/trip-pricing.service');
const profilePhoto = require('../services/trips/driver-photo');
const isPending = request => ['OPEN', 'PENDING'].includes(request.status);
const participant = { model: User, as: 'passenger', attributes: ['fullName', 'university'] };
const notify = require('../services/reservations/ride-notifications');
const router = express.Router();
const createSchema = tripSchema.keys({
  vehicleId: Joi.forbidden(),
  seats: Joi.number().integer().min(1).max(4).required(),
  origin: Joi.string().trim().max(255).required(),
  destination: Joi.string().trim().max(255).required(),
  contributionDh: Joi.number().precision(2).min(0).max(40).optional(),
  originAddress: Joi.string().trim().max(500).allow('').optional(),
  destinationAddress: Joi.string().trim().max(500).allow('').optional(),
  notes: Joi.string().trim().max(1000).allow('').default(''),
  originLatitude: Joi.number().min(-90).max(90).required(),
  originLongitude: Joi.number().min(-180).max(180).required(),
  destinationLatitude: Joi.number().min(-90).max(90).required(),
  destinationLongitude: Joi.number().min(-180).max(180).required(),
}).and('originLatitude', 'originLongitude').and('destinationLatitude', 'destinationLongitude');
const acceptSchema = Joi.object({ vehicleId: Joi.string().guid().required() }).required();
const openMatchStatuses = ['pending', 'searching', 'offers_received'];
const openPassenger = { universityVerified: true, status: { [Op.ne]: 'SUSPENDED' } };

function fail(statusCode, publicMessage) {
  throw Object.assign(new Error(publicMessage), { statusCode, publicMessage });
}

function serialize(request) {
  const { id, origin, destination, departureAt, seats, contributionDh, passenger } = request;
  return { id, origin, destination, departureAt, seats,
    contributionDh: Number(contributionDh), passengerName: passenger?.fullName, passengerUniversity: passenger?.university,
    creatorId: request.passengerId, creatorRole: request.creatorRole,
    status: isPending(request) ? (Date.parse(departureAt) <= Date.now() ? 'EXPIRED' : 'PENDING') : request.status,
    originAddress: request.originAddress, destinationAddress: request.destinationAddress,
    notes: request.notes, createdAt: request.createdAt, acceptedAt: request.acceptedAt,
    routeDistanceKm: request.routeDistanceKm, routeDurationMinutes: request.routeDurationMinutes,
    routeGeometry: request.routeGeometry,
    acceptedTripId: request.acceptedTripId,
    originLatitude: request.originLatitude, originLongitude: request.originLongitude,
    destinationLatitude: request.destinationLatitude, destinationLongitude: request.destinationLongitude };
}

function matchDetails(match) {
  const { origin, destination, departure, seats, price } = match.itinerary || {};
  if (!origin?.name || !destination?.name || !Number.isInteger(seats) || seats < 1 ||
      !Number.isFinite(price) || price <= 0 ||
      (departure && !(Date.parse(departure) > Date.now()))) return null;
  return {
    origin: origin.name, destination: destination.name,
    originLatitude: origin.latitude, originLongitude: origin.longitude,
    destinationLatitude: destination.latitude, destinationLongitude: destination.longitude,
    departureAt: departure || null, seats, contributionDh: price,
  };
}

async function confirmRide(uid, passengerId, details, vehicleId, transaction, requestGroup) {
  const passenger = await User.findByPk(passengerId, { transaction, lock: transaction.LOCK.UPDATE });
  if (!passenger?.universityVerified || passenger.status === 'SUSPENDED') {
    fail(409, 'This passenger is no longer eligible for the ride');
  }
  const trip = await publishRequestedRide(uid, { ...details, vehicleId }, transaction);
  const reservation = await reservations.createBooking({
    tripId: trip.id, passengerId, seatsBooked: details.seats,
    offeredPrice: details.contributionDh, acceptedPrice: details.contributionDh,
    ...(requestGroup && { requestGroup }),
    pickupAddress: details.originAddress || details.origin, destinationAddress: details.destinationAddress || details.destination,
    pickupLatitude: details.originLatitude, pickupLongitude: details.originLongitude,
    destinationLatitude: details.destinationLatitude, destinationLongitude: details.destinationLongitude,
  }, transaction, 'CONFIRMED');
  const driverId = await requireDriver(uid, transaction);
  notify(transaction, driverId, reservation.id, 'request_driver_confirmed');
  return { tripId: trip.id, reservationId: reservation.id };
}

async function requireDriver(uid, transaction) {
  const id = await reservations.resolveVerifiedUserId(uid, transaction);
  const driver = await User.findByPk(id, { transaction, attributes: ['role'], lock: transaction?.LOCK.UPDATE });
  if (driver?.role !== 'DRIVER') fail(403, 'Activate Driver mode first');
  return id;
}

router.use((_req, res, next) => { res.set('Cache-Control', 'no-store'); next(); });
router.use(authenticate);

router.post('/', validate(createSchema), asyncHandler(async (req, res) => {
  const passengerId = await reservations.resolveVerifiedUserId(req.user.uid);
  const passenger = await User.findByPk(passengerId);
  if (passenger?.role !== 'PASSENGER') fail(403, 'Activate Passenger mode first');
  const details = req.body;
  if (details.origin.toLowerCase() === details.destination.toLowerCase()) {
    fail(400, 'Origin and destination must be different');
  }
  if (Date.parse(details.departureAt) <= Date.now()) fail(400, 'Departure must be in the future');
  if (details.originLatitude === details.destinationLatitude && details.originLongitude === details.destinationLongitude) {
    fail(400, 'Pickup and destination must be different');
  }
  const route = await routing.directions({ startLat: details.originLatitude, startLng: details.originLongitude,
    endLat: details.destinationLatitude, endLng: details.destinationLongitude });
  const estimate = pricing.calculate({ distanceMeters: route.distanceMeters, vehicleType: 'CAR', fuelType: 'ESSENCE' });
  const result = await reservations.transaction(async (transaction) => {
    const lockedPassenger = await User.findByPk(passengerId, {
      transaction, lock: transaction.LOCK.UPDATE,
    });
    if (lockedPassenger?.role !== 'PASSENGER' || !lockedPassenger.universityVerified ||
        lockedPassenger.status === 'SUSPENDED') {
      fail(403, 'Activate Passenger mode first');
    }

    const departureAt = new Date(details.departureAt);
    const duplicateWindowMs = thresholds.duplicateDepartureWindowMinutes * 60000;
    const candidates = await RideRequest.findAll({
      where: {
        passengerId,
        status: { [Op.in]: ['OPEN', 'PENDING'] },
        acceptedTripId: null,
        seats: details.seats,
        departureAt: {
          [Op.gte]: new Date(departureAt.getTime() - duplicateWindowMs),
          [Op.lte]: new Date(departureAt.getTime() + duplicateWindowMs),
        },
      },
      transaction,
      lock: transaction.LOCK.UPDATE,
    });
    const duplicate = candidates.find((candidate) =>
      km(
        { latitude: details.originLatitude, longitude: details.originLongitude },
        candidate.originLatitude,
        candidate.originLongitude,
      ) <= thresholds.duplicateRadiusKm &&
      km(
        { latitude: details.destinationLatitude, longitude: details.destinationLongitude },
        candidate.destinationLatitude,
        candidate.destinationLongitude,
      ) <= thresholds.duplicateRadiusKm);
    if (duplicate) return { request: duplicate, duplicate: true };

    const request = await RideRequest.create({
      ...details,
      passengerId,
      status: 'PENDING',
      contributionDh: details.contributionDh ?? estimate.contributionDh,
      routeDistanceKm: route.distanceKm,
      routeDurationMinutes: route.durationMinutes,
      routeGeometry: route.geometry,
    }, { transaction });
    return { request, duplicate: false };
  });
  res.status(result.duplicate ? 200 : 201).json(result.duplicate
    ? { duplicate: true, request: serialize(result.request) }
    : serialize(result.request));
}));

router.get('/me', asyncHandler(async (req, res) => {
  const passengerId = await reservations.resolveVerifiedUserId(req.user.uid);
  const requests = await RideRequest.findAll({ where: { passengerId }, order: [['departureAt', 'DESC']] });
  const result = await Promise.all(requests.map(async (request) => {
    const trip = request.acceptedTripId ? await Trip.findByPk(request.acceptedTripId, {
      include: [{ model: User, as: 'driver', attributes: ['id', 'fullName', 'university'] },
        { model: Vehicle, as: 'vehicle', attributes: ['id', 'make', 'model', 'color', 'passengerCapacity', 'vehicleType'] }],
    }) : null;
    const booking = trip ? await Booking.findOne({ where: { tripId: trip.id, passengerId }, attributes: ['id'] }) : null;
    return { ...serialize(request), reservationId: booking?.id, trip: trip ? {
      id: trip.id, status: trip.status, driver: trip.driver, vehicle: trip.vehicle,
      response: { requestId: request.id, driverId: trip.driverId, tripId: trip.id, status: 'ACCEPTED', createdAt: request.acceptedAt },
      origin: trip.origin, destination: trip.destination, departureAt: trip.departureAt,
      contributionDh: Number(trip.contributionDh),
    } : null };
  }));
  res.json(result);
}));

router.get('/:id', asyncHandler(async (req, res) => {
  const userId = await reservations.resolveVerifiedUserId(req.user.uid);
  const request = await RideRequest.findByPk(req.params.id, { include: [participant] });
  if (!request) fail(404, 'Ride request not found');
  if (request.passengerId !== userId) {
    await requireDriver(req.user.uid);
    if (!isPending(request) || request.acceptedTripId || Date.parse(request.departureAt) <= Date.now()) fail(404, 'Ride request not found');
  }
  res.json({ ...serialize(request), passengerPhoto: await profilePhoto(request.passengerId) });
}));

router.post('/:id/cancel', validate(Joi.object({}).unknown(false)), asyncHandler(async (req, res) => {
  const passengerId = await reservations.resolveVerifiedUserId(req.user.uid);
  const result = await reservations.transaction(async (transaction) => {
    const request = await RideRequest.findByPk(req.params.id, { transaction, lock: transaction.LOCK.UPDATE });
    if (!request || request.passengerId !== passengerId) fail(404, 'Ride request not found');
    if (!isPending(request) || request.acceptedTripId || Date.parse(request.departureAt) <= Date.now()) {
      fail(409, 'Only open future requests can be cancelled');
    }
    await request.update({ status: 'CANCELLED' }, { transaction });
    return serialize(request);
  });
  res.json(result);
}));

router.get('/', asyncHandler(async (req, res) => {
  const driverId = await requireDriver(req.user.uid);
  const [requests, matches] = await Promise.all([RideRequest.findAll({
    where: { status: ['OPEN', 'PENDING'], acceptedTripId: null, departureAt: { [Op.gt]: new Date() }, passengerId: { [Op.ne]: driverId } },
    include: [{ model: User, as: 'passenger', attributes: ['fullName', 'university'], required: true,
      where: openPassenger }],
    order: [['departureAt', 'ASC'], ['id', 'ASC']],
  }), RideMatch.findAll({
    where: { status: openMatchStatuses, bookingId: null, passengerId: { [Op.ne]: driverId } },
    order: [['createdAt', 'DESC'], ['id', 'ASC']],
    attributes: ['id', 'itinerary', 'passengerId', 'createdAt'],
  })]);
  const passengers = matches.length ? await User.findAll({
    where: { ...openPassenger, id: [...new Set(matches.map((match) => match.passengerId))] },
    attributes: ['id', 'fullName'],
  }) : [];
  const names = new Map(passengers.map((passenger) => [passenger.id, passenger.fullName]));
  const available = [];
  for (const match of matches) {
    const details = matchDetails(match);
    if (details && names.has(match.passengerId)) {
      available.push({ source: 'matching', id: match.id, origin: details.origin,
        destination: details.destination, departureAt: details.departureAt, seats: details.seats,
        ...details, contributionDh: details.contributionDh, passengerName: names.get(match.passengerId),
        status: 'PENDING', creatorId: match.passengerId, creatorRole: 'PASSENGER',
        createdAt: match.createdAt, routeDistanceKm: match.itinerary.distanceKm,
        routeDurationMinutes: match.itinerary.durationMinutes });
    }
  }
  const items = [...available, ...requests.map(serialize)];
  const photos = new Map();
  for (const item of items) {
    if (!photos.has(item.creatorId)) photos.set(item.creatorId, await profilePhoto(item.creatorId));
    item.passengerPhoto = photos.get(item.creatorId);
  }
  res.json(items);
}));

router.post('/matching/:id/accept', validate(acceptSchema), asyncHandler(async (req, res) => {
  const result = await reservations.transaction(async (transaction) => {
    const driverId = await requireDriver(req.user.uid, transaction);
    const match = await RideMatch.findByPk(req.params.id, { transaction, lock: transaction.LOCK.UPDATE });
    if (!match) fail(404, 'Ride request not found');
    if (match.passengerId === driverId) fail(403, 'You cannot accept your own ride request');
    const details = matchDetails(match);
    if (match.bookingId || !openMatchStatuses.includes(match.status) || !details) {
      fail(409, 'This ride request is no longer available');
    }
    // Keep passenger-origin trips out of the public driver-trip listing.
    details.passengerRequestId = match.id;
    // ASAP requests have no scheduled time. Allow time to reach the pickup.
    details.departureAt ??= new Date(Date.now() + 5 * 60000);
    const accepted = await confirmRide(req.user.uid, match.passengerId, details,
      req.body.vehicleId, transaction, match.id);
    await Booking.update({ status: 'CANCELLED' }, {
      where: { requestGroup: match.id, passengerId: match.passengerId, status: 'PENDING' },
      transaction,
    });
    await match.update({ status: 'accepted', bookingId: accepted.reservationId }, { transaction });
    notify(transaction, match.passengerId, accepted.reservationId, 'request_accepted');
    return accepted;
  });
  res.status(201).json(result);
}));

router.post('/:id/accept', validate(acceptSchema), asyncHandler(async (req, res) => {
  const result = await reservations.transaction(async (transaction) => {
    const driverId = await requireDriver(req.user.uid, transaction);
    const request = await RideRequest.findByPk(req.params.id, { transaction, lock: transaction.LOCK.UPDATE });
    if (!request) fail(404, 'Ride request not found');
    if (request.passengerId === driverId) fail(403, 'You cannot accept your own ride request');
    if (!isPending(request) || request.acceptedTripId || Date.parse(request.departureAt) <= Date.now()) {
      fail(409, 'This ride request is no longer available');
    }
    const accepted = await confirmRide(req.user.uid, request.passengerId, {
      passengerRequestId: request.id,
      originAddress: request.originAddress, destinationAddress: request.destinationAddress,
      originLatitude: request.originLatitude, originLongitude: request.originLongitude,
      destinationLatitude: request.destinationLatitude, destinationLongitude: request.destinationLongitude,
      origin: request.origin,
      destination: request.destination,
      departureAt: request.departureAt,
      seats: request.seats,
      contributionDh: Number(request.contributionDh),
    }, req.body.vehicleId, transaction);
    await request.update({ acceptedTripId: accepted.tripId, status: 'ACCEPTED', acceptedAt: new Date() }, { transaction });
    notify(transaction, request.passengerId, accepted.reservationId, 'request_accepted');
    return accepted;
  });
  res.status(201).json(result);
}));

module.exports = router;
