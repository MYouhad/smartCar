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

const router = express.Router();
const createSchema = tripSchema.keys({
  vehicleId: Joi.forbidden(),
  origin: Joi.string().trim().max(255).required(),
  destination: Joi.string().trim().max(255).required(),
  contributionDh: Joi.number().integer().min(0).max(40).required(),
});
const acceptSchema = Joi.object({ vehicleId: Joi.string().guid().required() }).required();
const openMatchStatuses = ['pending', 'searching', 'offers_received'];
const openPassenger = { universityVerified: true, status: { [Op.ne]: 'SUSPENDED' } };

function fail(statusCode, publicMessage) {
  throw Object.assign(new Error(publicMessage), { statusCode, publicMessage });
}

function serialize(request) {
  const { id, origin, destination, departureAt, seats, contributionDh, passenger } = request;
  return { id, origin, destination, departureAt, seats,
    contributionDh: Number(contributionDh), passengerName: passenger?.fullName };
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
    ...(requestGroup && {
      requestGroup, pickupAddress: details.origin, destinationAddress: details.destination,
      pickupLatitude: details.originLatitude, pickupLongitude: details.originLongitude,
      destinationLatitude: details.destinationLatitude, destinationLongitude: details.destinationLongitude,
    }),
  }, transaction, 'CONFIRMED');
  return { tripId: trip.id, reservationId: reservation.id };
}

async function requireDriver(uid, transaction) {
  const id = await reservations.resolveVerifiedUserId(uid, transaction);
  const driver = await User.findByPk(id, { transaction, attributes: ['role'] });
  if (driver?.role !== 'DRIVER') fail(403, 'Activate Driver mode first');
  return id;
}

router.use((_req, res, next) => { res.set('Cache-Control', 'no-store'); next(); });
router.use(authenticate);

router.post('/', validate(createSchema), asyncHandler(async (req, res) => {
  const passengerId = await reservations.resolveVerifiedUserId(req.user.uid);
  const details = req.body;
  if (details.origin.toLowerCase() === details.destination.toLowerCase()) {
    fail(400, 'Origin and destination must be different');
  }
  if (Date.parse(details.departureAt) <= Date.now()) fail(400, 'Departure must be in the future');
  const request = await RideRequest.create({ ...details, passengerId });
  res.status(201).json(serialize(request));
}));

router.get('/', asyncHandler(async (req, res) => {
  const driverId = await requireDriver(req.user.uid);
  const [requests, matches] = await Promise.all([RideRequest.findAll({
    where: { acceptedTripId: null, departureAt: { [Op.gt]: new Date() }, passengerId: { [Op.ne]: driverId } },
    include: [{ model: User, as: 'passenger', attributes: ['fullName'], required: true,
      where: openPassenger }],
    order: [['departureAt', 'ASC'], ['id', 'ASC']],
    limit: 50,
  }), RideMatch.findAll({
    where: { status: openMatchStatuses, bookingId: null, passengerId: { [Op.ne]: driverId } },
    order: [['createdAt', 'DESC'], ['id', 'ASC']],
    attributes: ['id', 'itinerary', 'passengerId'],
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
        originLatitude: details.originLatitude, originLongitude: details.originLongitude,
        destinationLatitude: details.destinationLatitude, destinationLongitude: details.destinationLongitude,
        contributionDh: details.contributionDh, passengerName: names.get(match.passengerId) });
    }
    if (available.length === 50) break;
  }
  res.json([...available, ...requests.map(serialize)].slice(0, 50));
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
    // ASAP requests have no scheduled time. Allow time to reach the pickup.
    details.departureAt ??= new Date(Date.now() + 5 * 60000);
    const accepted = await confirmRide(req.user.uid, match.passengerId, details,
      req.body.vehicleId, transaction, match.id);
    await Booking.update({ status: 'CANCELLED' }, {
      where: { requestGroup: match.id, passengerId: match.passengerId, status: 'PENDING' },
      transaction,
    });
    await match.update({ status: 'accepted', bookingId: accepted.reservationId }, { transaction });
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
    if (request.acceptedTripId || Date.parse(request.departureAt) <= Date.now()) {
      fail(409, 'This ride request is no longer available');
    }
    const accepted = await confirmRide(req.user.uid, request.passengerId, {
      origin: request.origin,
      destination: request.destination,
      departureAt: request.departureAt,
      seats: request.seats,
      contributionDh: Number(request.contributionDh),
    }, req.body.vehicleId, transaction);
    await request.update({ acceptedTripId: accepted.tripId }, { transaction });
    return accepted;
  });
  res.status(201).json(result);
}));

module.exports = router;
